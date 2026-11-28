// The kit's site (`sh tools/site.sh site`: examples/site.nim with its pages) in headless Chromium
// (Playwright): what it says before it starts; opened at a page's link, that page; a page of the
// tree opened puts it in the address; the browser's Back goes back to the page before; a phone's
// width has its tab bar. Exit code: the failures.
//
//   node tests/web/site.js http://127.0.0.1:8767/ [picture-prefix]
const { chromium } = require("playwright");

(async () => {
  const url = process.argv[2] || "http://127.0.0.1:8767/";
  const shot = process.argv[3] || "";
  const browser = await chromium.launch();
  let failures = 0;
  const say = (ok, what) => { console.log((ok ? "PASS " : "FAIL ") + what); if (!ok) failures++; };
  const up = async (page) => {
    await page.waitForFunction(() => {
      const r = document.getElementById("retro");
      return r && r.retro && r.retro.instance && r.retro.driver && !r.retro.driver.stopped;
    }, null, { timeout: 120000 });
    await page.waitForTimeout(1500);
  };
  // (the mirror for screen readers: a control by its name, where it is drawn)
  const named = (page, name) => page.evaluate((n) => {
    for (const e of document.querySelectorAll("[aria-label]")) {
      const t = e.getAttribute("aria-label");
      if (t === n || t.startsWith(n + ",")) {
        const b = e.getBoundingClientRect();
        return { x: b.x + Math.min(40, b.width / 2), y: b.y + b.height / 2 };
      }
    }
    return null;
  }, name);
  const statusSays = async (page, title) => !!(await named(page, title));
  try {
    const page = await (await browser.newContext({ viewport: { width: 1200, height: 800 } })).newPage();
    const errors = [];
    page.on("pageerror", (e) => errors.push(e.message));
    await page.goto(url + "#docs/hig.md");
    const text = await page.evaluate(() => (document.getElementById("retro-text") || {}).innerText || "");
    say(text.includes("Retro Nim UI") && text.includes("controls guide"),
        "the page's own words, under the app (for search engines, and while it starts)");
    await up(page);
    say(await statusSays(page, "Interface Guidelines"), "opened at a page's link: that page");
    if (shot) await page.screenshot({ path: shot + "-desktop.png" });
    const layout = await named(page, "Layout");
    say(!!layout, "the guide's pages in the tree");
    if (layout) {
      await page.mouse.click(layout.x, layout.y);
      await page.waitForTimeout(800);
      say(await page.evaluate(() => location.hash) === "#docs/guide/layout.md",
          "a page opened: its link in the address (" + await page.evaluate(() => location.hash) + ")");
      say(await statusSays(page, "Layout"), "and the page shown");
      await page.goBack();
      await page.waitForTimeout(800);
      say(await page.evaluate(() => location.hash) === "#docs/hig.md" &&
          await statusSays(page, "Interface Guidelines"), "the browser's Back: the page before");
    }
    say(errors.length === 0, "no errors on the page" + (errors.length ? ": " + errors.join(" | ") : ""));
    // a phone's width: the tab bar, a page of the guide
    const phone = await (await browser.newContext({ viewport: { width: 390, height: 760 },
                                                    hasTouch: true, isMobile: true })).newPage();
    await phone.goto(url);
    await up(phone);
    const guideTab = await named(phone, "Guide");
    say(!!guideTab, "a phone: the tab bar");
    if (guideTab) {
      await phone.touchscreen.tap(guideTab.x, guideTab.y);
      await phone.waitForTimeout(800);
      say(!!(await named(phone, "Getting started")), "its Guide tab: the guide's pages");
    }
    if (shot) await phone.screenshot({ path: shot + "-phone.png" });
  } catch (e) {
    say(false, "the site: " + e.message);
  }
  await browser.close();
  process.exit(failures);
})();
