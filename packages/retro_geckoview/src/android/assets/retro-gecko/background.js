// retro_geckoview's background page: each request kept to the app's rules (allow, block,
// redirect) and its block list, the refused told to the app for the page they were for.
// Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net
let rules = [], hosts = new Set(), patterns = [], spared = new Set();
const port = browser.runtime.connectNative("retroBg");

function glob(p) {
  return new RegExp("^" + p.replace(/[.+?^${}()|[\]\\]/g, "\\$&").replace(/\*/g, ".*") + "$", "i");
}
function hostOf(u) { try { return new URL(u).hostname.toLowerCase(); } catch (e) { return ""; } }
function under(host, set) {
  for (let h = host; h; h = h.includes(".") ? h.slice(h.indexOf(".") + 1) : "") if (set.has(h)) return true;
  return false;
}
function matches(p, url) {
  if (!p) return true;
  if (p.includes("*")) return glob(p).test(url);
  const h = hostOf(url), q = p.toLowerCase();
  return h === q || h.endsWith("." + q);
}

port.onMessage.addListener(m => {
  if (m.t !== "rules") return;
  rules = m.rules || [];
  const b = m.block || {};
  hosts = new Set((b.hosts || []).map(h => h.toLowerCase()));
  patterns = (b.patterns || []).map(glob);
  spared = new Set((b.spared || []).map(h => h.toLowerCase()));
});

browser.webRequest.onBeforeRequest.addListener(d => {
  if (d.type === "main_frame") return {};          // (a page's own address: the app's session decides)
  const doc = d.documentUrl || d.originUrl || "";
  for (const r of rules) {
    if (!matches(r[0], d.url)) continue;
    if (r[1] === "allow") return {};
    if (r[1] === "block") { port.postMessage({ t: "kept", doc }); return { cancel: true }; }
    if (r[1] === "redirect" && r[2] && r[2] !== d.url) return { redirectUrl: r[2] };
  }
  if (spared.size && under(hostOf(doc), spared)) return {};
  if (under(hostOf(d.url), hosts) || patterns.some(p => p.test(d.url))) {
    port.postMessage({ t: "kept", doc });
    return { cancel: true };
  }
  return {};
}, { urls: ["<all_urls>"] }, ["blocking"]);
