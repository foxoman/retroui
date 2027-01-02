// tests/web/handscheck in headless Chromium (Playwright): two fingers on the glass, a paste with HTML and a copy of it,
// the microphone as it comes (Chromium's made-up one: a beep each second). Exit code: the failures.
//
//   node tests/web/hands.js http://127.0.0.1:8766/
//
// Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net
const { chromium } = require("playwright");

(async () => {
  const url = process.argv[2] || "http://127.0.0.1:8766/";
  const browser = await chromium.launch({ args: ["--use-fake-device-for-media-stream", "--use-fake-ui-for-media-stream"] });
  let failures = 0;
  const say = (ok, what) => { console.log((ok ? "PASS " : "FAIL ") + what); if (!ok) failures++; };
  try {
    const context = await browser.newContext({ viewport: { width: 640, height: 720 }, hasTouch: true });
    await context.grantPermissions(["clipboard-read", "clipboard-write", "microphone"], { origin: new URL(url).origin });
    const page = await context.newPage();
    const lines = [];
    page.on("console", (m) => lines.push(m.text()));
    page.on("pageerror", (e) => say(false, "a page error: " + e.stack));
    const comes = async (what, from = 0, tries = 100) => {
      for (let i = 0; i < tries; i++) {
        const l = lines.slice(from).find((x) => x.startsWith(what));
        if (l !== undefined) return l.slice(what.length).trim();
        await page.waitForTimeout(100);
      }
      return null;
    };
    await page.goto(url);
    for (let i = 0; i < 1200 && !lines.includes("READY"); i++) await page.waitForTimeout(100);
    say(lines.includes("READY"), "the page is up");
    const at = async (name) => (await comes("AT " + name + " ")).split(" ").map(Number);
    const press = async (name) => { const [x, y] = await at(name); await page.mouse.click(x, y); };

    // two fingers
    const cdp = await context.newCDPSession(page);
    const touch = (type, points) => cdp.send("Input.dispatchTouchEvent", { type, touchPoints: points.map(([x, y], id) => ({ x, y, id })) });
    const [fx, fy] = await at("field");
    let from = lines.length;
    await touch("touchStart", [[fx - 50, fy]]);
    await touch("touchStart", [[fx - 50, fy], [fx + 50, fy]]);
    for (let d = 55; d <= 100; d += 5) { await touch("touchMove", [[fx - d, fy], [fx + d, fy]]); await page.waitForTimeout(20); }
    await page.waitForTimeout(200);
    const two = lines.slice(from).filter((l) => l.startsWith("TWO ")).pop() || "";
    const n = two.split(/[ ]+/);
    say(n[1] === "2.00", "two fingers apart: twice as large (" + two + ")");
    say(Math.abs(+n[3] - (fx - 100)) <= 1 && Math.abs(+n[5] - (fx + 100)) <= 1 && Math.abs(+n[4] - fy) <= 1, "... each where it is, the first one first");
    say(Math.abs(+n[8] - fx) <= 1 && Math.abs(+n[9] - fy) <= 1, "... and where their middle was as they came down");
    await touch("touchEnd", [[fx - 100, fy]]);
    await touch("touchMove", [[fx - 100, fy + 40]]);
    await touch("touchEnd", []);
    await page.waitForTimeout(300);
    say(!lines.slice(from).includes("CLICK"), "nothing was clicked, and the finger left was no press");
    from = lines.length;
    await touch("touchStart", [[fx, fy]]);
    await page.waitForTimeout(40);
    await touch("touchEnd", []);
    await page.waitForTimeout(400);
    say(lines.slice(from).includes("CLICK"), "one finger after it: a press again");

    // turned: two fingers a quarter of a turn on, then a touch pad's as Safari tells it
    say(!lines.some((l) => l.startsWith("TURNED")), "nothing was turned by a plain pinch");
    from = lines.length;
    await touch("touchStart", [[fx - 80, fy]]);
    await touch("touchStart", [[fx - 80, fy], [fx + 80, fy]]);
    for (let k = 1; k <= 15; k++) {
      const a = k * Math.PI / 30;
      await touch("touchMove", [[fx - 80 * Math.cos(a), fy - 80 * Math.sin(a)], [fx + 80 * Math.cos(a), fy + 80 * Math.sin(a)]]);
      await page.waitForTimeout(20);
    }
    await page.waitForTimeout(200);
    const turned = lines.slice(from).filter((l) => l.startsWith("TURNED ")).pop() || "";
    say(Math.abs(+turned.slice(7) - (Math.PI / 2 - 0.12)) < 0.03, "two fingers turned a quarter, clockwise: " + turned);
    await touch("touchEnd", []);
    await page.waitForTimeout(200);
    from = lines.length;
    await page.evaluate(([x, y]) => {
      const c = document.elementFromPoint(x, y);
      const tell = (n, scale, rotation) => c.dispatchEvent(Object.assign(new MouseEvent(n, { bubbles: true, cancelable: true, clientX: x, clientY: y }), { scale, rotation }));
      tell("gesturestart", 1, 0);
      tell("gesturechange", 1.5, -20);
      tell("gesturechange", 2, -40);
      tell("gestureend", 2, -40);
    }, [fx, fy]);
    await page.waitForTimeout(300);
    const padTurn = lines.slice(from).filter((l) => l.startsWith("TURNED ")).pop() || "", padTwo = lines.slice(from).filter((l) => l.startsWith("TWO ")).pop() || "";
    say(Math.abs(+padTurn.slice(7) + (40 * Math.PI / 180 - 0.12)) < 0.02 && padTwo !== "", "a touch pad's pinch in Safari's words: " + padTurn + ", " + padTwo);

    // the clipboard's HTML
    await press("put");
    say((await comes("PUT ")) === "true <b>Bold</b> & <i>more</i>", "put by the program: read back");
    await page.waitForTimeout(300);
    const there = await page.evaluate(async () => {
      const i = (await navigator.clipboard.read())[0];
      return [await (await i.getType("text/html")).text(), await (await i.getType("text/plain")).text()];
    });
    say(/<b>Bold<\/b> &(amp;)? <i>more<\/i>/.test(there[0]) && there[1] === "Bold & more", "on the browser's clipboard, both: " + JSON.stringify(there));
    await press("words");
    await page.evaluate(() => {
      const d = new DataTransfer();
      d.setData("text/plain", "plain words");
      d.setData("text/html", "<i>plain</i> words");
      window.pasteNow = () => document.activeElement.dispatchEvent(new ClipboardEvent("paste", { clipboardData: d, bubbles: true, cancelable: true }));
      document.activeElement.dispatchEvent(new KeyboardEvent("keydown", { code: "KeyV", key: "v", ctrlKey: true, bubbles: true, cancelable: true }));
      window.pasteNow();
    });
    say((await comes("PASTED ")) === "[plain words] [<i>plain</i> words]", "pasted: its words in the box, its HTML beside them");

    // the microphone as it comes
    await press("listen");
    say(/^webaudio waiting true/.test((await comes("MIC ")) || ""), "the microphone asked for: " + lines.filter((l) => l.startsWith("MIC")).pop());
    await comes("HEARD 4", 0, 60);
    await page.waitForTimeout(2500);
    const heard = lines.filter((l) => l.startsWith("HEARD ")).pop() || "";
    const h = heard.split(" ");
    say(+h[1] >= 48000 && +h[3] > 500 && h[5] === "true", "it is heard as it comes: " + heard + lines.filter((l) => l.startsWith("MICERROR")).join(" "));
    await press("deaf");
    say((await comes("CLOSED")) !== null, "closed");

    // a live video: by the browser's decoder where it has the codec, and by one made here in its place, which says what it
    // was asked
    await press("far");
    await comes("FAR ");
    await page.waitForTimeout(1500);
    const own = lines.filter((l) => l.startsWith("SHOWN ")).pop();
    const no = lines.filter((l) => l.startsWith("FARERROR ")).pop();
    say(own ? /^SHOWN 107 320 192 /.test(own) : /does not decode this H\.264 video/.test(no || ""), "live video by the browser: " + (own || no));
    {
      const p2 = await context.newPage(), more = [];
      p2.on("console", (m) => more.push(m.text()));
      p2.on("pageerror", (e) => say(false, "a page error: " + e.stack));
      await p2.addInitScript(() => {
        const cv = new OffscreenCanvas(320, 192), cx = cv.getContext("2d");
        window.madeOf = [];
        window.VideoDecoder = class {
          constructor(o) { this.o = o; this.state = "unconfigured"; this.decodeQueueSize = 0; }
          static async isConfigSupported(c) { return { supported: true, config: c }; }
          configure(c) { this.c = c; this.state = "configured"; window.madeOf.push(c.codec, String(c.optimizeForLatency)); }
          decode(k) {
            const d = new Uint8Array(k.byteLength);
            k.copyTo(d);
            window.madeOf.push(k.type + ":" + k.timestamp + ":" + [...d.subarray(0, 5)].join(","));
            cx.fillStyle = "rgb(200,40,40)"; cx.fillRect(0, 0, 160, 192);
            cx.fillStyle = "rgb(40,160,60)"; cx.fillRect(160, 0, 160, 192);
            const f = new VideoFrame(cv, { timestamp: k.timestamp });
            setTimeout(() => { if (this.state === "configured") this.o.output(f); else f.close(); }, 5);
          }
          close() { this.state = "closed"; }
        };
      });
      await p2.goto(url);
      for (let i = 0; i < 600 && !more.includes("READY"); i++) await p2.waitForTimeout(100);
      const [x, y] = more.find((l) => l.startsWith("AT far ")).slice(7).split(" ").map(Number);
      await p2.mouse.click(x, y);
      await p2.waitForTimeout(1500);
      const shown = more.filter((l) => l.startsWith("SHOWN ")).pop() || "";
      say(/^SHOWN 107 320 192 FFC8282[78] FF28A03[BC] in 200 120 by WebCodecs avc1\.42C0/.test(shown), "... by a decoder in its place, the newest picture's pixels: " + shown);
      const of = await p2.evaluate(() => window.madeOf);
      say(/^avc1\.42C0/.test(of[0]) && of[1] === "true" && of[2].startsWith("key:1:0,0,0,1,9") && of[3].startsWith("delta:2:") && of.length === 10,
          "... asked for no delay, a key packet, then the others: " + of.slice(0, 4).join(" ") + " ... " + of.length);
      await p2.close();
    }
  } catch (e) {
    say(false, "the check: " + e.message);
  }
  await browser.close();
  process.exit(failures);
})();
