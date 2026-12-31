// tests/web/syscheck in headless Chromium (Playwright): what a page asks of the browser -- the time
// zones, against the browser's own; the device moved and shaken (its events made here); the
// device's own lock (a virtual authenticator); a notification's button pressed (in the service
// worker); a camera's numbers and a photo; the ring on the tab's icon; anything of the browser's by
// its name (0.99.60). Exit code: the failures.
//
//   node tests/web/sys.js http://localhost:8766/     (localhost by name: a passkey wants one)
//
// Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net
const { chromium } = require("playwright");

(async () => {
  const url = process.argv[2] || "http://localhost:8766/";
  // (the whole browser with no window: Playwright's small one, its headless shell, shows no notification)
  const args = ["--use-fake-device-for-media-stream", "--use-fake-ui-for-media-stream"];
  const browser = await chromium.launch({ channel: "chromium", args }).catch(() => chromium.launch({ args }));
  let failures = 0;
  const say = (ok, what) => { console.log((ok ? "PASS " : "FAIL ") + what); if (!ok) failures++; };
  try {
    const context = await browser.newContext({ viewport: { width: 640, height: 720 } });
    await context.grantPermissions(["notifications", "camera"], { origin: new URL(url).origin });
    const page = await context.newPage();
    const lines = [];
    page.on("console", (m) => lines.push(m.text()));
    page.on("pageerror", (e) => say(false, "a page error: " + e.stack));
    // (Chromium's made-up camera has no zoom, torch or exposure: a phone's numbers given to it, what is set kept)
    await page.addInitScript(() => {
      window.cameraSet = [];
      const t = MediaStreamTrack.prototype;
      t.getCapabilities = () => ({ zoom: { min: 1, max: 5, step: 0.1 }, torch: true, focusMode: ["continuous", "single-shot"],
        pointsOfInterest: [], exposureCompensation: { min: -2, max: 2, step: 0.5 } });
      t.applyConstraints = (c) => { window.cameraSet.push(c); return Promise.resolve(); };
    });
    const cdp = await context.newCDPSession(page);
    await cdp.send("WebAuthn.enable");
    const { authenticatorId } = await cdp.send("WebAuthn.addVirtualAuthenticator", { options: { protocol: "ctap2",
      transport: "internal", hasResidentKey: true, hasUserVerification: true, isUserVerified: true, automaticPresenceSimulation: true } });
    const comes = async (what, from = 0) => {
      for (let i = 0; i < 100; i++) {
        const l = lines.slice(from).find((x) => x.startsWith(what));
        if (l !== undefined) return l.slice(what.length).trim();
        await page.waitForTimeout(100);
      }
      return null;
    };
    await page.goto(url);
    for (let i = 0; i < 1200 && !lines.includes("READY"); i++) await page.waitForTimeout(100);
    say(lines.includes("READY"), "the page is up");
    // (0.99.60: retroui/anyapi)
    const any = async (what, want) => { const g = await comes("ANY " + what + " "); say(g === want || (want instanceof RegExp && want.test(g)), "anyapi, " + what + ": " + g); };
    const has = await page.evaluate(() => [navigator.hardwareConcurrency, screen.width]);
    await any("cores", String(has[0]));
    await any("screen", has[1] + " " + has[1]);
    await any("none", /^null \[\] null \[there is no such in no\.such\.thing\]$|^null \[\] null \[there is no no in no\.such\.thing\]$/);
    await any("set", 'true "Said \\"by\\" Nim tab"');      // (a title's tab is a space)
    await any("call", '7.5 "Said" 1');
    await any("wrong", /^null \[document\.title is not a function here\] null \[URI malformed\]$/);
    await any("list", '[1,"two",[3,4],{"five":5}]');
    await any("estimate", "true");
    await any("failed", "null true");
    await any("atonce", "2");
    await page.evaluate(() => window.dispatchEvent(new CustomEvent("retro-test", { detail: { a: [1, 2] } })));
    await any("heard", '{"a":[1,2]} "retro-test"');
    const at = {};
    for (const l of lines) if (l.startsWith("AT ")) { const f = l.split(" "); at[f[1]] = f.slice(2).map(Number); }
    const press = async (n) => { const from = lines.length; const r = at[n]; await page.mouse.click(r[0] + r[2] / 2, r[1] + r[3] / 2); return from; };

    // the zones: as the browser itself has them
    const off = (z, t) => page.evaluate(([z, t]) => {
      const p = Object.fromEntries(new Intl.DateTimeFormat("en-US", { timeZone: z, hourCycle: "h23", year: "numeric", month: "numeric",
        day: "numeric", hour: "numeric", minute: "numeric", second: "numeric" }).formatToParts(new Date(t * 1000)).map((x) => [x.type, +x.value]));
      return Date.UTC(p.year, p.month - 1, p.day, p.hour, p.minute, p.second) / 1000 - t;
    }, [z, t]);
    for (const l of lines.filter((x) => x.startsWith("ZONE "))) {
      const [, z, known, summer, winter, dstS, dstW, abbr] = l.split(" ");
      if (z === "Etc/Nowhere") { say(known === "false" && summer === "0", "a zone there is not"); continue; }
      const s = await off(z, 1784000000), w = await off(z, 1768000000);
      say(known === "true" && +summer === s && +winter === w, z + ": " + summer + " and " + winter + " s from UTC (" + abbr + ")");
      if (z === "Europe/Paris") say(dstS === "true" && dstW === "false" && abbr === "CET", "Paris has summer time in July, CET in January");
      if (z === "Australia/Lord_Howe") say(dstS === "false" && dstW === "true", "Lord Howe's summer is January, half an hour of it");
      if (z === "Asia/Muscat") say(dstS === "false" && dstW === "false" && abbr === "GST", "Muscat has none, and its short name is GST");
    }
    say(lines.includes("TURN 3600 7200"), "Paris's clocks turn at the second");
    say(+(lines.find((x) => x.startsWith("ZONES ")) || "ZONES 0").slice(6) > 300, "the zones there are");

    // the device moved: tilted, then shaken
    const move = (x, y, z, jx) => page.evaluate(([x, y, z, jx]) => window.dispatchEvent(new DeviceMotionEvent("devicemotion",
      { accelerationIncludingGravity: { x: x + jx, y, z }, acceleration: { x: jx, y: 0, z: 0 } })), [x, y, z, jx]);
    let from = lines.length;
    await move(-4.905, 0, 8.5, 0);
    await page.keyboard.press("F9");
    say(await comes("MOTION ", from) === "0.50 0.00 0.00", "tilted to the right, half of the way");
    say(!lines.includes("SHAKEN"), "tilted is not shaken");
    from = lines.length;
    for (const j of [20, -20, 20]) await move(0, 0, 9.81, j);
    say(await comes("SHAKEN", from) !== null, "three hard jolts are a shake, and it makes its frame");

    // the device's own lock: made the first time, asked the next, refused
    say((await comes("UNLOCK laNone true")) !== null, "the device can ask its owner");
    from = await press("unlock");
    say(await comes("ASKED ", from) === "true" && (await comes("UNLOCK laOk", from)) !== null, "the first time: it is the owner");
    const kept = (await cdp.send("WebAuthn.getCredentials", { authenticatorId })).credentials.length;
    from = await press("unlock");
    await comes("ASKED ", from);
    say((await comes("UNLOCK laOk", from)) !== null && kept === 1 &&
        (await cdp.send("WebAuthn.getCredentials", { authenticatorId })).credentials.length === 1, "again: the same passkey");
    await cdp.send("WebAuthn.setUserVerified", { authenticatorId, isUserVerified: false });
    from = await press("unlock");
    say((await comes("UNLOCK laFailed", from)) !== null, "another's finger: no");

    // a notification with buttons, by the service worker; its second one pressed
    from = await press("notify");
    say(await comes("NOTIFIED ", from) === "true", "a notification asked");
    const worker = context.serviceWorkers()[0] || await context.waitForEvent("serviceworker", { timeout: 20000 });
    let shown = [];
    for (let i = 0; i < 50 && !shown.length; i++) {
      await page.waitForTimeout(100);
      shown = await worker.evaluate(async () => (await self.registration.getNotifications()).map((n) => [n.title, n.body, n.tag, n.actions.map((a) => a.title).join(",")]));
    }
    say(JSON.stringify(shown) === '[["A title","Its words","one","Read,Later"]]', "it is shown with its two buttons " + JSON.stringify(shown));
    from = lines.length;
    await worker.evaluate(async () => {
      const n = (await self.registration.getNotifications())[0];
      self.dispatchEvent(new NotificationEvent("notificationclick", { notification: n, action: "1" }));
    });
    say(await comes("ACTION ", from) === "one Later", "the button pressed comes to the program");

    // the camera: what it lets a page set, and a photo
    say(await comes("CAPS 1.0 5.0 true true") !== null, "the camera's zoom, torch and focus are the program's");
    await press("zoom");
    await page.waitForTimeout(500);
    const set = JSON.stringify(await page.evaluate(() => window.cameraSet));
    say(set.includes('"zoom":2'), "the zoom asked is the camera's " + set.slice(0, 120));
    from = await press("photo");
    const photo = await comes("PHOTO ", from);
    say(photo !== null && photo.startsWith("/tmp/still.jpg ") && +photo.split(" ")[1] > 1000, "a photo: " + photo);

    // the app in the browser's small window over the others: on while its tab is out of sight, back when it is closed
    from = await press("small");
    if (await page.evaluate(() => document.pictureInPictureEnabled)) {
      say(await comes("SMALL ", from) === "true" && await comes("PIP ", from) === "true", "the app in the browser's small window");
      const shape = await page.evaluate(() => { const v = document.pictureInPictureElement; return v ? [v.videoWidth, v.videoHeight] : null; });
      say(shape && Math.abs(shape[0] / shape[1] - 16 / 9) < 0.02, "... of the shape asked for " + JSON.stringify(shape));
      // (out of sight: as the page is told, no pictures asked for)
      await page.evaluate(() => {
        Object.defineProperty(document, "hidden", { get: () => true, configurable: true });
        window.rafWas = window.requestAnimationFrame;
        window.requestAnimationFrame = () => 1;
        document.dispatchEvent(new Event("visibilitychange"));
      });
      await page.waitForTimeout(200);
      const seen = lines.length;
      await page.waitForTimeout(2000);
      const ticks = lines.slice(seen).filter((x) => x.startsWith("TICK ")).length;
      say(ticks >= 5, "its tab out of sight, it goes on (" + ticks + " ticks in two seconds)");
      await page.evaluate(() => {
        delete document.hidden;
        window.requestAnimationFrame = window.rafWas;
        document.dispatchEvent(new Event("visibilitychange"));
      });
      from = lines.length;
      await page.evaluate(() => document.exitPictureInPicture());
      say(await comes("PIP ", from) === "false", "closed: back in its page");
    } else console.log("SKIP the small window: this browser has none");

    // the ring on the tab's icon, and the icon back after it
    const icon = () => page.evaluate(() => { const l = document.querySelector("link[rel~=icon]"); return l ? l.getAttribute("href") : null; });
    const was = await icon();
    from = await press("ring");
    await comes("RING ", from);
    const ring = await icon();
    from = await press("ring");
    await comes("RING ", from);
    say(String(ring).startsWith("data:image/png") && (await icon()) === was, "how far it is, on the tab's icon, and the icon back");

    // what other apps give it: the manifest as the browser reads it, a form as its share sheet posts it
    // (the service worker takes it, the page it opens has it), a file the system opened with it
    const man = await cdp.send("Page.getAppManifest");
    const mf = JSON.parse(man.data);
    say(man.errors.length === 0 && mf.share_target.params.files[0].accept.join() === "image/*,text/plain,.txt,.rnote" &&
        mf.file_handlers[0].accept["application/x-syscheck-rnote"].join() === ".rnote", "the manifest: no complaint, what it opens and is given " +
        JSON.stringify(man.errors));
    await page.evaluate(() => navigator.serviceWorker.ready);
    from = lines.length;
    await page.evaluate(() => {
      const f = document.createElement("form");
      Object.assign(f, { method: "POST", action: "./shared", enctype: "multipart/form-data" });
      const add = (n, v) => { const i = document.createElement("input"); i.name = n; i.value = v; f.append(i); };
      add("title", "A title"); add("text", "Look at this"); add("url", "https://example.com/a");
      const files = document.createElement("input"), d = new DataTransfer();
      d.items.add(new File(["words of one"], "one note.rnote"));
      d.items.add(new File([new Uint8Array(9 << 20).fill(65)], "big.txt"));       // (over 8 MB: left in the browser's storage)
      Object.assign(files, { type: "file", name: "files", multiple: true, files: d.files });
      f.append(files);
      document.body.append(f);
      f.submit();
    });
    say(await comes("SHARED ", from) === "Look at this / https://example.com/a", "shared with it: the words and the link");
    const one = await comes("FILE one note.rnote", from), big = await comes("FILE big.txt", from);
    say(one === "12 words" && big === (9 << 20) + " AAAAA", "... and the files: " + one + ", " + big);
    say(!(await page.evaluate(() => location.search)) && (await page.evaluate(async () => (await (await caches.open("shared-in")).keys()).length)) === 0,
        "... nothing of it kept, the address clean");
    await page.addInitScript(() => {
      const it = { setConsumer: (f) => setTimeout(() => f({ files: [{ getFile: async () => new File(["opened"], "doc.rnote") }] }), 50) };
      Object.defineProperty(window, "launchQueue", { value: it, configurable: true });
    });
    from = lines.length;
    await page.reload();
    say(await comes("FILE doc.rnote", from) === "6 opene", "a file the system opened with it");
    say(!lines.slice(from).some((x) => x.startsWith("SHARED ")), "... and what was shared came once");
  } catch (e) { say(false, "the check itself: " + e.stack); }
  await browser.close();
  console.log(failures ? failures + " failed" : "what a page asks of the browser: all well");
  process.exit(failures);
})();
