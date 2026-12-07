/* Private client workspace. All state is supplied by the backend projection. */
(() => {
    'use strict';
    const $ = (id) => document.getElementById(id);
    const canReview = document.body.dataset.canReview === 'true';
    let page = 1, selected = null, current = null, busy = false, loading = false;
    const labels = {not_started:'Not started',queued:'Queued',pending:'Queued',running:'Processing',researching:'Researching',verifying:'Verifying',planning:'Planning',generating:'Generating',ready_for_review:'Ready for review',approved:'Approved',updating:'Updating',needs_attention:'Needs attention',overdue:'Overdue',up_to_date:'Up to date',awaiting_content:'Awaiting content',retry_wait:'Retry scheduled',deferred:'Retry scheduled',completed:'Complete',succeeded_changed:'Change found',succeeded_no_change:'Checked · no change',awaiting_verification:'Verifying sources',awaiting_assessment:'Assessing evidence',needs_review:'Needs review',changes_requested:'Changes requested',generated:'Draft ready',not_published:'Not published',exhausted:'Needs attention',failed:'Needs attention',stale:'New version required',waiting_evidence:'Waiting for evidence',waiting_topic:'Waiting for a new topic',waiting_generation:'Waiting to write',requested:'Article requested',no_record:'No record',not_due:'Not due yet',not_checked:'Not checked yet',before_property_record:'Not received yet',ready:'Ready',proposed:'Option ready',chosen:'Chosen',not_chosen:'Not chosen',unavailable:'No longer available',awaiting_review:'Awaiting your review'};
    const label = (value) => labels[value] || 'Processing';
    const date = (value, timezone='UTC') => value ? new Intl.DateTimeFormat(undefined,{timeZone:timezone||'UTC',dateStyle:'medium',timeStyle:'short'}).format(new Date(value)) : '—';
    function node(tag, text, cls) { const el=document.createElement(tag); if(text!==undefined)el.textContent=text; if(cls)el.className=cls; return el; }
    function badge(value) { const tone=['approved','chosen','up_to_date','completed','ready_for_review','generated','succeeded_no_change','succeeded_changed'].includes(value)?'good':['needs_attention','overdue','exhausted','failed'].includes(value)?'danger':['retry_wait','changes_requested','deferred','no_record','waiting_evidence','waiting_topic','proposed','awaiting_review'].includes(value)?'warning':['updating','running','researching','verifying','generating','awaiting_verification','awaiting_assessment'].includes(value)?'working':'neutral'; return node('span',label(value),'pill '+tone); }
    function feedback(message, error=false) { $('feedback').textContent=message; $('feedback').className=error?'error':''; }
    async function api(url, options={}) {
        const response=await fetch(url,{credentials:'same-origin',headers:{Accept:'application/json','Content-Type':'application/json','X-CSRF-TOKEN':document.querySelector('meta[name="csrf-token"]').content},...options});
        let body; try {body=await response.json();}catch {body={};}
        if(document.body.dataset.sessionAccess==='true'&&[401,419].includes(response.status)){window.location.assign(document.body.dataset.login);throw new Error('Please sign in again.');}
        if(!response.ok)throw new Error([401,403,419].includes(response.status)?'This private session expired or access was revoked. Request a new dashboard link.':response.status===422?'Check the action and enter feedback of 3–2,000 characters.':response.status===409?body.message:'Status could not be loaded. Please try again.');
        return body;
    }
    function query(url, params) { const target=new URL(url,location.origin); for(const [key,value] of Object.entries(params))target.searchParams.set(key,value); return target.toString(); }
    async function load() {
        if(loading)return;
        loading=true;
        feedback('');
        $('refresh').disabled=true;
        try {
            const response=await api(query(document.body.dataset.api,{page,per_page:25}));
            const scheduler=response.scheduler;
            const healthy=scheduler?.status==='healthy';
            $('scheduler-status').textContent=healthy
                ? 'Scheduler active. Last heartbeat '+date(scheduler.last_seen_at)+' UTC. '+response.summary.research_overdue+' properties have delayed research.'
                : 'Scheduled automation needs attention: no recent scheduler heartbeat. Saved drafts do not confirm that new checks are running.';
            $('scheduler-status').className=healthy?'notice':'notice error';
            $('summary').replaceChildren();
            for(const [key,title] of [['total','Total properties'],['ready_for_review','Ready for review'],['processing','Processing'],['needs_attention','Needs attention'],['up_to_date','Property facts current'],['research_overdue','Research overdue']]) {
                const card=node('div',undefined,'card');card.append(node('span',title),node('strong',String(response.summary[key])));$('summary').append(card);
            }
            $('observed').textContent='Last refreshed '+date(response.observed_at)+' UTC · Updates automatically every 30 seconds';
            $('sla').textContent=response.sla_days+'-day content SLA';
            $('properties').replaceChildren();
            for(const item of response.data) {
                const tr=node('tr');const name=node('td');name.append(node('strong',item.property_name||item.property_source_id));
                const destination=node('td',item.destination.city);destination.append(node('small',item.destination.timezone||'Timezone setup needed'));
                const daily=node('td');daily.append(node('span',dailyToday(item.daily_today)));
                const research=node('td');research.append(badge(item.research_status));
                if(item.research_health==='overdue'||item.research_health==='needs_attention')research.append(badge(item.research_health));
                if(item.research_due_at)research.append(node('small','Next check '+date(item.research_due_at,item.destination.timezone)));
                const draft=node('td');draft.append(node('small',item.latest_draft_id?'Version '+item.latest_version+' · '+label(item.review_status):'No guide yet'));
                const action=node('td');const open=node('button','Open','secondary');open.addEventListener('click',()=>openDetail(item));action.append(open);
                tr.append(name,destination,daily,research,draft,action);$('properties').append(tr);
            }
            if(!response.data.length){const tr=node('tr');const td=node('td','No properties have been received on this page.','empty');td.colSpan=6;tr.append(td);$('properties').append(tr);}
            $('page-label').textContent='Page '+page+' of '+response.pagination.last_page;
            $('previous').disabled=page<=1;$('next').disabled=page>=response.pagination.last_page;
        } catch(error) {feedback(error.message,true);} finally {$('refresh').disabled=false;loading=false;}
    }
    async function openDetail(item, version=null) {
        selected=item;
        feedback('Loading property content…');
        try {current=(await api(version?query(item.links.detail,{version}):item.links.detail)).data;renderDetail();showTab('detail');feedback('');window.scrollTo({top:0,behavior:'smooth'});}
        catch(error){feedback(error.message,true);}
    }
    function panel(title) {const el=node('section',undefined,'panel aside-panel');el.append(node('h3',title));return el;}
    function sourceProgress(item) {
        const p=item.source_check_progress;
        if(!p)return item.research_status==='running'?'Searching for relevant source pages.':'Research progress will appear after source discovery.';
        const counts=p.checked_pages+' / '+p.total_pages+' source pages checked; '+p.local_items_found+' local evidence items found.';
        if(item.evidence_status==='retry_wait')return counts+' A source check could not finish. Automatic retry '+date(p.retry_at,item.destination.timezone)+'.';
        if(item.evidence_status==='exhausted')return counts+' Source checks need operator attention.';
        if(item.evidence_status==='completed')return counts+' Source checks complete; research assessment determines the next step.';
        return counts+(item.evidence_status==='pending'?' Waiting for the next source-check job.':' Checking facts before using them in an article.');
    }
    function guideCoverage(item) {return item.local_guide_status==='waiting_for_evidence'?'Local guide: waiting for verified research; existing article retained':item.local_guide_status==='upgrade_queued'?'Local guide: upgrade queued':item.local_guide_item_count>0?'Local guide: '+item.local_guide_item_count+' verified items':item.local_guide_status==='unavailable'?'Local guide: no verified places available':'Local guide: not in the current article';}
    function sourceLink(title,url) {const a=node('a',title);try{const u=new URL(url);if(!['https:','http:'].includes(u.protocol)||u.username||u.password)return node('span',title);a.href=u.href;}catch{return node('span',title);}a.target='_blank';a.rel='noopener noreferrer';return a;}
    function articleSource(link) {
        const box=node('div',undefined,'article-sources');
        box.append(sourceLink(link.source_type+' · '+link.name,link.url));
        const evidence=node('details',undefined,'citation-evidence');
        evidence.append(node('summary','Supporting passage: '+link.supports.map(item=>item.name).join(', ')),node('p',link.source_title,'muted'));
        for(const item of link.supports){evidence.append(node('strong',item.name));if(item.locate_url){const locate=node('p');locate.append(sourceLink('Find this place on the source page',item.locate_url));evidence.append(locate);}for(const excerpt of item.excerpts)evidence.append(node('blockquote',excerpt));}
        evidence.append(node('p','Source checked '+date(link.checked_at,current?.destination.timezone),'muted'));box.append(evidence);return box;
    }
    function renderPublicArticle(article, presentation) {
        article.lang=presentation.locale;
        article.append(node('p','THE 9BNB JOURNAL','eyebrow'),node('h1',presentation.title),node('p',presentation.excerpt,'article-deck'));
        for(const section of presentation.sections){const block=node('section');block.append(node('h2',section.heading));
            for(const paragraph of section.paragraphs){if(paragraph.heading)block.append(node('h3',paragraph.heading));block.append(node('p',paragraph.text));
                for(const link of paragraph.links){const p=node('p',undefined,'editorial-link');p.append(sourceLink(link.label+' ↗',link.url));block.append(p);}}
            article.append(block);
        }
        if(presentation.sources.length){const sources=node('section',undefined,'public-sources');sources.append(node('h2','Sources'));const list=node('ul');
            for(const source of presentation.sources){const li=node('li');li.append(sourceLink(source.label,source.url));list.append(li);}sources.append(list);article.append(sources);}
    }
    function paragraphAudit(draft, guide) {
        const audit=node('details',undefined,'paragraph-audit local-evidence');audit.append(node('summary','View evidence by paragraph'));
        for(const [si,section] of draft.sections.entries())for(const [pi,text] of section.paragraphs.entries()){
            const row=node('details',undefined,'citation-evidence');row.append(node('summary',section.heading+' · Paragraph '+(pi+1)),node('p',text));
            for(const fact of guide?.paragraph_evidence?.[si]?.[pi]||[]){row.append(node('strong',fact.kind+' · '+fact.label),node('p',Array.isArray(fact.value)?fact.value.join(', '):String(fact.value)));}
            for(const link of guide?.paragraph_links?.[si]?.[pi]||[])row.append(articleSource(link));audit.append(row);
        }return audit;
    }
    function localResearch(guide) {
        const box=node('div',undefined,'local-research');
        if(!guide||guide.status==='not_requested'){box.append(node('p','This article version has no local guide research attached.','muted'));return box;}
        box.append(node('h4',guide.verified_count?guide.verified_count+' verified local evidence items':'Local guide evidence unavailable'));
        if(guide.source_count)box.append(node('p',guide.source_count+' distinct source pages','muted'));
        if(guide.quality?.warning)box.append(node('p',guide.quality.warning,'source-quality-warning'));
        if(!guide.verified_count)box.append(node('p','Recorded property facts can still support this article.','muted'));
        for(const [group,count] of Object.entries(guide.groups))box.append(node('p',group+': '+count,'muted'));
        if(guide.checked_at)box.append(node('p','Checked: '+date(guide.checked_at,current?.destination.timezone),'muted'));
        for(const item of guide.items){const details=node('details',undefined,'local-evidence');details.append(node('summary',item.name),node('p',item.description));
            details.append(node('p','Category: '+item.category+' · Operating status: '+item.operating_status,'muted'));
            details.append(node('p',item.distance_meters===null?'Destination-level evidence; no measured property distance.':item.distance_meters+' m straight-line distance from verified coordinates.','muted'));
            details.append(node('p',item.geography_excerpt,'muted'));
            details.append(node('p','Checked '+date(item.checked_at,current?.destination.timezone)+' · '+item.source_authority.replaceAll('_',' '),'muted'));
            if(!item.fresh_now)details.append(node('p','Historical evidence: a fresh check is needed before publication.','muted'));
            details.append(node('p',item.source_title,'muted'),sourceLink(item.source_type+' · '+item.publisher,item.source_url));
            const excerpts=node('details');excerpts.append(node('summary','Read supporting evidence'));for(const excerpt of item.excerpts)excerpts.append(node('blockquote',excerpt));details.append(excerpts);box.append(details);
        }return box;
    }
    const reasons={topic_selected:'Verified evidence was found and an article was requested.',
        not_enough_unused_evidence:'No article: the unused verified places are below the minimum (two distinct places and 200 source words), and no fresh event or news item is available.',
        insufficient_topic_detail:'No article: the verified places are below the minimum (two distinct places and 200 source words), and no fresh event or news item is available.',
        fresh_verified_evidence_unavailable:'No article: nothing was verified in the last 7 days (36 hours for events and news).',
        topics_already_covered:'No article: all verified evidence was already used in earlier articles.',
        awaiting_admin_choice:'Topic options are ready. Choose one below; nothing is written until you choose.',
        previous_article_processing:'Waiting: the previous article is still being written or checked.',daily_budget_reached:'Waiting: today’s article limit is used.',
        policy_unavailable:'Waiting: the article policy is not active.',checking_evidence:'Checking evidence.',
        no_record:'No check recorded. The scheduler or computer was not running that day.',not_due:'Not due yet today.',
        before_property_record:'The property had not been received yet.',not_checked:'Not checked yet today.',
        draft_created:'Article created.',grounding_failed:'The written article failed the fact check against its sources.',
        thin_content:'The written article was too thin to keep.',generator_invalid_response:'The AI response did not match the required article format.',
        timely_provider_http_401:'The AI provider rejected the API key.',scheduled_day_expired:'The local day ended before this check could run.',
        provider_request_unavailable:'The AI provider request failed.',provider_rate_limited:'The AI provider asked to wait (rate limit).',
        source_unsupported:'This source page format is not supported.',source_fetch_unavailable:'The source page could not be fetched.',
        attempt_budget_or_day_expired:'The attempt limit was reached or the local day ended.',source_contract_rejected:'The source content failed verification rules.',
        verification_unavailable:'The verification step could not finish.',factual_or_editorial_checks_failed:'The section failed factual or editorial checks.',
        budget_or_evidence_expired:'The evidence expired before writing.',section_contract_rejected:'The section did not match the required format.',
        queue_unavailable:'The job queue was unavailable; retry scheduled.',incomplete_discovery:'The source search was incomplete.',source_stale:'The provider returned an old cached copy of the page; retried later.'};
    const reason=(code)=>code?(reasons[code]||code.replaceAll('_',' ')):'';
    const holdNames={primary_source_required:'needs a primary source',duplicate_place:'repeats the same place',unsupported_superlative:'unsupported ranking or superlative',
        news_attendance_claim:'news written as an invitation',stale_timely_source:'event source is no longer fresh',unknown_claim:'unverified claim'};
    const themes={upcoming_events:'Upcoming events',visitor_news:'Visitor news',dated_events:'Dated local updates',food_and_dining:'Food and dining',museums_and_culture:'Museums and culture',parks_and_activities:'Parks and activities',local_history:'Local history',shopping_and_markets:'Shopping and markets'};
    const shortDate=(value)=>value?new Intl.DateTimeFormat(undefined,{timeZone:'UTC',dateStyle:'medium'}).format(new Date(value+'T12:00:00Z')):'';
    function dailyToday(today) {
        if(!today)return 'Not part of daily articles';
        if(today.draft_id)return 'Article #'+today.draft_id+' today';
        if(today.reason==='awaiting_admin_choice')return 'Topic options ready: choose one';
        return label(today.status)+(today.reason?' · '+reason(today.reason):'');
    }
    const refreshDetail=(result)=>{current=result.data;renderDetail();};
    function evidenceList(items, claims) {
        const list=node('ul');for(const i of items){const li=node('li');
            const when=i.kind==='event'?(i.starts_on===i.ends_on?shortDate(i.starts_on):shortDate(i.starts_on)+' – '+shortDate(i.ends_on)):i.kind==='news'?'Published '+shortDate(i.published_on):(i.category||'place');
            li.append(node('strong',i.name),document.createTextNode(' · '+when+(i.venue?' · '+i.venue:'')+' '));
            if(i.source_url)li.append(sourceLink((i.primary_source?'Official source':'Source')+' ↗',i.source_url));list.append(li);}
        if(claims)list.append(node('li',claims+' dated statement(s) from destination research'));
        return list;
    }
    /** Today's verified topic options with the advisory AI comparison; choosing is the editor's decision. */
    function renderOptions(day, links, after) {
        const choices=node('div');choices.append(node('h4','Article topic options'));
        if(day.options.some(o=>o.can_choose))choices.append(node('p','Choose the topic you prefer. Only the chosen topic is written; it then appears for your approval.','muted'));
        const advice=day.advice;
        if(advice){const tip=node('div',undefined,'ai-advice');tip.append(node('strong','AI suggestion'),node('p',advice.recommended_position?'Recommended: Option '+advice.recommended_position+'.':'The assistant does not recommend any of these options.'),node('p',advice.recommendation));
            tip.append(node('p',advice.current?'Advice only: check the sources yourself; you make the choice.':'These options changed after this suggestion was written; it may be out of date.','muted'));choices.append(tip);}
        else if(day.options.some(o=>o.status==='proposed'))choices.append(node('p','The AI suggestion appears here a few minutes after the options are ready.','muted'));
        for(const o of day.options){const box=node('div',undefined,'option-card');
            const head=node('p');head.append(node('strong','Option '+o.position+': '+o.title+' '),badge(o.status));
            if(advice?.current&&advice.recommended_position===o.position)head.append(node('span',' AI recommends','pill good'));box.append(head);
            box.append(node('p',o.explanation.summary),node('p',o.explanation.why,'muted'));
            const ins=o.insights||{};box.append(node('p',[ins.timing,ins.verified_hours_ago===null||ins.verified_hours_ago===undefined?null:'Verified '+ins.verified_hours_ago+' h ago',
                ins.sources===undefined?null:ins.official_sources+' official of '+ins.sources+' source page'+(ins.sources===1?'':'s'),ins.length].filter(Boolean).join(' · '),'option-insights'));
            const ai=advice?.current?advice.options?.[o.position]:null;
            if(ai){const note=node('div',undefined,'ai-option');note.append(node('p','Suggested headline: '+ai.headline),node('p','Strengths: '+ai.strengths));if(ai.cautions)note.append(node('p','Cautions: '+ai.cautions));box.append(note);}
            box.append(evidenceList(o.explanation.items,o.explanation.claims));
            if(canReview&&o.can_choose){const pick=node('button','Choose this topic');pick.addEventListener('click',()=>choose(links,o.id,after));box.append(pick);}
            choices.append(box);}
        return choices;
    }
    /** A written daily article with its fact check, sources, holds and the editor's approval actions. */
    function renderArticle(a, links, after) {
        const box=node('div',undefined,'article-review');
        const p=node('p');p.append(node('strong','#'+a.id+' '+a.title),document.createTextNode(' · '+a.word_count+' words · '));
        if(a.preview_url){const link=node('a','Read article ↗');link.href=a.preview_url;link.target='_blank';link.rel='noopener noreferrer';p.append(link);}
        p.append(document.createTextNode(' '),badge(a.review_status));box.append(p);
        box.append(node('p',a.fact_check==='passed'?'Fact check: every paragraph was checked against its cited sources and passed.':'Fact check: not passed; this version cannot be approved.','muted'));
        if(a.sources?.length){const src=node('p','Sources used: ','muted');a.sources.forEach((s,i)=>{if(i)src.append(document.createTextNode(' · '));src.append(sourceLink(s.label,s.url));});box.append(src);}
        if(a.holds.length)box.append(node('p','Editorial hold: '+[...new Set(a.holds)].map(h=>holdNames[h]||h.replaceAll('_',' ')).join(', ')+'. Not approvable until corrected.','source-quality-warning'));
        if(a.review_status==='approved')box.append(node('p','Approved: shown on the demo website. 9bnb.com publishing remains off.','muted'));
        if(canReview&&a.review_status!=='approved'){const notes=node('textarea');notes.maxLength=2000;notes.placeholder='Feedback if you want changes (optional for approval).';notes.setAttribute('aria-label','Feedback for article #'+a.id);
            const actions=node('div',undefined,'actions');
            if(a.can_approve){const ok=node('button','Approve for demo website');ok.addEventListener('click',()=>dailyReview(links,a.id,'approved',notes.value,after));actions.append(ok);}
            const change=node('button','Request changes','secondary');change.addEventListener('click',()=>dailyReview(links,a.id,'changes_requested',notes.value,after));actions.append(change);
            box.append(notes,actions);}
        return box;
    }
    function dailyPanel(daily, timezone) {
        const box=panel('Daily research & articles');
        if(!daily?.included){box.append(node('p','This property is not part of the daily research and article automation.','muted'));return box;}
        box.append(facts([['Local time now',date(daily.local_now,daily.timezone)+' ('+daily.timezone+')'],
            ['Next events & news research',date(daily.schedule.next_research_at,daily.timezone)],
            ['Next article check',date(daily.schedule.next_article_check_at,daily.timezone)],
            ['Evidence right now',daily.today.planner_reason==='topic_selected'?'Ready for an article: '+(themes[daily.today.planned_theme]||daily.today.planned_theme):reason(daily.today.planner_reason)]]));
        box.append(node('p','Events and news are researched daily from '+String(daily.schedule.research_hour).padStart(2,'0')+':00 and articles are checked from '+String(daily.schedule.article_hour).padStart(2,'0')+':00 local time. An article is written only when enough fresh verified evidence exists.','muted'));
        for(const day of daily.days){
            const card=node('details',undefined,'local-evidence day-card');card.open=day.is_today;
            const summary=node('summary');summary.append(node('strong',shortDate(day.date)+(day.is_today?' (today)':'')),document.createTextNode(' · '));
            if(day.articles.length)summary.append(node('span',day.articles.length+' article'+(day.articles.length>1?'s':''),'pill good'));
            else summary.append(badge(day.generation?.status||day.article_status));
            if(day.research)summary.append(node('span',' '+day.research.items.length+' verified events/news','muted'));
            card.append(summary);
            if(day.options.length)card.append(renderOptions(day,selected.links,refreshDetail));
            const article=node('div');article.append(node('h4','Article'));
            if(day.topic)article.append(node('p','Topic: '+(themes[day.topic.theme]||day.topic.theme)+(day.topic.title_hint?' — '+day.topic.title_hint:'')));
            for(const a of day.articles)article.append(renderArticle(a,selected.links,refreshDetail));
            if(day.generation&&!day.articles.length)article.append(node('p','Writing: '+label(day.generation.status)+' · '+reason(day.generation.reason),'muted'));
            if(!day.articles.length&&!day.generation)article.append(node('p',reason(day.article_reason||day.article_status),'muted'));
            card.append(article);
            const research=node('div');research.append(node('h4','Events & news research'));
            if(!day.research)research.append(node('p','No events & news research run for this day.','muted'));
            else{
                if(day.research.items.length){const list=node('ul');for(const i of day.research.items){const li=node('li');
                    const when=i.kind==='event'?(i.starts_on===i.ends_on?shortDate(i.starts_on):shortDate(i.starts_on)+' – '+shortDate(i.ends_on)):'Published '+shortDate(i.published_on);
                    li.append(node('strong',(i.kind==='event'?'Event':'News')+': '+(i.name||'Untitled')),document.createTextNode(' · '+when+(i.venue?' · '+i.venue:'')+(i.status&&i.status!=='scheduled'?' · '+i.status:'')+' · '));
                    li.append(sourceLink(i.source_title||i.source_url,i.source_url));list.append(li);}research.append(list);}
                else research.append(node('p','No event or news item was verified from the checked sources.','muted'));
                const sources=node('details');sources.append(node('summary','Source checks ('+day.research.tasks.length+')'));const list=node('ul');
                for(const t of day.research.tasks){const li=node('li');li.append(t.url?sourceLink(t.url,t.url):node('span','Search for new official pages'),document.createTextNode(' · '),badge(t.status));
                    if(t.reason)li.append(node('small',' '+reason(t.reason)));list.append(li);}
                sources.append(list);research.append(sources);
                const ed=day.research.editorial;
                if(ed){const e=node('div');e.append(node('h4','Editorial section'),badge(ed.status==='ready'?'completed':ed.status));
                    if(ed.section){e.append(node('p',ed.section.heading,'muted'));for(const para of ed.section.paragraphs||[])e.append(node('blockquote',para.text));}
                    if(ed.reason)e.append(node('p',reason(ed.reason),'muted'));research.append(e);}
            }
            card.append(research);box.append(card);
        }
        return box;
    }
    function facts(items) {const dl=node('dl',undefined,'facts');for(const [title,value] of items){const pair=node('div');pair.append(node('dt',title),node('dd',value||'—'));dl.append(pair);}return dl;}
    function renderDetail() {
        const item=current;let root=$('property-detail');root.replaceChildren();
        const header=node('div',undefined,'detail-heading');const title=node('div');title.append(node('h2',item.property_name),node('p',[item.destination.city,item.destination.region].filter(Boolean).join(', '),'muted'));header.append(title);root.append(header);
        root.append(dailyPanel(item.daily,item.destination.timezone));
        // The property-guide workflow and technical research detail stay available but out of the editor's way.
        const tech=node('details',undefined,'technical');tech.append(node('summary','Property guide article & technical details (SEO, research, versions, timeline)'));root.append(tech);
        root=tech;
        const note=node('div',undefined,'notice');note.append(badge(item.freshness_status),node('span','Latest content: '+item.freshness_note));root.append(note);
        root.append(node('p',guideCoverage(item),'muted'));
        root.append(node('p',sourceProgress(item),'notice'));
        if(item.generation_status==='retry_wait')root.append(node('p','Article writing could not finish. Automatic retry '+date(item.next_retry_at,item.destination.timezone)+'. '+(item.latest_draft_id?'Your saved article remains available.':'The article will appear after it passes validation.'),'notice'));
        else if(['queued','pending','running'].includes(item.generation_status))root.append(node('p','A new article version is queued or being written and checked. '+(item.latest_draft_id?'The saved version below remains available until the new one passes validation.':'It will appear after it passes validation.'),'notice'));
        if(item.draft_coverage==='property_summary'&&item.draft?.is_latest)root.append(node('p','This is a short property summary. A fuller local article needs fresh verified destination material. Previous article versions remain available below.','notice'));
        if(item.draft&&!item.draft.is_latest)root.append(node('p','Viewing historical draft V'+item.draft.version+' from property version '+item.draft.property_snapshot_id+'. The current draft is V'+item.latest_version+'.','notice'));
        if(item.attention_reason)root.append(node('p',item.attention_reason,'muted'));
        const grid=node('div',undefined,'detail-grid'), main=node('div'), side=node('aside');grid.append(main,side);root.append(grid);
        const identity=panel('Property & activity');identity.append(facts([['Local timezone',item.destination.timezone||'UTC (location timezone not configured)'],['Property version',String(item.property_snapshot_id)],['Source ID',item.property_source_id],['Property updated',date(item.property_updated_at,item.destination.timezone)],['AI detected update',date(item.ai_detected_at,item.destination.timezone)],['Latest AI activity',date(item.last_ai_activity_at,item.destination.timezone)],['Last research check',date(item.last_research_at,item.destination.timezone)],['Next research check',date(item.next_research_at,item.destination.timezone)],['Next retry',date(item.next_retry_at,item.destination.timezone)],['Freshness deadline',date(item.sla_due_at,item.destination.timezone)],['Publication',label(item.publication_status)]]));main.append(identity);
        const article=node('article',undefined,'panel article');main.append(article);
        if(item.image_url){const image=node('img');image.className='hero';image.src=item.image_url;image.alt=item.property_name+' listing photo';image.loading='lazy';image.addEventListener('error',()=>image.replaceWith(node('p','The listing photo is temporarily unavailable.','muted')));article.append(image);}
        if(item.public_article){renderPublicArticle(article,item.public_article);}
        else article.append(node('h2','Your article is in progress'),node('p','The latest research and generation state is shown above. This page will display the saved draft when generation completes.'));
        const versions=panel('Draft versions');if(item.versions.length){const select=node('select');select.setAttribute('aria-label','View a draft version');for(const v of item.versions){const option=node('option','V'+v.version+' · Property version '+v.property_snapshot_id+' · '+date(v.generated_at,item.destination.timezone));option.value=v.draft_id;option.selected=item.draft?.id===v.draft_id;select.append(option);}select.addEventListener('change',()=>openDetail(selected,select.value));versions.append(select,node('p','Each draft retains its original property version and article.','muted'));if(item.versions_truncated)versions.append(node('p','Showing the latest 100 versions. Older versions remain available through the API.','muted'));}else versions.append(node('p','No saved versions yet.','muted'));side.append(versions);
        const seo=panel('SEO details');if(item.seo){for(const [key,title] of [['seo_title','SEO title'],['meta_description','Meta description'],['slug','Slug'],['h1','Main heading']]){const row=node('div',undefined,'seo-row');row.append(node('strong',title),node('p',item.seo[key]||'—'));seo.append(row);}seo.append(node('p','Derived from recorded property facts.','muted'));}else seo.append(node('p','SEO is waiting for the preceding workflow stages.','muted'));side.append(seo);
        const evidence=panel('Research & sources');evidence.append(localResearch(item.local_guide));const cycle=node('details',undefined,'local-evidence');cycle.append(node('summary','Latest destination check'),badge(item.evidence_status));cycle.append(node('p',item.sources_verified===0?'No dated destination claims qualified in this check. Local guide evidence is shown separately above.':item.sources_verified===null?'The current source check has not completed.':item.sources_verified+' verified destination sources in the current check.','muted'));if(item.sources.length)cycle.append(node('p','Destination sources used in this draft: '+item.sources.map(s=>s.domain).join(', '),'muted'));evidence.append(cycle);side.append(evidence);
        const review=panel('Editorial review');review.append(badge(item.draft?.review_status||item.review_status));
        if(item.website_preview_url){const preview=node('a','Open website preview');preview.href=item.website_preview_url;preview.target='_blank';preview.rel='noopener noreferrer';const linkRow=node('p');linkRow.append(preview);review.append(linkRow);}
        if(item.draft){evidence.append(paragraphAudit(item.draft,item.local_guide));review.append(node('p','Generated '+date(item.draft.generated_at,item.destination.timezone)+' · '+item.draft.provider+' / '+item.draft.model,'muted'));}
        if(item.draft)review.append(node('p',item.draft.semantic_grounding_status==='passed'?'Checked against its cited facts.':'Historical draft: a new version checked against its cited facts is required before approval.','muted'));
        if(canReview&&item.can_review){const labelEl=node('label','Feedback for changes or regeneration');labelEl.htmlFor='review-notes';const notes=node('textarea');notes.id='review-notes';notes.maxLength=2000;notes.placeholder='Describe the editorial changes you want.';review.append(labelEl,notes);const actions=node('div',undefined,'actions');for(const [action,title] of [['reviewed','Mark reviewed'],['approved','Approve'],['changes_requested','Request changes'],['regenerate','Regenerate']]){const button=node('button',title,action==='approved'?'':'secondary');button.disabled=(action==='regenerate'&&!item.can_regenerate)||(action==='approved'&&!item.can_approve);button.addEventListener('click',()=>act(action,notes.value));actions.append(button);}review.append(actions,node('p','Regenerate creates a new version from current facts and your feedback.','muted'));}
        else review.append(node('p',!canReview?'This is a read-only review link.':item.draft?'Select the latest draft based on current property facts to review.':'Review actions become available after a draft is saved.','muted'));side.append(review);
        const activity=panel('Activity timeline'), timeline=node('ol',undefined,'timeline');for(const event of item.timeline){const li=node('li');li.append(node('strong',event.label),node('time',date(event.at,item.destination.timezone)));if(event.notes)li.append(node('p',event.notes));timeline.append(li);}activity.append(timeline);main.append(activity);
    }
    async function choose(links,optionId,after) {
        if(busy)return;busy=true;feedback('Saving your topic choice…');
        try {const result=await api(links.choose,{method:'POST',body:JSON.stringify({option_id:optionId})});await after(result);feedback(result.message);}
        catch(error){feedback(error.message,true);}finally{busy=false;}
    }
    async function dailyReview(links,draftId,action,notes,after) {
        if(busy)return;
        if(action==='changes_requested'&&notes.trim().length<3){feedback('Add at least three characters of editorial feedback.',true);return;}
        busy=true;
        try {const result=await api(links.daily_review,{method:'POST',body:JSON.stringify({draft_id:draftId,action,notes,idempotency_key:crypto.randomUUID()})});await after(result);feedback(result.message);}
        catch(error){feedback(error.message,true);}finally{busy=false;}
    }
    async function act(action,notes) {
        if(busy)return;
        if(['changes_requested','regenerate'].includes(action)&&notes.trim().length<3){feedback('Add at least three characters of editorial feedback.',true);return;}
        busy=true;document.querySelectorAll('.actions button').forEach(b=>b.disabled=true);
        try {const result=await api(selected.links.action,{method:'POST',body:JSON.stringify({draft_id:current.latest_draft_id,action,notes,idempotency_key:crypto.randomUUID()})});current=result.data;renderDetail();feedback(result.message);}
        catch(error){feedback(error.message,true);renderDetail();}finally{busy=false;}
    }
    let tab='review';
    function showTab(name) {
        tab=name;selected=name==='detail'?selected:null;
        $('review').hidden=name!=='review';$('overview').hidden=name!=='overview';$('detail').hidden=name!=='detail';
        document.querySelectorAll('.studio-tabs [data-tab]').forEach(b=>b.dataset.tab===(name==='detail'?'overview':name)?b.setAttribute('aria-current','page'):b.removeAttribute('aria-current'));
    }
    async function loadReview() {
        try {
            const data=await api(document.body.dataset.reviewApi);
            const health=$('review-health');health.replaceChildren();health.className='health-panel '+(data.health.status==='ok'?'health-ok':'health-attention');
            health.append(node('strong',data.health.status==='ok'?'✓ All systems running':'⚠ Needs attention'),node('span',' · checked '+date(data.health.checked_at)+' (refreshes every minute)','muted'));
            if(data.health.issues.length){const list=node('ul');for(const issue of data.health.issues)list.append(node('li',issue));health.append(list);}
            const researchLabels={not_due:'not due yet',starting:'starting',running:'in progress',done:'done',missing:'NOT STARTED'};
            const cities=node('p',undefined,'health-cities');for(const c of data.health.cities){cities.append(node('span',c.city+' ('+c.local_time+'): research '+researchLabels[c.research]+(c.research==='done'||c.research==='running'?' · '+c.completed+' checked, '+c.failed+' failed'+(c.open?', '+c.open+' open':''):''),'pill '+(c.research==='missing'?'danger':c.research==='done'?'good':'neutral')));}
            health.append(cities);
            const counts=[['Topics to choose',data.choose.length],['Articles to review',data.review.length],['Nothing to do today',data.idle.length]];
            $('review-count').textContent=data.choose.length+data.review.length?'('+(data.choose.length+data.review.length)+')':'';
            $('review-summary').replaceChildren(...counts.map(([title,value])=>{const card=node('div',undefined,'card');card.append(node('span',title),node('strong',String(value)));return card;}));
            const reloadReview=()=>loadReview();
            const chooseBox=$('review-choose');chooseBox.replaceChildren();
            if(!data.choose.length)chooseBox.append(node('p','No topics are waiting for your choice. New options appear about an hour after each property’s daily research (morning in Dubai).','muted'));
            for(const item of data.choose){const card=node('section',undefined,'review-card');card.append(node('h3',item.property_name+' · '+item.city));card.append(renderOptions(item.day,item.links,reloadReview));chooseBox.append(card);}
            const articleBox=$('review-articles');articleBox.replaceChildren();
            if(!data.review.length)articleBox.append(node('p','No articles are waiting for review.','muted'));
            for(const item of data.review){const card=node('section',undefined,'review-card');card.append(node('h3',item.property_name+' · '+item.city+' · '+shortDate(item.date)));card.append(renderArticle(item.article,item.links,reloadReview));articleBox.append(card);}
            const idle=$('review-idle');idle.replaceChildren();
            for(const item of data.idle){const tr=node('tr');const name=node('td');name.append(node('strong',item.property_name),node('small',item.city));
                const today=item.generation?label(item.generation.status)+' · '+reason(item.generation.reason):reason(item.reason||item.status);
                tr.append(name,node('td',today),node('td',date(item.next_research_at,item.timezone)),node('td',date(item.next_article_check_at,item.timezone)));idle.append(tr);}
            if(!data.idle.length){const tr=node('tr');const td=node('td','Every property has something to review today.','empty');td.colSpan=4;tr.append(td);idle.append(tr);}
        } catch(error){feedback(error.message,true);}
    }
    document.querySelectorAll('.studio-tabs [data-tab]').forEach(b=>b.addEventListener('click',()=>{feedback('');showTab(b.dataset.tab);b.dataset.tab==='review'?loadReview():load();}));
    $('review-refresh').addEventListener('click',()=>loadReview());
    $('back').addEventListener('click',()=>{showTab('overview');feedback('');load();});
    $('refresh').addEventListener('click',()=>selected?openDetail(selected):load());
    $('previous').addEventListener('click',()=>{page--;load();});$('next').addEventListener('click',()=>{page++;load();});
    setInterval(()=>{if(document.hidden||busy||loading)return;if(tab==='overview')load();if(tab==='review'&&!document.activeElement?.matches('textarea'))loadReview();},60000);
    showTab('review');load();loadReview();
})();
