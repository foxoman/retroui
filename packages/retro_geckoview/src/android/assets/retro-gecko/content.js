// retro_geckoview's content script: the app's scripts and styles of this site as the page begins
// and once it has loaded, its icon told, the app's scripts run in it, `retro.post` to the app, its
// video alone in it.
// Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net
const port = browser.runtime.connectNative("retro");
const page = window.wrappedJSObject;
const send = o => { try { port.postMessage(o); } catch (e) { } };

function run(js) { try { page.eval(js); } catch (e) { byTag(js); } }
// (0.99.52: a page whose own policy forbids `eval` -- GitHub's, a bank's --: run beside it, in this script's
// own world: it sees the page, not the page's variables)
function byTag(js) { try { (0, eval)(js); } catch (e) { } }
function style(css) {
  const s = document.createElement("style");
  s.textContent = css;
  (document.head || document.documentElement).appendChild(s);
}

// (0.99.33: the tab's zoom -- the page drawn so much larger, its layout as at that size)
function zoom(z) { document.documentElement.style.zoom = z === 1 ? "" : String(z); }
const alone = on => browser.runtime.sendMessage({ t: "alone", on }).catch(() => [0, 0]).then(
  r => send({ t: "alone", w: r ? r[0] : 0, h: r ? r[1] : 0 }));
browser.runtime.onMessage.addListener(m => { if (m.t === "left") send({ t: "alone", w: 0, h: 0 }); });
port.onMessage.addListener(m => {
  if (m.t === "run") run(m.js);
  else if (m.t === "zoom") zoom(m.z);
  else if (m.t === "alone") alone(m.on);
});

// (the page's own `retro.post(text)`: to the app, as Android's WebView pages have it)
window.retro = { post: text => send({ t: "post", m: String(text) }) };
try {
  exportFunction(function (text) { send({ t: "post", m: String(text) }); }, page, { defineAs: "__retroPost" });
  const own = page.retro || (page.retro = new page.Object());
  exportFunction(function (text) { send({ t: "post", m: String(text) }); }, own, { defineAs: "post" });
} catch (e) { }

browser.runtime.sendNativeMessage("retro", { t: "inject", url: location.href }).then(said => {
  const later = [];
  for (const it of said ? JSON.parse(said) : []) {
    // (a site's styles are the background page's, before the first drawing; a pattern's are put in here)
    if (it.atStart) { if (it.css && /[*]/.test(it.site || "")) style(it.css); if (it.js) run(it.js); }
    else later.push(it);
  }
  const atEnd = () => { for (const it of later) { if (it.css) style(it.css); if (it.js) run(it.js); } };
  if (document.readyState === "complete") atEnd(); else window.addEventListener("load", atEnd);
});

// (a date's or a time's own small picture pressed: this engine hears that press twice, opens its picker and
// shuts it again. Opened here, once, and its own two hearings kept from it -- not where the page has a picker
// of its own and said so)
window.addEventListener("click", e => {
  const el = e.composedPath()[0];
  if (!e.isTrusted || e.defaultPrevented || !(el instanceof HTMLInputElement) || el.disabled || el.readOnly ||
      !["date", "time", "datetime-local"].includes(el.type)) return;
  try { el.showPicker(); } catch (x) { return; }
  e.preventDefault();
});

let told = "";
function icon() {
  // (the largest up to 200 pixels, not a drawing: the app shows pictures)
  let best = "", size = -1;
  for (const l of document.querySelectorAll("link[rel~='icon'], link[rel='apple-touch-icon']")) {
    if (/svg/.test((l.type || "") + l.href)) continue;
    const m = /(\d+)x\d+/.exec(l.sizes ? l.sizes.value : "");
    let s = m ? +m[1] : l.rel.includes("apple") ? 90 : 16;
    if (s > 200) s = 40;
    if (s > size) { size = s; best = l.href; }
  }
  if (!best && /^https?:/.test(location.protocol)) best = location.origin + "/favicon.ico";
  if (best && best !== told) { told = best; send({ t: "icon", href: best }); }
}
if (document.readyState === "loading") document.addEventListener("DOMContentLoaded", icon); else icon();
window.addEventListener("load", icon);
