// Renders build/*.svg to PNG with a headless Chromium (Playwright): node render.js <build> <out>
const { chromium } = require('playwright');
const fs = require('fs');
const path = require('path');
(async () => {
  const [build, out] = process.argv.slice(2);
  const browser = await chromium.launch();
  for (const [name, w, h, scale] of JSON.parse(fs.readFileSync(path.join(build, 'jobs.json'), 'utf8'))) {
    const page = await browser.newPage({ viewport: { width: w, height: h }, deviceScaleFactor: scale });
    await page.setContent(`<body style="margin:0;background:transparent">${fs.readFileSync(path.join(build, name + '.svg'), 'utf8')}</body>`);
    await page.evaluate(() => document.fonts.ready);
    await page.waitForTimeout(150);
    await page.screenshot({ path: path.join(out, name + '.png'), omitBackground: true });
    await page.close();
  }
  await browser.close();
})();
