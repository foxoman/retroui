// tests/web/startcheck in headless Chromium (Playwright): how a page starts (0.99.49). The packed program
// asked for and unpacked by the page, the plain one when that cannot be; the kit's fonts when a letter
// wants them; the page's own headline until the app's first frame that stands; the words over the canvas
// in their places from the first, on a slow line; words an input method puts in, Arabic too; what the
// service worker keeps, and the page with no network. Exit code: the failures.
//
//   node tests/web/start.js http://127.0.0.1:8766/ DIR        (DIR: the page's folder)
//
// Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net
const { chromium } = require("playwright");
const fs = require("fs");
const path = require("path");

(async () => {
  const url = process.argv[2] || "http://127.0.0.1:8766/", dir = process.argv[3];
  const browser = await chromium.launch();
  let failures = 0;
  const say = (ok, what) => { console.log((ok ? "PASS " : "FAIL ") + what); if (!ok) failures++; };
  // a page in a context of its own (nothing kept from the one before), `set` its routes
  const open = async (set, sw) => {
    const context = await browser.newContext({ viewport: { width: 700, height: 500 }, serviceWorkers: sw ? "allow" : "block" });
    const page = await context.newPage();
    page.lines = [];
    page.on("console", (m) => page.lines.push(m.text()));
    page.on("pageerror", (e) => say(false, "a page error: " + e.stack));
    await page.addInitScript(() => {
      window.readySaid = 0;
      window.firstAt = 0;
      window.readyAt = 0;
      document.addEventListener("retroready", () => { readySaid++; readyAt = performance.now(); });
      // (the program says its first line as its first frame is drawn)
      const log = console.log;
      console.log = (...a) => { if (!firstAt && String(a[0]).startsWith("FIRST")) firstAt = performance.now(); log(...a); };
      // (what is seen, and where the first word is, each picture)
      window.seen = [];
      let was = "";
      const look = () => {
        const r = document.getElementById("retro"), w = document.querySelector(".retro-words > *"), h = document.getElementById("headline");
        const q = w && w.getBoundingClientRect();
        const s = [document.documentElement.dataset.retro || "", r ? getComputedStyle(r).opacity : "", h ? getComputedStyle(h).visibility : "",
                   q ? Math.round(q.left) + "," + Math.round(q.top) : ""].join("|");
        if (s !== was) { was = s; seen.push(s); }
        requestAnimationFrame(look);
      };
      requestAnimationFrame(look);
    });
    if (set) await set(page);
    await page.goto(url);
    await page.waitForFunction(() => document.documentElement.dataset.retro === "ready", null, { timeout: 120000 });
    return page;
  };
  const last = (page, word) => {
    for (let i = page.lines.length - 1; i >= 0; i--) {
      const f = page.lines[i].match(new RegExp("\\b" + word + " (.*?)(?= [A-Z]{3,5} |$)"));
      if (f) return f[1];
    }
    return null;
  };
  const asked = (page) => page.evaluate(() => performance.getEntriesByType("resource").map((e) => e.name.split("/").pop()));
  try {
    let page = await open();
    let l = await asked(page);
    say(l.includes("app.wasm.gz") && !l.includes("app.wasm"), "the packed program is asked for, not the plain one");
    say(!l.some((f) => f.endsWith(".ttf.z")), "an app with its own font: none of the kit's at the start");
    await page.waitForTimeout(3000);
    l = await asked(page);
    say(!l.some((f) => f.endsWith(".ttf.z")), "... nor in the quiet after it");
    const seen = await page.evaluate(() => seen);
    say(seen[0].startsWith("|0|visible") && seen[seen.length - 1].startsWith("ready|1|hidden") &&
        !seen.some((s) => s.startsWith("|1")), "the page's headline until the first frame that stands " + JSON.stringify(seen));
    say(await page.evaluate(() => readySaid) === 1, "`retroready` said once");
    const late = await page.evaluate(() => Math.round(readyAt - firstAt));
    say(late >= 0 && late < 250, "... with the first frame, not once what moves in it rests (" + late + " ms after it)");
    // a letter its font lacks
    const click = async (x, y) => { await page.mouse.click(x, y); };
    const wides = () => page.lines.map((l) => (l.match(/WIDE (\d+)/) || [])[1]).filter((w) => w > 0);
    const box = (last(page, "BOX") || "0 0").split(" ").map(Number);
    const buttons = box[1] + 46;
    await click(45, buttons);
    await page.waitForTimeout(1200);
    l = (await asked(page)).filter((f) => f.endsWith(".ttf.z"));
    say(l.join() === "FreeSans.ttf.z", "a letter it lacks brings the one font that has it " + JSON.stringify(l));
    say(new Set(wides()).size === 2, "... and is drawn then, as wide as it is " + JSON.stringify([...new Set(wides())]));
    await click(135, buttons);
    await page.waitForTimeout(1500);
    l = (await asked(page)).filter((f) => f.endsWith(".ttf.z"));
    say(l.length <= 3 && l.includes("FreeMono.ttf.z") && !l.some((f) => /Bold|Oblique|Italic/.test(f)), "one only FreeMono has: asked for in turn " + JSON.stringify(l));
    // words put in: letters, then as an input method does
    await page.mouse.click(120, box[1] + 10);
    await page.waitForTimeout(200);
    const cdp = await page.context().newCDPSession(page);
    await cdp.send("Input.insertText", { text: "a" });
    await page.waitForTimeout(200);
    say(last(page, "NAME") === "a", "a letter put in before any key (" + last(page, "NAME") + ")");
    await cdp.send("Input.imeSetComposition", { text: "\u0645\u0631", selectionStart: 2, selectionEnd: 2 });
    await page.waitForTimeout(200);
    say(last(page, "NAME") === "a", "what is composed is not in the box yet");
    await cdp.send("Input.insertText", { text: "\u0645\u0631\u062d\u0628\u0627" });
    await page.waitForTimeout(200);
    say(last(page, "NAME") === "a\u0645\u0631\u062d\u0628\u0627", "the word an input method settles on is, once (" + last(page, "NAME") + ")");
    await cdp.send("Input.insertText", { text: " and more" });
    await page.waitForTimeout(200);
    say(last(page, "NAME").endsWith("\u0627 and more"), "a suggestion taken whole");
    // (a phone's keyboard takes a letter back with no key: the browser says what it would do)
    await page.evaluate(() => document.querySelector("textarea").dispatchEvent(new InputEvent("beforeinput", { inputType: "deleteContentBackward", bubbles: true })));
    await page.waitForTimeout(200);
    say(last(page, "NAME").endsWith(" and mor"), "a letter taken back with no key (" + last(page, "NAME") + ")");
    await page.context().close();

    // where the packed one cannot be used
    const how = {
      "a server that unpacks it itself": async (p) => p.route("**/app.wasm.gz", (r) => r.fulfill({ status: 200, contentType: "application/wasm", body: fs.readFileSync(path.join(dir, "app.wasm")) })),
      "no such file": async (p) => p.route("**/app.wasm.gz", (r) => r.fulfill({ status: 404, body: "none" })),
      "a page in its place": async (p) => p.route("**/app.wasm.gz", (r) => r.fulfill({ status: 200, contentType: "text/html", body: "<!doctype html><p>Not found" })),
      "a changed one": async (p) => p.route("**/app.wasm.gz", (r) => {
        const { gzipSync } = require("zlib");
        // (a program of another build: whole, but not this one)
        const b = Buffer.concat([fs.readFileSync(path.join(dir, "app.wasm")), Buffer.from([0, 3, 1, 0x61, 0])]);
        return r.fulfill({ status: 200, contentType: "application/gzip", body: gzipSync(b) });
      }),
      "a cut one": async (p) => p.route("**/app.wasm.gz", (r) => r.fulfill({ status: 200, contentType: "application/gzip", body: fs.readFileSync(path.join(dir, "app.wasm.gz")).subarray(0, 300000) })),
      "a browser that cannot unpack": async (p) => p.addInitScript(() => { delete window.DecompressionStream; }),
    };
    for (const [what, set] of Object.entries(how)) {
      page = await open(set);
      l = await asked(page);
      const plain = l.includes("app.wasm");
      say(plain === (what !== "a server that unpacks it itself") && last(page, "FIRST") !== null, what + ": it starts" + (plain ? ", from the plain one" : ""));
      await page.context().close();
    }

    // a slow line: the first words laid where they stay
    page = await open(async (p) => p.route("**/app.wasm.gz", async (r) => { await new Promise((ok) => setTimeout(ok, 2600)); await r.continue(); }));
    await page.waitForTimeout(1500);
    const at = [...new Set((await page.evaluate(() => seen)).map((s) => s.split("|")[3]).filter((s) => s))];
    say(at.length === 1 && at[0] === "0,0", "the words over the canvas are in their places from the first " + JSON.stringify(at));
    await page.context().close();

    // what is kept for no network
    page = await open(null, true);
    await click2(page, 45, buttons);
    await page.waitForFunction(async () => {
      for (const k of await caches.keys()) {
        const l = (await (await caches.open(k)).keys()).map((r) => r.url.split("/").pop());
        if (l.includes("app.wasm.gz") && l.includes("FreeSans.ttf.z")) return true;
      }
      return false;
    }, null, { timeout: 30000, polling: 200 }).catch(() => {});
    const kept = await page.evaluate(async () => {
      const l = [];
      for (const k of await caches.keys()) for (const r of await (await caches.open(k)).keys()) l.push(r.url.split("/").pop());
      return l;
    });
    say(kept.includes("app.wasm.gz") && !kept.includes("app.wasm"), "the service worker keeps the packed program alone");
    say(kept.filter((f) => f.endsWith(".ttf.z")).join() === "FreeSans.ttf.z", "... and the font that was used " + JSON.stringify(kept.filter((f) => f.endsWith(".ttf.z"))));
    await page.context().setOffline(true);
    page.lines.length = 0;
    await page.reload();
    await page.waitForFunction(() => document.documentElement.dataset.retro === "ready", null, { timeout: 60000 }).catch(() => {});
    say(last(page, "FIRST") !== null, "the page with no network");
    await page.context().close();
  } catch (e) { say(false, "stopped: " + e.stack); }
  async function click2(p, x, y) { await p.mouse.click(x, y); await p.waitForTimeout(800); }
  await browser.close();
  process.exit(failures);
})();
