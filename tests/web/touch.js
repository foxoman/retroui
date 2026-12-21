// tests/web/touchcheck in headless Chromium (Playwright) as a tablet's browser that says it has no
// touch screen -- no touch points, a fine pointer, as one asking for desktop sites does (a MatePad's,
// 0.99.43) --, driven by a finger through the DevTools protocol: the first finger tells the app it
// is on a touch screen, a drag scrolls its page, a tap on its text box brings up the keyboard (the
// hidden box focused, its inputmode text), a tap beside it lets the keyboard go (inputmode none).
// Exit code: the failures.
//
//   node tests/web/touch.js http://127.0.0.1:8766/
//
// Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net
const { chromium } = require("playwright");

(async () => {
  const url = process.argv[2] || "http://127.0.0.1:8766/";
  const browser = await chromium.launch();
  let failures = 0;
  const say = (ok, what) => { console.log((ok ? "PASS " : "FAIL ") + what); if (!ok) failures++; };
  try {
    const page = await (await browser.newContext({ viewport: { width: 1024, height: 700 } })).newPage();
    const lines = [];
    page.on("console", (m) => lines.push(m.text()));
    page.on("pageerror", (e) => say(false, "a page error: " + e.message));
    const last = (prefix) => {
      for (let i = lines.length - 1; i >= 0; i--) if (lines[i].startsWith(prefix)) return lines[i].slice(prefix.length);
      return null;
    };
    const waitFor = async (prefix, ms = 60000) => {
      const end = Date.now() + ms;
      while (Date.now() < end) {
        if (last(prefix) !== null) return last(prefix);
        await page.waitForTimeout(50);
      }
      throw new Error("no " + prefix);
    };
    await page.goto(url);
    await waitFor("READY", 120000);
    const said = await page.evaluate(() => [navigator.maxTouchPoints || 0, matchMedia("(pointer: coarse)").matches]);
    say(said[0] === 0 && !said[1], "the browser says no touch screen (" + said + ")");
    say(last("TOUCH ") === "0", "the app takes it as no touch screen at first");
    const box = (await waitFor("AT box ")).split(" ").map(Number);
    const cdp = await page.context().newCDPSession(page);
    const touch = (type, x, y) => cdp.send("Input.dispatchTouchEvent",
      { type, touchPoints: type === "touchEnd" ? [] : [{ x, y }] });
    // a finger's drag on the page
    await touch("touchStart", 500, 600);
    for (let y = 585; y >= 250; y -= 15) {
      await touch("touchMove", 500, y);
      await page.waitForTimeout(16);
    }
    await touch("touchEnd", 500, 250);
    await page.waitForTimeout(800);
    say(last("TOUCH ") === "1", "its first finger: the app on a touch screen");
    say(+last("SCROLL ") > 0, "a finger's drag scrolls the page (" + last("SCROLL ") + ")");
    // a tap on the text box: the keyboard
    await touch("touchStart", box[0], box[1]);
    await page.waitForTimeout(60);
    await touch("touchEnd", box[0], box[1]);
    await page.waitForTimeout(600);
    const up = await page.evaluate(() => {
      const t = document.activeElement;
      return [t && t.tagName, t && t.inputMode];
    });
    say(last("KEYS ") === "1", "the text box has the keys");
    say(up[0] === "TEXTAREA" && up[1] === "text", "the keyboard asked for: the hidden box focused, inputmode text (" + up + ")");
    // a tap beside it: the keyboard goes
    await touch("touchStart", 500, 400);
    await page.waitForTimeout(60);
    await touch("touchEnd", 500, 400);
    await page.waitForTimeout(600);
    const down = await page.evaluate(() => {
      const t = document.activeElement;
      return [t && t.tagName, t && t.inputMode];
    });
    say(last("KEYS ") === "0" && down[1] === "none",
        "a tap beside it: the keyboard let go, the hidden box kept for a hardware keyboard (" + down + ")");
  } catch (e) {
    say(false, "the touch check: " + e.message);
  }
  await browser.close();
  process.exit(failures);
})();
