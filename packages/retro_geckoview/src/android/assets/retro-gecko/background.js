// retro_geckoview's background page: each request kept to the app's rules (allow, block, redirect)
// and its block list, each site's styles put in as its page begins, a video shown alone in its page.
//
// (0.99.52) The rules and the list are told to the engine as rules of its own (declarativeNetRequest):
// it answers each request itself, and none waits for this page -- one a script must judge costs a trip to
// another process and back. They are kept in the profile: in force from the first page of the next start.
// Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net
const port = browser.runtime.connectNative("retroBg");
let blocks = null, last = "", put = [];

const hostOf = u => { try { return new URL(u).hostname.toLowerCase(); } catch (e) { return ""; } };
function under(h, set) {
  while (h) {
    if (set.has(h)) return true;
    const i = h.indexOf(".");
    h = i < 0 ? "" : h.slice(i + 1);
  }
  return false;
}

// (a pattern of the app's -- a site, or an address with `*` -- as a rule's condition)
function where(p) {
  if (!p) return {};
  if (!p.includes("*")) return { requestDomains: [p.toLowerCase()] };
  let f = p.replace(/\*+/g, "*");
  f = f.startsWith("*") ? f.slice(1) : "|" + f;
  f = f.endsWith("*") ? f.slice(0, -1) : f + "|";
  return f ? { urlFilter: f } : {};
}

async function rules(m) {
  const mark = JSON.stringify([m.rules, m.block]);
  if (mark === last) return;
  last = mark;
  const list = m.rules || [], b = m.block || {}, add = [];
  const low = l => [...new Set((l || []).map(x => x.trim().toLowerCase()).filter(Boolean))];
  const hosts = low(b.hosts), spared = low(b.spared), patterns = (b.patterns || []).filter(Boolean);
  let id = 1;
  // (the app's rules, the first that matches deciding, before the list)
  list.forEach((r, i) => {
    const action = r[1] === "allow" ? { type: "allow" } : r[1] === "block" ? { type: "block" }
                 : r[1] === "redirect" && r[2] ? { type: "redirect", redirect: { url: r[2] } } : null;
    if (action) add.push({ id: id++, priority: 10 + list.length - i, action, condition: where(r[0]) });
  });
  if (hosts.length) {
    add.push({ id: id++, priority: 1, action: { type: "block" }, condition: { requestDomains: hosts } });
    // (a listed site gone to by itself has all it asks for)
    add.push({ id: id++, priority: 2, action: { type: "allowAllRequests" }, condition: { requestDomains: hosts, resourceTypes: ["main_frame"] } });
  }
  for (const p of patterns) add.push({ id: id++, priority: 1, action: { type: "block" }, condition: where(p) });
  if (spared.length)
    add.push({ id: id++, priority: 2, action: { type: "allowAllRequests" }, condition: { requestDomains: spared, resourceTypes: ["main_frame"] } });
  blocks = add.some(r => r.action.type === "block");
  const now = await browser.declarativeNetRequest.getDynamicRules();
  const kept = (await browser.storage.local.get("mark")).mark;
  if (kept === mark && now.length === add.length) return;
  await browser.declarativeNetRequest.updateDynamicRules({ removeRuleIds: now.map(r => r.id), addRules: add });
  await browser.storage.local.set({ mark });
}

// (each site's styles from the page's first drawing, registered with the engine: nothing asked for them)
async function styles(list) {
  for (const p of put) try { p.unregister(); } catch (e) { }
  put = [];
  for (const it of list || []) {
    if (!it.css || !it.atStart || /[*]/.test(it.site || "")) continue;
    const at = it.site ? [`*://${it.site}/*`, `*://*.${it.site}/*`] : ["<all_urls>"];
    try { put.push(await browser.contentScripts.register({ matches: at, css: [{ code: it.css }], runAt: "document_start", allFrames: true })); }
    catch (e) { port.postMessage({ t: "bad", why: "style of " + it.site + ": " + e }); }
  }
}

port.onMessage.addListener(m => {
  if (m.t !== "rules") return;
  rules(m).catch(e => { last = ""; port.postMessage({ t: "bad", why: String(e) }); });
  styles(m.inject);
});

// (how many requests were kept out of each page: counted from what failed, once it has -- nothing waits)
const counts = new Map();                       // (tab -> [the page's site, how many since told])
let telling = false;
function tell() {
  telling = false;
  const l = [];
  // (objects, not pairs: a list of a word and a number is refused on its way to Java)
  for (const [, c] of counts) if (c[1]) { l.push({ host: c[0], n: c[1] }); c[1] = 0; }
  if (l.length) port.postMessage({ t: "kept", list: l });
}
browser.webRequest.onErrorOccurred.addListener(d => {
  if (!blocks || d.type === "main_frame" || !/BLOCKED|ABORT/i.test(d.error || "")) return;
  const page = hostOf(d.documentUrl || d.originUrl || "");
  let c = counts.get(d.tabId);
  if (!c || c[0] !== page) counts.set(d.tabId, c = [page, 0]);
  c[1]++;
  // (together with what fails meanwhile: a question to the browser and back is the wait -- a page out of
  // sight has no timers here)
  if (!telling) { telling = true; browser.runtime.getPlatformInfo().then(tell, tell); }
}, { urls: ["<all_urls>"] });
browser.tabs && browser.tabs.onRemoved && browser.tabs.onRemoved.addListener(id => counts.delete(id));

