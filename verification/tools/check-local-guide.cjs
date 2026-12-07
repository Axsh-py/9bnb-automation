const {chromium} = require('playwright');
const fs = require('node:fs');
const path = require('node:path');

(async () => {
    const [accessFile, outputDirectory, propertyName, previewFile] = process.argv.slice(2);
    if (!propertyName) throw new Error('Usage: check-local-guide.cjs <access.json> <output-directory> <property-name>');
    const access = JSON.parse(fs.readFileSync(accessFile, 'utf8').replace(/^\uFEFF/, ''));
    fs.mkdirSync(outputDirectory, {recursive:true});
    const browser = await chromium.launch({headless:true});
    try {
        const context = await browser.newContext({viewport:{width:1440,height:1000}});
        const page = await context.newPage();
        const errors = [];
        page.on('pageerror', e => errors.push(e.message));
        page.on('console', m => {if(m.type()==='error') errors.push(m.text());});
        const response = await page.goto(access.url, {waitUntil:'networkidle', timeout:60000});
        if(response.status()!==200) throw new Error('Dashboard unavailable: HTTP '+response.status());
        await page.locator('#properties tr').first().waitFor();
        const listing = await (await context.request.get(new URL(await page.locator('body').getAttribute('data-api'), access.url).href)).json();
        if(listing.publishing_enabled!==false) throw new Error('Publishing must stay disabled.');
        const property = listing.data.find(p=>p.property_name===propertyName);
        if(!property) throw new Error('Property is not visible.');
        const detail = (await (await context.request.get(new URL(property.links.detail, access.url).href)).json()).data;
        if(detail.draft.semantic_grounding_status!=='passed'||detail.draft.review_status!=='needs_review'||detail.publication_status!=='not_published') throw new Error('Draft review/semantic/publication state mismatch.');
        const guide=detail.local_guide;
        if(guide.verified_count<1) throw new Error('No real local evidence attached.');
        if(/"(?:latitude|longitude)"|sk-ant-/.test(JSON.stringify(guide)))throw new Error('Private coordinates or credentials leaked.');
        const allowed=new Set(guide.items.map(i=>new URL(i.source_url).href));
        await page.locator('#properties tr').filter({hasText:propertyName}).getByRole('button',{name:'Review',exact:true}).click();
        await page.locator('#property-detail article h1').waitFor();
        const links=await page.locator('article a').evaluateAll(nodes=>nodes.map(a=>({href:a.href,target:a.target,rel:a.rel})));
        if(!links.length||links.some(a=>!allowed.has(a.href)||a.target!=='_blank'||!a.rel.includes('noopener')||!a.rel.includes('noreferrer')))throw new Error('Article links do not match verified evidence.');
        const assertEditorial=async(target)=>{
            const text=await target.locator('article').innerText();
            if(/Supporting passage|Published travel source|Source checked|evidence_hash|semantic decision|local_evidence_id/i.test(text))throw new Error('Audit metadata leaked into the article.');
            if(await target.locator('article blockquote,article details').count())throw new Error('Raw evidence markup leaked into the article.');
            for(const item of guide.items)for(const quote of item.excerpts)if(quote.length>=100&&text.includes(quote))throw new Error('Raw source quotation leaked into the article.');
            const headings=await target.locator('article h1,article h2,article h3').evaluateAll(nodes=>nodes.map(n=>Number(n.tagName.slice(1))));
            if(headings.filter(level=>level===1).length!==1||headings[0]!==1||headings.some((level,i)=>i>0&&level>headings[i-1]+1))throw new Error('Invalid editorial heading hierarchy.');
            const sources=await target.locator('article .public-sources a').evaluateAll(nodes=>nodes.map(a=>a.href));
            if(new Set(sources).size!==sources.length)throw new Error('Repeated footer source URL.');
        };
        await assertEditorial(page);
        const frozen=new Map(guide.items.map(i=>[i.local_evidence_id,i]));
        const citations=Object.values(guide.paragraph_links).flatMap(section=>Object.values(section).flat());
        const locateLinks=await page.locator('.paragraph-audit .article-sources details.citation-evidence a').evaluateAll(nodes=>nodes.map(a=>({href:a.href,target:a.target,rel:a.rel})));
        const expectedLocators=citations.flatMap(c=>c.supports).filter(s=>s.locate_url).map(s=>new URL(s.locate_url).href);
        if(JSON.stringify(locateLinks.map(a=>a.href))!==JSON.stringify(expectedLocators)||locateLinks.some(a=>a.target!=='_blank'||!a.rel.includes('noopener')||!a.rel.includes('noreferrer')))throw new Error('Source passage navigation does not match saved evidence.');
        for(const section of Object.values(guide.paragraph_links))for(const paragraph of Object.values(section)){
            if(new Set(paragraph.map(c=>c.url)).size!==paragraph.length)throw new Error('Repeated source URL in a paragraph.');
            for(const citation of paragraph)for(const support of citation.supports){
                const item=frozen.get(support.local_evidence_id);
                if(!item||item.source_url!==citation.url||item.name!==support.name||JSON.stringify(item.excerpts)!==JSON.stringify(support.excerpts))throw new Error('Supporting passage is not bound to the frozen evidence.');
                if(support.locate_url){const located=new URL(support.locate_url);const name=decodeURIComponent(located.hash.slice('#:~:text='.length));located.hash='';if(located.href!==new URL(citation.url).href||name!==support.name||!support.excerpts.join(' ').toLowerCase().includes(name.toLowerCase()))throw new Error('Text locator is not bound to the exact source and saved place name.');}
            }
        }
        if(await page.locator('.paragraph-audit .article-sources details.citation-evidence').count()!==citations.length)throw new Error('Missing paragraph evidence controls.');
        await page.locator('.paragraph-audit > summary').click();
        const firstCitation=page.locator('.paragraph-audit > details').filter({has:page.locator('.article-sources')}).first();
        await firstCitation.locator(':scope > summary').click();
        await firstCitation.locator('.article-sources details > summary').first().click();
        if(await firstCitation.locator('.article-sources blockquote').first().textContent()!==citations[0].supports[0].excerpts[0])throw new Error('Saved passage does not match the displayed source.');
        if(await page.locator('.local-research details.local-evidence').count()!==guide.verified_count)throw new Error('Evidence inspector is incomplete.');
        if((await page.locator('.detail-heading').innerText()).includes(', null'))throw new Error('Missing location fields leaked into the heading.');
        await page.locator('.local-research details.local-evidence').first().locator('summary').first().click();
        await page.screenshot({path:path.join(outputDirectory,'guide-desktop.png'),fullPage:true});
        for(const width of [320,390,768,1440]) {
            await page.setViewportSize({width,height:900});
            if(await page.evaluate(()=>document.documentElement.scrollWidth>innerWidth))throw new Error('Guide overflows at '+width);
        }
        await page.setViewportSize({width:390,height:844});
        await page.screenshot({path:path.join(outputDirectory,'guide-mobile.png'),fullPage:true});
        const history=detail.versions.find(v=>v.draft_id!==detail.draft.id);
        if(!history)throw new Error('Previous version missing.');
        await page.getByRole('combobox',{name:'View a draft version'}).selectOption(String(history.draft_id));
        await page.getByText('Viewing historical draft', {exact:false}).waitFor();
        const oldUrl=new URL(property.links.detail,access.url);oldUrl.searchParams.set('version',history.draft_id);
        const oldDetail=(await(await context.request.get(oldUrl.href)).json()).data;
        if(oldDetail.draft.id!==history.draft_id)throw new Error('Historical version was not selected.');
        if(await page.locator('.local-research details.local-evidence').count()!==oldDetail.local_guide.verified_count)throw new Error('Historical evidence does not match its own saved catalogue.');
        let standalone=false;
        if(previewFile){
            const previews=JSON.parse(fs.readFileSync(previewFile,'utf8').replace(/^\uFEFF/,''));
            if(previews.draft_id!==detail.draft.id)throw new Error('Standalone preview and dashboard must select the same draft.');
            const publicPage=await context.newPage();
            const response=await publicPage.goto(previews.public_url,{waitUntil:'networkidle'});
            if(response.status()!==200||!response.headers()['x-robots-tag']?.includes('noindex'))throw new Error('Private editorial preview unavailable.');
            await assertEditorial(publicPage);
            const bodyText=await publicPage.locator('article').innerText();
            for(const section of detail.public_article.sections)for(const paragraph of section.paragraphs)if(!bodyText.includes(paragraph.text))throw new Error('Standalone public prose differs from the selected draft.');
            const publicLinks=await publicPage.locator('article a').evaluateAll(nodes=>nodes.map(a=>({href:a.href,target:a.target,rel:a.rel})));
            if(JSON.stringify(publicLinks)!==JSON.stringify(links))throw new Error('Blade and dashboard public links differ.');
            if(await publicPage.locator('h1').count()!==1)throw new Error('Public document must contain exactly one H1.');
            for(const width of [390,1440]){await publicPage.setViewportSize({width,height:1000});if(await publicPage.evaluate(()=>document.documentElement.scrollWidth>innerWidth))throw new Error('Public preview overflow.');await publicPage.screenshot({path:path.join(outputDirectory,'editorial-'+width+'.png'),fullPage:true});}
            const adminPage=await context.newPage();await adminPage.goto(previews.admin_url,{waitUntil:'networkidle'});await assertEditorial(adminPage);
            if(await adminPage.locator('#research blockquote').count()<1||!(await adminPage.locator('#research').textContent()).includes('Semantic grounding: passed'))throw new Error('Blade admin audit evidence unavailable.');
            standalone=true;
        }
        if(errors.length)throw new Error('Browser errors: '+errors.join('; '));
        const result={draft_id:detail.draft.id,property:propertyName,verified_items:guide.verified_count,groups:guide.groups,article_links:links.length,
            source_urls:[...allowed],source_count:guide.source_count,exact_passages_checked:citations.length,source_locators_checked:locateLinks.length,historical_draft_id:history.draft_id,viewports:[320,390,768,1440],semantic:'passed',review:'needs_review',publication:'not_published',public_editorial_checked:true,standalone_preview_checked:standalone,console_errors:errors,real_reviews_submitted:0};
        fs.writeFileSync(path.join(outputDirectory,'browser-results.json'),JSON.stringify(result,null,2));
        fs.writeFileSync(path.join(outputDirectory,'guide-detail.json'),JSON.stringify(detail,null,2));
        process.stdout.write('Local guide, source links, evidence inspector, historical version and responsive browser checks passed.\n');
    } finally {await browser.close();}
})().catch(e=>{process.stderr.write(e.message+'\n');process.exitCode=1;});
