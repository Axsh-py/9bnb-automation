const { chromium } = require('playwright');
const fs = require('node:fs');
const path = require('node:path');

(async () => {
    const [urlFile, outputDirectory] = process.argv.slice(2);
    if (!urlFile || !outputDirectory) throw new Error('Usage: node check-content-studio.cjs <signed-url-file> <output-directory>');
    const preview = fs.readFileSync(urlFile, 'utf8').replace(/^\uFEFF/, '').trim();
    const output = path.resolve(outputDirectory);
    fs.mkdirSync(output, { recursive: true });
    const browser = await chromium.launch({ headless: true });
    try {
        const context = await browser.newContext({ viewport: { width: 1440, height: 1100 }, deviceScaleFactor: 1 });
        const page = await context.newPage();
        const errors = [];
        page.on('pageerror', () => errors.push('pageerror'));
        page.on('console', message => { if (message.type() === 'error') errors.push('console-error'); });
        const response = await page.goto(preview, { waitUntil: 'networkidle', timeout: 120000 });
        if (response.status() !== 200) throw new Error('Preview did not return HTTP 200.');
        const body = await page.locator('body').innerText();
        if (!body.includes('Ready for review') || !body.includes('Not published')) throw new Error('Missing truthful draft status.');
        const html = await page.content();
        if (/ownership_token|sk-ant-|input_hash|system_prompt|api_key/i.test(html)) throw new Error('Internal fields reached the page.');
        if (!(response.headers()['x-robots-tag'] || '').includes('noindex')) throw new Error('Private response is indexable.');
        if (!(response.headers()['cache-control'] || '').includes('no-store')) throw new Error('Private response can be cached.');
        await page.screenshot({ path: path.join(output, 'desktop.png'), fullPage: true });
        await page.screenshot({ path: path.join(output, 'desktop-top.png') });
        const [download] = await Promise.all([page.waitForEvent('download'), page.getByRole('link', { name: 'Download draft' }).click()]);
        await download.saveAs(path.join(output, 'article.md'));
        const evidence = page.locator('#research summary');
        if (await evidence.count()) await evidence.click();
        const paragraphs = await page.locator('.article-body p').count();
        const overflowAt = async width => {
            await page.setViewportSize({ width, height: 844 });
            return page.evaluate(() => document.documentElement.scrollWidth > window.innerWidth);
        };
        for (const width of [320, 390, 768, 1440]) {
            if (await overflowAt(width)) throw new Error(`Content overflow at ${width}px.`);
        }
        await page.setViewportSize({ width: 390, height: 844 });
        await page.screenshot({ path: path.join(output, 'mobile.png'), fullPage: true });
        await page.setViewportSize({ width: 1440, height: 1100 });
        await page.pdf({ path: path.join(output, 'article.pdf'), format: 'A4', printBackground: true, preferCSSPageSize: true });
        // Stress only this browser DOM after capturing the real persisted article.
        await page.evaluate(() => {
            for (const selector of ['.page-heading h1', '.summary-property h2', '.article-title', '.article-body h3', '.search-preview p', '.seo-details dd', '.source-domain']) {
                const node = document.querySelector(selector);
                if (node) node.textContent = 'LongContentWithoutSpaces'.repeat(30);
            }
        });
        for (const width of [320, 390, 768, 1440]) {
            if (await overflowAt(width)) throw new Error(`Long-text overflow at ${width}px.`);
        }
        const unsigned = new URL(preview); unsigned.search = '';
        const unsignedStatus = (await context.request.get(unsigned.toString())).status();
        const altered = new URL(preview); altered.searchParams.set('modified', '1');
        const alteredStatus = (await context.request.get(altered.toString())).status();
        if (unsignedStatus !== 403 || alteredStatus !== 403) throw new Error('Unsigned or altered preview did not fail closed.');
        if (errors.length) throw new Error('Browser reported errors.');
        fs.writeFileSync(path.join(output, 'browser-results.json'), JSON.stringify({ status: response.status(), paragraphs, viewports: [320, 390, 768, 1440],
            overflow: false, longTextOverflow: false, unsignedStatus, alteredStatus, browserErrors: errors, pdf: 'article.pdf', verifiedAt: new Date().toISOString() }, null, 2));
        console.log('Real desktop/mobile preview, download, PDF, long-text wrapping and private access verified.');
    } finally {
        await browser.close();
    }
})().catch(error => { console.error(error.message); process.exitCode = 1; });