// ---- a video alone in its page --------------------------------------------------------------------------
// The best one of all the page's frames is put over everything -- the page's top layer, where a popover is: no
// parent cuts it, no press is needed -- and fills the page, which the app then lays out small. The frames it is
// in fill theirs.
const ALONE = `[data-retro-alone] { display: block !important; visibility: visible !important; opacity: 1 !important;
  position: fixed !important; inset: 0 !important; width: 100% !important; height: 100% !important;
  min-width: 0 !important; min-height: 0 !important; max-width: none !important; max-height: none !important;
  margin: 0 !important; padding: 0 !important; border: 0 !important; border-radius: 0 !important;
  transform: none !important; translate: none !important; scale: none !important; rotate: none !important;
  clip-path: none !important; filter: none !important; transition: none !important; animation: none !important;
  object-fit: contain !important; background: #000 !important; }`;
const PART = `(() => {
  if (window.retroAlone) return;
  const up = [];                                       // (what fills this frame)
  let best = null, id = "", key = "";
  const back1 = ([e, had]) => {
    try { e.hidePopover(); } catch (x) { }
    e.removeAttribute("data-retro-alone");
    if (had === null) e.removeAttribute("popover"); else e.setAttribute("popover", had);
  };
  const lone = e => {
    if (e.hasAttribute("data-retro-alone")) return;
    const had = e.getAttribute("popover");
    e.setAttribute("popover", "manual");
    e.setAttribute("data-retro-alone", "");
    try { e.showPopover(); }
    catch (x) { back1([e, had]); throw x; }
    up.push([e, had]);
  };
  const all = root => {                                // (players of their own keep theirs in a shadow)
    const l = [...root.querySelectorAll("video")];
    for (const e of root.querySelectorAll("*")) {
      const s = e.openOrClosedShadowRoot;
      if (s) l.push(...all(s));
    }
    return l;
  };
  const told = () => { if (window !== top) parent.postMessage("retro-alone " + key, "*"); };
  addEventListener("message", e => {                   // (a frame in this one shows it: that frame, large)
    if (!key || e.data !== "retro-alone " + key) return;
    e.stopImmediatePropagation();
    for (const f of document.querySelectorAll("iframe, frame, embed, object"))
      if (f.contentWindow === e.source) { try { lone(f); told(); } catch (x) { } }
    key = "";
  }, true);
  window.retroAlone = {
    look(k) {
      key = k;
      best = null;
      let most = 0;
      for (const v of all(document)) {
        const r = v.getBoundingClientRect();
        if (v.readyState < 1 || r.width < 60) continue;
        const n = r.width * r.height * (v.paused || v.ended ? 1 : 10);
        if (n > most) { most = n; best = v; }
      }
      id = best ? k + Math.random() : "";
      return [most, id];
    },
    async take(which) {
      if (!which || which !== id || !best) return null;
      if (document.fullscreenElement) await document.exitFullscreen().catch(() => 0);
      lone(best);
      const v = best;                                  // (the page took it away: the app is told)
      v.addEventListener("toggle", e => {
        if (e.newState === "closed" && v.hasAttribute("data-retro-alone")) browser.runtime.sendMessage({ t: "left" });
      });
      told();
      return [best.videoWidth, best.videoHeight];
    },
    back() { key = ""; while (up.length) back1(up.pop()); }
  };
})();`;
const everywhere = (tab, code) =>
  browser.tabs.executeScript(tab, { allFrames: true, matchAboutBlank: true, runAt: "document_start", code });
async function alone(tab) {
  await browser.tabs.insertCSS(tab, { allFrames: true, matchAboutBlank: true, cssOrigin: "user", runAt: "document_start", code: ALONE });
  const key = Math.random().toString(36).slice(2) + Date.now().toString(36);
  const l = await everywhere(tab, PART + ` retroAlone.look("${key}")`);
  const best = l.filter(x => x && x[1]).sort((a, b) => b[0] - a[0])[0];
  if (!best) return [0, 0];
  return (await everywhere(tab, `retroAlone.take("${best[1]}")`)).find(x => Array.isArray(x)) || [0, 0];
}
browser.runtime.onMessage.addListener((m, from) => {
  if (!from.tab) return;
  if (m.t === "left") { browser.tabs.sendMessage(from.tab.id, m, { frameId: 0 }); return; }
  if (m.t !== "alone") return;
  if (m.on) return alone(from.tab.id).catch(() => [0, 0]);
  return everywhere(from.tab.id, "window.retroAlone && retroAlone.back(); 0").then(() => [0, 0], () => [0, 0]);
});
