(() => {
    'use strict';
    const page = document.body;
    const notice = document.getElementById('demo-update');
    const reload = document.getElementById('demo-reload');
    const message = document.getElementById('demo-update-message');
    let busy = false;
    let ended = false;
    const images = () => document.querySelectorAll('.demo-property-image').forEach(img => {
        const fallback = () => {
            img.hidden = true;
            img.parentElement.querySelector('.demo-artwork-type').hidden = false;
            img.parentElement.setAttribute('aria-label', 'Destination illustration');
        };
        img.addEventListener('error', fallback, {once: true});
        if (img.complete && img.naturalWidth === 0) fallback();
    });
    reload.addEventListener('click', () => ended ? location.assign('/login') : location.reload());
    const checkingAllowed = () => !document.hidden && !busy && !ended
        && !document.activeElement?.closest('form') && !window.getSelection()?.toString();
    async function poll() {
        if (!checkingAllowed()) return;
        busy = true;
        try {
            const response = await fetch(page.dataset.updatesUrl, {headers: {'Accept': 'application/json'}, credentials: 'same-origin', cache: 'no-store', signal: AbortSignal.timeout(20000)});
            if (response.status === 401) {
                ended = true;
                message.textContent = 'Sign in again to see the latest stories.';
                reload.textContent = 'Sign in';
                notice.hidden = false;
                return;
            }
            if (!response.ok) return;
            const data = await response.json();
            if (data.revision === page.dataset.revision) return;
            if (page.dataset.demoIndex !== 'true') {
                message.textContent = 'Updates to this story are available.';
                notice.hidden = false;
                return;
            }
            const next = await fetch(location.href, {headers: {'Accept': 'text/html'}, credentials: 'same-origin', cache: 'no-store', signal: AbortSignal.timeout(20000)});
            if (!next.ok || next.redirected) return;
            const html = new DOMParser().parseFromString(await next.text(), 'text/html');
            if (!html.getElementById('demo-content') || document.activeElement?.closest('form') || window.getSelection()?.toString()) return;
            for (const selector of ['#demo-content', '#stories .demo-section-heading', '#journal-city', '.demo-destination-pills']) {
                const current = document.querySelector(selector);
                const replacement = html.querySelector(selector);
                if (current && replacement) current.replaceWith(replacement);
            }
            page.dataset.revision = html.body.dataset.revision;
            images();
        } catch (_) {
            // A temporary connection failure keeps the saved stories readable; the next poll retries.
        } finally {
            busy = false;
        }
    }
    images();
    const article = document.getElementById('article');
    if (article) {
        const progress = document.getElementById('demo-reading-progress');
        const links = [...document.querySelectorAll('.journal-sidebar nav a, .demo-mobile-contents nav a')];
        const sections = [...article.querySelectorAll('section[id]')];
        let scheduled = false;
        const updateReading = () => {
            scheduled = false;
            const start = article.getBoundingClientRect().top + scrollY;
            const distance = Math.max(1, article.offsetHeight - innerHeight * .4);
            const percent = Math.max(0, Math.min(100, (scrollY - start + innerHeight * .2) / distance * 100));
            progress.style.width = percent + '%';
            const active = sections.filter(section => section.getBoundingClientRect().top <= innerHeight * .35).at(-1) || sections[0];
            links.forEach(link => {
                if (active && link.hash === '#' + active.id) link.setAttribute('aria-current', 'location');
                else link.removeAttribute('aria-current');
            });
        };
        const queueReading = () => {
            if (!scheduled) { scheduled = true; requestAnimationFrame(updateReading); }
        };
        addEventListener('scroll', queueReading, {passive: true});
        addEventListener('resize', queueReading, {passive: true});
        document.querySelectorAll('.demo-mobile-contents a').forEach(link => link.addEventListener('click', () => {
            link.closest('details').open = false;
        }));
        updateReading();
    }
    setInterval(poll, 60000);
    document.addEventListener('visibilitychange', () => { if (!document.hidden) poll(); });
})();
