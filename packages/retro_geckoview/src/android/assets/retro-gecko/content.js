// retro_geckoview's content script: the app's scripts and styles of this site as the page begins
// and once it has loaded, its icon told, the app's scripts run in it, `retro.post` to the app.
// Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net
const port = browser.runtime.connectNative("retro");
const page = window.wrappedJSObject;

function run(js) { try { page.eval(js); } catch (e) { } }
function style(css) {
  const s = document.createElement("style");
  s.textContent = css;
  (document.head || document.documentElement).appendChild(s);
}

// (0.99.33: the tab's zoom -- the page drawn so much larger, its layout as at that size)
function zoom(z) { document.documentElement.style.zoom = z === 1 ? "" : String(z); }
port.onMessage.addListener(m => {
  if (m.t === "run") run(m.js);
  else if (m.t === "zoom") zoom(m.z);
});

// (the page's own `retro.post(text)`: to the app, as Android's WebView pages have it)
exportFunction(function (text) { port.postMessage({ t: "post", m: String(text) }); },
               page, { defineAs: "__retroPost" });
run("window.retro = window.retro || {}; window.retro.post = function (t) { window.__retroPost(t); };");

browser.runtime.sendNativeMessage("retro", { t: "inject", url: location.href }).then(list => {
  const later = [];
  for (const it of list || []) {
    if (it.atStart) { if (it.css) style(it.css); if (it.js) run(it.js); }
    else later.push(it);
  }
  const atEnd = () => { for (const it of later) { if (it.css) style(it.css); if (it.js) run(it.js); } };
  if (document.readyState === "complete") atEnd(); else window.addEventListener("load", atEnd);
});

function icon() {
  const l = document.querySelector("link[rel~='icon'], link[rel='apple-touch-icon']");
  port.postMessage({ t: "icon", href: l ? l.href : location.origin + "/favicon.ico" });
}
if (document.readyState === "loading") document.addEventListener("DOMContentLoaded", icon); else icon();
