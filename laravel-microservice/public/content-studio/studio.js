document.querySelectorAll('[data-print-draft]').forEach(button => button.addEventListener('click', () => window.print()));
document.querySelectorAll('[data-property-photo]').forEach(img => img.addEventListener('error', () => { img.closest('figure').hidden = true; }));
const links = [...document.querySelectorAll('.section-nav a')];
links.forEach(link => link.addEventListener('click', () => {
    links.forEach(item => item.classList.toggle('active', item === link));
}));
