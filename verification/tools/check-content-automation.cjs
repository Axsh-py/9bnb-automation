const { chromium } = require('playwright');
const fs = require('node:fs');
const path = require('node:path');

(async () => {
    const [accessFile, outputDirectory] = process.argv.slice(2);
    const access = JSON.parse(fs.readFileSync(accessFile, 'utf8').replace(/^\uFEFF/, ''));
    const output = path.resolve(outputDirectory);
    fs.mkdirSync(output, {recursive:true});
    const browser = await chromium.launch({headless:true});
    try {
        const context = await browser.newContext({viewport:{width:1440,height:1000}});
        const page = await context.newPage();
        const errors = [];
        page.on('pageerror', error => errors.push(error.message));
        page.on('console', message => { if(message.type()==='error') errors.push(message.text()); });
        const response = await page.goto(access.url, {waitUntil:'networkidle',timeout:60000});
        if(response.status()!==200) throw new Error('Dashboard HTTP '+response.status());
        await page.locator('#properties tr').first().waitFor();
        if(await page.locator('#properties tr').count()!==8) throw new Error('Expected eight current source properties.');
        if(!(response.headers()['cache-control']||'').includes('no-store')) throw new Error('Dashboard must not be cached.');
        if(!(response.headers()['x-robots-tag']||'').includes('noindex')) throw new Error('Dashboard must not be indexed.');
        const apiUrl=await page.locator('body').getAttribute('data-api');
        const dataResponse=await context.request.get(new URL(apiUrl,access.url).href);
        const data=await dataResponse.json();
        if(data.summary.total!==8 || data.data.some(p=>p.publication_status!=='not_published'))throw new Error('Persisted property/publication state mismatch.');
        if(/ownership_token|verification_id|sk-ant-|input_token|raw_source_payload/.test(JSON.stringify(data)))throw new Error('Internal state leaked.');
        fs.writeFileSync(path.join(output,'property-status.json'),JSON.stringify({...data,data:data.data.map(({links,...property})=>property)},null,2));
        await page.screenshot({path:path.join(output,'dashboard-desktop.png'),fullPage:true});
        for(const width of [320,390,768,1440]) {
            await page.setViewportSize({width,height:900});
            if(await page.evaluate(()=>document.documentElement.scrollWidth>innerWidth))throw new Error('Dashboard overflow '+width);
        }
        await page.setViewportSize({width:390,height:844});
        await page.screenshot({path:path.join(output,'dashboard-mobile.png'),fullPage:true});
        await page.setViewportSize({width:1440,height:1000});
        const row=page.locator('#properties tr').filter({hasText:'Hacienda'});
        await row.getByRole('button',{name:'Review',exact:true}).click();
        await page.locator('#property-detail article h2').waitFor();
        await page.waitForLoadState('networkidle');
        const article=await page.locator('article').innerText();
        if(article.length<500)throw new Error('Saved article is missing.');
        if(await page.getByRole('button',{name:'Approve',exact:true}).count()!==1)throw new Error('Real review action is missing.');
        if(await page.getByRole('button',{name:'Regenerate',exact:true}).count()!==1)throw new Error('Real regenerate action is missing.');
        await page.screenshot({path:path.join(output,'review-desktop.png'),fullPage:true});
        for(const width of [320,390,768,1440]) {
            await page.setViewportSize({width,height:844});
            if(await page.evaluate(()=>document.documentElement.scrollWidth>innerWidth))throw new Error('Review overflow '+width);
        }
        await page.setViewportSize({width:390,height:844});
        await page.screenshot({path:path.join(output,'review-mobile.png'),fullPage:true});
        // Negative checks never submit a valid review for a real property.
        const property=data.data.find(p=>p.property_name==='Hacienda');
        const noCsrf=await context.request.post(new URL(property.links.action,access.url).href,{headers:{Accept:'application/json'},data:{draft_id:property.latest_draft_id,action:'approved',idempotency_key:'84d5f650-6c6c-4d0c-8430-9f3dc4b33c51'}});
        if(noCsrf.status()!==419)throw new Error('Missing CSRF was accepted: '+noCsrf.status());
        const unsigned=new URL(access.url);unsigned.search='';
        if((await context.request.get(unsigned.href)).status()!==403)throw new Error('Unsigned dashboard accepted.');
        const changed=new URL(access.url);changed.searchParams.set('tampered','1');
        if((await context.request.get(changed.href)).status()!==403)throw new Error('Tampered dashboard accepted.');
        if((await context.request.get(new URL('/api/v1/content-automation/properties',access.url).href)).status()!==401)throw new Error('Unauthenticated API accepted.');
        if(errors.length)throw new Error('Browser errors: '+errors.join('; '));
        fs.writeFileSync(path.join(output,'browser-results.json'),JSON.stringify({http_status:response.status(),properties:data.summary.total,ready:data.summary.ready_for_review,viewports:[320,390,768,1440],article_characters:article.length,csrf_without_token:419,unsigned:403,tampered:403,unauthenticated_api:401,console_errors:errors,real_reviews_submitted:0},null,2));
        process.stdout.write('Dashboard, API, saved article, responsive layout and security checks passed.\n');
    } finally {await browser.close();}
})().catch(error=>{process.stderr.write(error.message+'\n');process.exitCode=1;});
