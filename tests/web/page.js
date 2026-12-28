// tests/web/pagecheck in headless Chromium (Playwright): the page acts as pages do -- its words
// chosen and copied, a right click the browser's where the program has no menu, links, keys, a touch
// pad (0.99.48), the fonts its start waits for, a page in it under a list. Exit code: the failures.
//
//   node tests/web/page.js http://127.0.0.1:8766/
//
// Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net
const { chromium } = require("playwright");

(async () => {
  const url = process.argv[2] || "http://127.0.0.1:8766/";
  const browser = await chromium.launch();
  let failures = 0;
  const say = (ok, what) => { console.log((ok ? "PASS " : "FAIL ") + what); if (!ok) failures++; };
  try {
    const context = await browser.newContext({ viewport: { width: 700, height: 660 } });
    await context.grantPermissions(["clipboard-read", "clipboard-write"]);
    const page = await context.newPage();
    const lines = [];
    page.on("console", (m) => lines.push(m.text()));
    page.on("pageerror", (e) => say(false, "a page error: " + e.stack));
    const last = (prefix) => {
      for (let i = lines.length - 1; i >= 0; i--) if (lines[i].startsWith(prefix)) return lines[i].slice(prefix.length);
      return null;
    };
    await page.goto(url);
    for (let i = 0; i < 1200 && !lines.includes("READY"); i++) await page.waitForTimeout(100);
    const at = {};
    for (const l of lines) if (l.startsWith("AT ")) { const f = l.split(" "); at[f[1]] = f.slice(2).map(Number); }
    // what the start waited for: the program and the one font it is drawn in, not the kit's twelve
    const asked = await page.evaluate(() => performance.getEntriesByType("resource").map((e) => [e.name.split("/").pop(), e.startTime, e.responseEnd]));
    const program = asked.find((x) => x[0] === "app.wasm.gz");   // (0.99.49: the packed one)
    const fonts = asked.filter((x) => x[0].endsWith(".ttf.z")).sort((a, b) => a[1] - b[1]);
    const before = fonts.filter((x) => x[1] < program[2]).map((x) => x[0]);
    say(fonts.length > 0 && fonts[0][0] === "FreeSans.ttf.z" && before.every((x) => x === "FreeSans.ttf.z"),
        "the start asks for one font beside the program " + JSON.stringify(before));
    await page.waitForTimeout(400);
    const words = () => page.evaluate(() => Array.from(document.querySelectorAll(".retro-words > *")).map((e) => e.textContent));
    const l = await words();
    say(l.includes("The first line of words") && l.includes("A button") && l.includes("The kit's page"), "the words are in the page (" + l.length + ")");
    const picked = () => page.evaluate(() => getSelection().toString());
    const mid = (r, x = 0.5) => [r[0] + r[2] * x, r[1] + r[3] / 2];
    // the menu asked for: shown by the browser when nobody prevented it
    await page.evaluate(() => {
      window.menus = [];
      addEventListener("contextmenu", (e) => { menus.push([e.defaultPrevented, e.target.tagName]); e.preventDefault(); });
      window.keys = [];
      addEventListener("keydown", (e) => { keys.push(e.code + (e.defaultPrevented ? " taken" : " free")); if (/^F/.test(e.code) || e.ctrlKey && e.code === "KeyR") e.preventDefault(); });
    });
    // two clicks: a word
    const word = await page.evaluate(() => {
      const e = Array.from(document.querySelectorAll(".retro-words > *")).find((x) => x.textContent === "The first line of words");
      const r = document.createRange(); r.setStart(e.firstChild, 5); r.setEnd(e.firstChild, 6);
      const q = r.getBoundingClientRect(); return [q.left + q.width / 2, q.top + q.height / 2];
    });
    await page.mouse.dblclick(word[0], word[1]);
    say(await picked() === "first", "two clicks choose a word (" + JSON.stringify(await picked()) + ")");
    await page.keyboard.press("Control+c");
    await page.waitForTimeout(100);
    say(await page.evaluate(() => navigator.clipboard.readText()) === "first", "Ctrl+C copies it");
    // a drag over two lines
    const from = at.first, to = at.second;
    await page.mouse.move(from[0] + 1, from[1] + from[3] / 2);
    await page.mouse.down();
    await page.mouse.move(to[0] + 60, to[1] + to[3] / 2, { steps: 6 });
    await page.mouse.move(to[0] + to[2] + 200, to[1] + to[3] / 2, { steps: 4 });
    await page.mouse.up();
    await page.keyboard.press("Control+c");
    await page.waitForTimeout(100);
    const two = await page.evaluate(() => navigator.clipboard.readText());
    say(two === "The first line of words\nThe second line, a little longer", "a drag chooses two lines (" + JSON.stringify(two) + ")");
    await page.screenshot({ path: process.env.PAGE_SHOT || "/tmp/retro-page.png" });
    // a right click on them: the browser's menu
    await page.mouse.click(...mid(from, 0.4), { button: "right" });
    let m = await page.evaluate(() => menus.splice(0));
    say(m.length === 1 && !m[0][0] && (await picked()).startsWith("The first"), "a right click on them opens the browser's menu, them still chosen " + JSON.stringify(m));
    // a click elsewhere: chosen no more, the keys the program's
    await page.mouse.click(from[0] + 500, from[1] + 4);
    say(await picked() === "", "a click beside them lets them go");
    // on a button without a menu: its words chosen, the browser's menu
    await page.mouse.click(...mid(at.button), { button: "right" });
    m = await page.evaluate(() => menus.splice(0));
    say(m.length === 1 && !m[0][0] && await picked() === "A button", "a right click on a button: its words, the browser's menu " + JSON.stringify([m, await picked()]));
    // where the program has a menu: its own
    await page.mouse.click(...mid(at.menu), { button: "right" });
    m = await page.evaluate(() => menus.splice(0));
    await page.waitForTimeout(400);
    say(m.length === 1 && m[0][0] && (await words()).includes("Chosen"), "a right click where the program has a menu opens that alone " + JSON.stringify(m));
    await page.keyboard.press("Escape");
    await page.waitForTimeout(100);
    // a text box: the browser's menu for one, what is chosen in it
    await page.mouse.dblclick(...mid(at.box, 0.1));
    await page.waitForTimeout(100);
    await page.mouse.click(...mid(at.box, 0.1), { button: "right" });
    m = await page.evaluate(() => [menus.splice(0), document.activeElement.value, document.activeElement.tagName]);
    say(m[0].length === 1 && !m[0][0][0] && m[0][0][1] === "TEXTAREA" && m[1] === "Sultan", "a right click on a text box: the browser's own menu, its words chosen " + JSON.stringify(m));
    // (its Paste: the event the menu makes)
    await page.evaluate(() => {
      const d = new DataTransfer(); d.setData("text/plain", "Salim");
      document.activeElement.dispatchEvent(new ClipboardEvent("paste", { clipboardData: d, bubbles: true, cancelable: true }));
    });
    await page.waitForTimeout(200);
    say(last("NAME ") === "Salim", "Paste in it is the box's (" + last("NAME ") + ")");
    // the link: a real one
    const a = await page.evaluate(() => Array.from(document.querySelectorAll(".retro-words a")).map((e) => e.textContent + " " + e.href));
    say(a.includes("The kit's page https://www.foxoman.net/") && a.some((x) => x.startsWith("the manual https://github.com")), "links are links " + JSON.stringify(a));
    await page.mouse.click(...mid(at.link), { button: "right" });
    m = await page.evaluate(() => menus.splice(0));
    say(m.length === 1 && !m[0][0] && m[0][1] === "A", "a right click on one: the browser's menu for links " + JSON.stringify(m));
    // the browser's keys
    await page.mouse.click(from[0] + 500, from[1] + 4);
    await page.evaluate(() => keys.splice(0));
    for (const k of ["F12", "F11", "F5", "Control+p"]) await page.keyboard.press(k);
    const keys = await page.evaluate(() => keys.splice(0));
    say(keys.includes("F12 free") && keys.includes("F11 taken") && keys.includes("F5 free") && keys.includes("KeyP free"),
        "F12, F5 and Ctrl+P are the browser's, a key the program took is not " + JSON.stringify(keys));
    // a pen (0.99.54): how hard, how it leans, the button on its side, the places between two pictures
    const penPage = await page.context().newCDPSession(page);
    const pen = (type, x, y, more) => penPage.send("Input.dispatchMouseEvent",
      Object.assign({ type, x, y, button: type === "mouseMoved" ? "none" : "left", buttons: 1, clickCount: 1, pointerType: "pen", force: 0.4, tiltX: 30 }, more));
    await pen("mousePressed", 300, 330);
    for (let i = 1; i <= 24; i++) await pen("mouseMoved", 300 + i, 330, i > 20 ? { buttons: 3, force: 0.8 } : {});
    await page.waitForTimeout(200);
    const penSaid = last("PEN ");
    await pen("mouseReleased", 324, 330, { buttons: 0 });
    await page.waitForTimeout(100);
    say(/^2\d 80 30 1$/.test(penSaid), "a pen: its places, how hard, how it leans, its button (" + penSaid + ")");
    // the whole screen (0.99.53): with a press, left by the user, asked for outside a press: with the next one
    const isFull = () => page.evaluate(() => !!document.fullscreenElement);
    await page.keyboard.press("F8");
    await page.waitForTimeout(500);
    say(await isFull() && last("FULL ").startsWith("true"), "full screen with a press (" + last("FULL ") + ")");
    await page.evaluate(() => document.exitFullscreen());
    await page.waitForTimeout(500);
    say(last("FULL ").startsWith("false"), "left by the user, the program knows (" + last("FULL ") + ")");
    await page.evaluate(() => Object.defineProperty(navigator.userActivation, "isActive", { value: false, configurable: true }));
    await page.keyboard.press("F8");
    await page.waitForTimeout(300);
    const held = !(await isFull());
    await page.evaluate(() => { delete navigator.userActivation.isActive; });
    await page.keyboard.press("F9");
    await page.waitForTimeout(500);
    say(held && await isFull(), "asked for outside a press: it comes with the next");
    await page.keyboard.press("F8");
    await page.waitForTimeout(500);
    say(!(await isFull()) && last("FULL ").startsWith("false"), "and put back (" + last("FULL ") + ")");
    // a page in the app, a list opened over it: the page still there, open where the list is
    const frame = (x, y) => page.evaluate(([x, y]) => {
      const f = document.querySelector("iframe"), e = document.elementFromPoint(x, y);
      return [f && getComputedStyle(f).display !== "none" && getComputedStyle(f).visibility !== "hidden", f ? getComputedStyle(f).clipPath : "", e ? e.tagName : ""];
    }, [x, y]);
    const overWeb = [at.combo[0] + 20, at.web[1] + 20];
    const f0 = await frame(...overWeb);
    say(f0[0] && f0[1] === "none" && f0[2] === "IFRAME", "a page in the app " + JSON.stringify(f0));
    await page.mouse.click(...mid(at.combo));
    await page.waitForTimeout(300);
    const f1 = await frame(...overWeb), f2 = await frame(at.web[0] + at.web[2] - 30, at.web[1] + 60);
    say(f1[0] && f1[1].startsWith("polygon(evenodd") && f1[2] !== "IFRAME" && f2[2] === "IFRAME", "a list over it: open there, alive beside it " + JSON.stringify([f1[2], f2[2], f1[1].slice(0, 60)]));
    await page.keyboard.press("Escape");
    await page.waitForTimeout(300);
    const f3 = await frame(...overWeb);
    say(f3[1] === "none" && f3[2] === "IFRAME", "the list closed: whole again " + JSON.stringify(f3));
    // a touch pad: seven pixels are seven pixels
    await page.mouse.move(200, at.web[1] + at.web[3] + 100);
    const s0 = +last("SCROLL ");
    for (let i = 0; i < 6; i++) { await page.mouse.wheel(0, 7); await page.waitForTimeout(20); }
    await page.waitForTimeout(200);
    say(+last("SCROLL ") === s0 + 42, "a touch pad's 42 pixels scroll 42 (" + s0 + " to " + last("SCROLL ") + ")");
    // a wheel's notch: as far as three lines, gliding
    await page.waitForTimeout(500);
    const s1 = +last("SCROLL "), n0 = lines.length;
    await page.mouse.wheel(0, 120);
    await page.waitForTimeout(500);
    const steps = lines.slice(n0).filter((x) => x.startsWith("SCROLL ")).length;
    say(+last("SCROLL ") - s1 >= 48 && steps >= 7, "a wheel's notch glides (" + (+last("SCROLL ") - s1) + " pixels in " + steps + " steps)");
    // (0.99.50) a word an input method still composes, and a button pressed: the program has the word by then
    await page.mouse.click(at.box[0] + at.box[2] - 20, at.box[1] + at.box[3] / 2);
    await page.waitForTimeout(150);
    const cdp = await context.newCDPSession(page);
    await cdp.send("Input.imeSetComposition", { text: "\u0645\u0631\u062d\u0628\u0627", selectionStart: 5, selectionEnd: 5 });
    await page.waitForTimeout(200);
    const kept = last("NAME ");
    await page.mouse.click(...mid(at.button));
    await page.waitForTimeout(300);
    say(!(kept || "").includes("\u0645") && (last("PRESSED ") || "").endsWith("\u0645\u0631\u062d\u0628\u0627"), "a word being composed is settled by a press: the button has it (" + last("PRESSED ") + ")");
  } catch (e) {
    say(false, "it stopped: " + (e && e.stack || e));
  }
  await browser.close();
  console.log(failures ? failures + " failed" : "the page acts as a page");
  process.exit(failures);
})();
