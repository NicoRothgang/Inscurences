/* ══════════════════════════════════════════════
   INSULA – Shared Components (Nav + Footer)
   ══════════════════════════════════════════════ */

(function () {
  'use strict';

  const NAV_LINKS = [
    { label: 'Home',       href: 'index.html',       key: 'home' },
    { label: 'Leistungen', href: 'leistungen.html',  key: 'leistungen' },
    { label: 'Produkte',   href: 'produkte.html',    key: 'produkte' },
    { label: 'Blog',       href: 'blog.html',        key: 'blog' },
    { label: 'Kontakt',    href: 'kontakt.html',     key: 'kontakt' },
  ];

  const currentPage = document.body.dataset.page || 'home';

  /* ── NAV ──────────────────────────────────── */
  function buildNav() {
    const linksHTML = NAV_LINKS.map(l => `
      <a href="${l.href}" class="${l.key === currentPage ? 'active' : ''}">${l.label}</a>
    `).join('');

    return `
      <header class="nav-wrapper" id="navbar">
        <div class="container nav-inner">
          <a href="index.html" class="logo">
            <span class="logo-icon">
              <svg width="28" height="28" viewBox="0 0 28 28" fill="none">
                <path d="M14 2L3 7.5V14c0 6.075 4.667 11.75 11 13 6.333-1.25 11-6.925 11-13V7.5L14 2Z" fill="url(#logoGradN)"/>
                <path d="M9 13.5l3.5 3.5 6.5-7" stroke="#fff" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"/>
                <defs>
                  <linearGradient id="logoGradN" x1="3" y1="2" x2="25" y2="27" gradientUnits="userSpaceOnUse">
                    <stop stop-color="#22C55E"/>
                    <stop offset="1" stop-color="#16A34A"/>
                  </linearGradient>
                </defs>
              </svg>
            </span>
            <span class="logo-text">Insula</span>
          </a>
          <nav class="nav-links">
            ${linksHTML}
            <button class="btn-search" aria-label="Suchen">
              <svg width="18" height="18" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2"><circle cx="11" cy="11" r="8"/><path d="m21 21-4.35-4.35"/></svg>
            </button>
          </nav>
          <a href="kontakt.html" class="btn btn-primary nav-cta">Angebot anfragen</a>
          <button class="nav-toggle" id="navToggle" aria-label="Menü">
            <span></span><span></span><span></span>
          </button>
        </div>
      </header>
    `;
  }

  /* ── FOOTER ───────────────────────────────── */
  function buildFooter() {
    return `
      <footer class="footer">
        <div class="container footer-inner">
          <div class="footer-brand">
            <a href="index.html" class="logo logo-white">
              <span class="logo-icon">
                <svg width="28" height="28" viewBox="0 0 28 28" fill="none">
                  <path d="M14 2L3 7.5V14c0 6.075 4.667 11.75 11 13 6.333-1.25 11-6.925 11-13V7.5L14 2Z" fill="url(#logoGradF)"/>
                  <path d="M9 13.5l3.5 3.5 6.5-7" stroke="#fff" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"/>
                  <defs>
                    <linearGradient id="logoGradF" x1="3" y1="2" x2="25" y2="27" gradientUnits="userSpaceOnUse">
                      <stop stop-color="#22C55E"/>
                      <stop offset="1" stop-color="#16A34A"/>
                    </linearGradient>
                  </defs>
                </svg>
              </span>
              <span>Insula</span>
            </a>
            <p>Ihr verlässlicher Partner für alle Versicherungsfragen. Seit über 20 Jahren schützen wir das, was Ihnen wichtig ist.</p>
            <div class="footer-socials">
              <a href="#" aria-label="Facebook">
                <svg width="18" height="18" viewBox="0 0 24 24" fill="currentColor"><path d="M18 2h-3a5 5 0 00-5 5v3H7v4h3v8h4v-8h3l1-4h-4V7a1 1 0 011-1h3z"/></svg>
              </a>
              <a href="#" aria-label="Twitter">
                <svg width="18" height="18" viewBox="0 0 24 24" fill="currentColor"><path d="M23 3a10.9 10.9 0 01-3.14 1.53 4.48 4.48 0 00-7.86 3v1A10.66 10.66 0 013 4s-4 9 5 13a11.64 11.64 0 01-7 2c9 5 20 0 20-11.5a4.5 4.5 0 00-.08-.83A7.72 7.72 0 0023 3z"/></svg>
              </a>
              <a href="#" aria-label="LinkedIn">
                <svg width="18" height="18" viewBox="0 0 24 24" fill="currentColor"><path d="M16 8a6 6 0 016 6v7h-4v-7a2 2 0 00-2-2 2 2 0 00-2 2v7h-4v-7a6 6 0 016-6zM2 9h4v12H2z"/><circle cx="4" cy="4" r="2"/></svg>
              </a>
              <a href="#" aria-label="Instagram">
                <svg width="18" height="18" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2"><rect x="2" y="2" width="20" height="20" rx="5" ry="5"/><path d="M16 11.37A4 4 0 1112.63 8 4 4 0 0116 11.37z"/><line x1="17.5" y1="6.5" x2="17.51" y2="6.5"/></svg>
              </a>
            </div>
          </div>
          <div class="footer-col">
            <h5>Unsere Leistungen</h5>
            <ul>
              <li><a href="leistungen.html">Familienversicherung</a></li>
              <li><a href="leistungen.html">Lebensversicherung</a></li>
              <li><a href="leistungen.html">Krankenversicherung</a></li>
              <li><a href="leistungen.html">Hausratversicherung</a></li>
              <li><a href="leistungen.html">Kfz-Versicherung</a></li>
              <li><a href="leistungen.html">Unternehmensschutz</a></li>
            </ul>
          </div>
          <div class="footer-col">
            <h5>Kurzlinks</h5>
            <ul>
              <li><a href="#">Über uns</a></li>
              <li><a href="#">Karriere</a></li>
              <li><a href="#">Presse</a></li>
              <li><a href="blog.html">Blog</a></li>
              <li><a href="#">Partner werden</a></li>
            </ul>
          </div>
          <div class="footer-col">
            <h5>Unser Büro</h5>
            <address>
              Hauptstraße 45<br />
              10115 Berlin<br />
              Deutschland
            </address>
            <a href="tel:+498001234567" class="footer-phone">+49 800 123 456 7</a>
            <a href="mailto:info@insula-versicherung.de" class="footer-email">info@insula-versicherung.de</a>
          </div>
        </div>
        <div class="footer-bottom">
          <div class="container footer-bottom-inner">
            <p>© 2026 Insula Versicherung GmbH. Alle Rechte vorbehalten.</p>
            <div class="footer-bottom-links">
              <a href="#">Datenschutz</a>
              <a href="#">Impressum</a>
              <a href="#">AGB</a>
              <a href="#">Cookie-Einstellungen</a>
            </div>
          </div>
        </div>
      </footer>
    `;
  }

  /* ── INJECT ───────────────────────────────── */
  const navPlaceholder = document.getElementById('nav-placeholder');
  const footerPlaceholder = document.getElementById('footer-placeholder');
  if (navPlaceholder)    navPlaceholder.outerHTML    = buildNav();
  if (footerPlaceholder) footerPlaceholder.outerHTML = buildFooter();

  /* ── SHARED: Navbar scroll ────────────────── */
  document.addEventListener('DOMContentLoaded', () => {
    const navbar = document.getElementById('navbar');
    if (navbar) {
      const onScroll = () => navbar.classList.toggle('scrolled', window.scrollY > 40);
      window.addEventListener('scroll', onScroll, { passive: true });
      onScroll();
    }

    /* Mobile menu */
    const toggle = document.getElementById('navToggle');
    if (!toggle) return;

    const mob = document.createElement('nav');
    mob.className = 'nav-mobile';
    mob.innerHTML = `
      <button class="nav-mobile-close" aria-label="Schließen">✕</button>
      ${NAV_LINKS.map(l => `<a href="${l.href}" class="${l.key === currentPage ? 'active' : ''}">${l.label}</a>`).join('')}
      <a href="kontakt.html" class="btn btn-primary">Angebot anfragen</a>
    `;
    document.body.appendChild(mob);

    const close = () => { mob.classList.remove('open'); document.body.style.overflow = ''; };
    toggle.addEventListener('click', () => { mob.classList.add('open'); document.body.style.overflow = 'hidden'; });
    mob.querySelector('.nav-mobile-close').addEventListener('click', close);
    mob.querySelectorAll('a').forEach(a => a.addEventListener('click', close));
  });

})();
