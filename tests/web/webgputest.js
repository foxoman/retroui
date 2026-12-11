// Runs a kit test built as a page (retroweb, its files with it) in headless Chrome with WebGPU
// (0.99.6): `?gpu=1&testgpu=webgpu` -- the harness draws the test's GPU frames with the WebGPU
// backend off the screen --, the test's lines printed as it says them. Exit code: 0 when it ended
// saying "N checks passed", 1 when it stopped or failed, 0 with "SKIP" where there is no WebGPU.
//
//   node tests/web/webgputest.js http://127.0.0.1:PORT/
const { chromium } = require("playwright");

(async () => {
  const url = process.argv[2] || "http://localhost:8767/";
  const args = ["--enable-unsafe-swiftshader", "--enable-unsafe-webgpu", "--enable-features=Vulkan",
                "--use-vulkan=swiftshader"];
  let browser;
  try {
    browser = process.env.RETRO_CHROME ? await chromium.launch({ executablePath: process.env.RETRO_CHROME, args })
                                       : await chromium.launch({ channel: "chromium", args });
  } catch (e) { browser = await chromium.launch({ args }); }
  const page = await browser.newPage();
  const lines = [];
  let done = false, ok = false;
  page.on("console", (m) => {
    const t = m.text();
    lines.push(t);
    console.log(t);
    if (/checks passed/.test(t)) { done = true; ok = true; }
    if (/Error|Defect|FAIL/.test(t)) done = true;
  });
  page.on("pageerror", (e) => { console.log("page error: " + e.message); done = true; });
  await page.goto(url + "?gpu=1&testgpu=webgpu");
  const has = await page.evaluate(async () => !!(navigator.gpu && await navigator.gpu.requestAdapter()));
  if (!has) {
    console.log("SKIP this Chrome has no WebGPU");
    await browser.close();
    process.exit(0);
  }
  for (let i = 0; i < 1200 && !done; i++) await page.waitForTimeout(100);
  await browser.close();
  process.exit(ok ? 0 : 1);
})();
