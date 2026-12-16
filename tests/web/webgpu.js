// Drives tests/web/gpucheck in headless Chromium with WebGPU (0.99.6, its SwiftShader Vulkan here):
// the page at process.argv[2] loaded three times -- the GPU asked for (?gpu=1: WebGPU first), the
// GPU asked for without WebGPU (?gpu=1&webgpu=0: WebGL 2) and not asked (the CPU) --, the app's
// word on what drew it checked, and the three pages as the browser shows them compared: WebGPU's
// frame and WebGL 2's the CPU's within a few levels (text is smoothed a hair differently). Exit
// code: the failures; "SKIP" (and 0) where this Chromium has no WebGPU.
const { chromium } = require("playwright");

(async () => {
  const url = process.argv[2] || "http://localhost:8767/";
  // (0.99.18: Playwright's own Chromium, held at the version the kit is checked with -- a runner's
  // Google Chrome moves on, and 159's SwiftShader loses WebGPU's instance --, or $RETRO_CHROME)
  const args = ["--enable-unsafe-swiftshader", "--enable-unsafe-webgpu", "--enable-features=Vulkan",
                "--use-vulkan=swiftshader"];
  let browser;
  try {
    browser = process.env.RETRO_CHROME ? await chromium.launch({ executablePath: process.env.RETRO_CHROME, args })
                                       : await chromium.launch({ channel: "chromium", args });
  } catch (e) { browser = await chromium.launch({ args }); }
  let failures = 0;
  const shot = async (query) => {
    const page = await browser.newPage({ viewport: { width: 480, height: 320 }, deviceScaleFactor: 1 });
    // (a WebGPU canvas is not in a headless page's picture here: the backend hands its frame over as
    // it shows it, `retroGrab`)
    await page.addInitScript(() => { globalThis.retroGrab = true; });
    const lines = [];
    page.on("console", (m) => lines.push(m.text()));
    page.on("pageerror", (e) => { console.log("FAIL a page error (" + query + "): " + e.message); failures++; });
    await page.goto(url + query);
    for (let i = 0; i < 300 && !lines.some((l) => l === "READY"); i++) await page.waitForTimeout(50);
    await page.waitForTimeout(400);
    const said = lines.find((l) => l.startsWith("GPU ")) || "(nothing said)";
    const png = await page.screenshot({ type: "png" });
    const px = await page.evaluate(async (b64) => {
      const img = new Image();
      img.src = globalThis.retroShot || "data:image/png;base64," + b64;
      await img.decode();
      const c = document.createElement("canvas");
      c.width = img.width;
      c.height = img.height;
      const x = c.getContext("2d");
      x.drawImage(img, 0, 0);
      return { w: c.width, h: c.height, data: Array.from(x.getImageData(0, 0, c.width, c.height).data) };
    }, png.toString("base64"));
    const warn = lines.filter((l) => /WebGPU|WGSL|\[gpu\]/.test(l));
    await page.close();
    return { said, px, warn };
  };
  const apart = (a, b) => {
    let far = 0, colors = new Set();
    for (let i = 0; i < a.data.length; i += 4) {
      const d = Math.max(Math.abs(a.data[i] - b.data[i]), Math.abs(a.data[i + 1] - b.data[i + 1]),
                         Math.abs(a.data[i + 2] - b.data[i + 2]));
      if (d > 24) far++;
      if (colors.size < 64) colors.add((a.data[i] << 16) | (a.data[i + 1] << 8) | a.data[i + 2]);
    }
    return { far, n: a.data.length / 4, colors: colors.size };
  };
  try {
    const has = await (async () => {
      const page = await browser.newPage();
      await page.goto(url + "?gpu=0");              // (a secure context: WebGPU's)
      const r = await page.evaluate(async () => !!(navigator.gpu && await navigator.gpu.requestAdapter()));
      await page.close();
      return r;
    })();
    if (!has) {
      console.log("SKIP this Chromium has no WebGPU");
      await browser.close();
      process.exit(0);
    }
    // (0.99.19: SwiftShader in GitHub's runner now and then loses the device as the page starts -- "a
    // valid external Instance reference no longer exists", the kit's start-up test drawn wrong --
    // where the same Chromium here never does: the page loaded again, a new device, twice at most)
    let wg = await shot("?gpu=1");
    for (let again = 0; again < 2 && /drew the start-up test wrong/.test(wg.said); again++) {
      console.log("AGAIN WebGPU's start-up test drawn wrong on " + wg.said + ": the page loaded again");
      wg = await shot("?gpu=1");
    }
    const gl = await shot("?gpu=1&webgpu=0");
    const cpu = await shot("");
    // (0.99.31: a browser's WebGPU that draws the kit's start-up test wrong every time -- CI's Chrome
    // 153 with SwiftShader, three loads -- is refused by the kit, as it should be: said, a warning,
    // its frame still checked against the CPU's below; any other way WebGPU did not draw fails)
    const refused = /drew the start-up test wrong/.test(wg.said);
    if (wg.said.startsWith("GPU yes") && /\(WebGPU/.test(wg.said)) console.log("PASS asked, WebGPU drew: " + wg.said);
    else if (refused) {
      console.log("SKIP asked, this browser's WebGPU drew the kit's start-up test wrong, refused: " + wg.said);
      console.log("::warning::WebGPU refused here (its start-up test drawn wrong): " + wg.said);
    }
    else { console.log("FAIL asked, WebGPU did not draw: " + wg.said + " " + wg.warn.join(" | ")); failures++; }
    if (gl.said.startsWith("GPU yes") && /\(OpenGL/.test(gl.said)) console.log("PASS without WebGPU, WebGL 2 drew: " + gl.said);
    else { console.log("FAIL without WebGPU: " + gl.said); failures++; }
    if (cpu.said.startsWith("GPU no")) console.log("PASS not asked, the CPU drew: " + cpu.said);
    else { console.log("FAIL not asked: " + cpu.said); failures++; }
    for (const [name, got] of [[refused ? "WebGPU refused, its fallback" : "WebGPU", wg], ["WebGL 2", gl]]) {
      if (got.px.w !== cpu.px.w || got.px.h !== cpu.px.h) {
        console.log("FAIL " + name + "'s page and the CPU's are not one size");
        failures++;
        continue;
      }
      const d = apart(got.px, cpu.px);
      if (d.colors > 4 && d.far / d.n < 0.005)
        console.log("PASS " + name + "'s frame is the CPU's: " + d.far + " of " + d.n + " pixels apart, " + d.colors + "+ colors");
      else { console.log("FAIL " + name + "'s frame and the CPU's: " + d.far + " of " + d.n + " pixels apart, " + d.colors + " colors"); failures++; }
    }
  } catch (e) {
    console.log("FAIL " + e.message);
    failures++;
  }
  await browser.close();
  process.exit(failures);
})();
