/* ══════════════════════════════════════════════
   INSULA – Page-level Animations & Interactions
   Used on all sub-pages
   ══════════════════════════════════════════════ */

(function () {
  'use strict';

  document.addEventListener('DOMContentLoaded', () => {

    /* ── SCROLL ANIMATIONS ──────────────────── */
    const targets = document.querySelectorAll(
      '.leistung-card, .pricing-card, .blog-card, .blog-featured-card, ' +
      '.contact-card, .kontakt-info-block, .kontakt-map-placeholder, ' +
      '.kontakt-team-preview, .process-step, .faq-item, .intro-trust-item, ' +
      '.leistungen-intro-visual, '.concat('.section-header, .page-hero-inner')
    );
    targets.forEach(el => el.classList.add('animate-in'));

    const observer = new IntersectionObserver((entries) => {
      entries.forEach(entry => {
        if (entry.isIntersecting) {
          const el = entry.target;
          const parent = el.parentElement;
          const sibs = Array.from(parent.children).filter(c => c.classList.contains(el.classList[0]));
          const idx = sibs.indexOf(el);
          setTimeout(() => el.classList.add('visible'), idx * 80);
          observer.unobserve(el);
        }
      });
    }, { threshold: 0.1, rootMargin: '0px 0px -40px 0px' });

    targets.forEach(el => observer.observe(el));

    /* ── PRODUKTE: Tab toggle ───────────────── */
    const pills = document.querySelectorAll('.toggle-pill');
    if (pills.length) {
      pills.forEach(pill => {
        pill.addEventListener('click', () => {
          pills.forEach(p => p.classList.remove('active'));
          pill.classList.add('active');
          const target = pill.dataset.target;
          document.querySelectorAll('.pricing-section').forEach(sec => {
            sec.classList.toggle('hidden', sec.id !== target);
          });
        });
      });
    }

    /* ── FAQ accordion ──────────────────────── */
    const faqItems = document.querySelectorAll('.faq-item');
    faqItems.forEach(item => {
      const btn = item.querySelector('.faq-question');
      if (!btn) return;
      btn.addEventListener('click', () => {
        const isOpen = item.classList.contains('open');
        faqItems.forEach(i => i.classList.remove('open'));
        if (!isOpen) item.classList.add('open');
      });
    });

    /* ── BLOG filter pills ──────────────────── */
    const filterPills = document.querySelectorAll('.filter-pill');
    if (filterPills.length) {
      filterPills.forEach(pill => {
        pill.addEventListener('click', () => {
          filterPills.forEach(p => p.classList.remove('active'));
          pill.classList.add('active');
          const cat = pill.dataset.cat;
          document.querySelectorAll('.blog-card[data-cat]').forEach(card => {
            if (cat === 'alle' || card.dataset.cat === cat) {
              card.classList.remove('hidden');
            } else {
              card.classList.add('hidden');
            }
          });
        });
      });
    }

    /* ── CONTACT FORM submit ────────────────── */
    const form = document.querySelector('.kontakt-form');
    if (form) {
      form.addEventListener('submit', e => {
        e.preventDefault();
        const btn = form.querySelector('button[type="submit"]');
        const orig = btn.textContent;
        btn.textContent = 'Wird gesendet …';
        btn.disabled = true;
        setTimeout(() => {
          btn.textContent = '✓ Nachricht gesendet!';
          btn.style.background = 'var(--green-700)';
          setTimeout(() => {
            btn.textContent = orig;
            btn.disabled = false;
            btn.style.background = '';
            form.reset();
          }, 3500);
        }, 1200);
      });
    }

    /* ── Newsletter form ────────────────────── */
    const nlForm = document.querySelector('.newsletter-form');
    if (nlForm) {
      nlForm.addEventListener('submit', e => {
        e.preventDefault();
        const btn = nlForm.querySelector('button');
        btn.textContent = '✓ Angemeldet!';
        btn.disabled = true;
        setTimeout(() => { btn.textContent = 'Anmelden'; btn.disabled = false; nlForm.reset(); }, 3000);
      });
    }

  });
})();
