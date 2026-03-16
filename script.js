/* ══════════════════════════════════════════════
   INSULA – Interactive Scripts
   ══════════════════════════════════════════════ */

(function () {
  'use strict';

  /* ── NAVBAR scroll behavior ──────────────────── */
  const navbar = document.getElementById('navbar');
  if (navbar) {
    const handleScroll = () => {
      if (window.scrollY > 40) {
        navbar.classList.add('scrolled');
      } else {
        navbar.classList.remove('scrolled');
      }
    };
    window.addEventListener('scroll', handleScroll, { passive: true });
    handleScroll();
  }

  /* ── MOBILE MENU ─────────────────────────────── */
  const navToggle = document.getElementById('navToggle');
  let mobileMenu = null;

  if (navToggle) {
    mobileMenu = document.createElement('nav');
    mobileMenu.className = 'nav-mobile';
    mobileMenu.setAttribute('role', 'dialog');
    mobileMenu.setAttribute('aria-modal', 'true');
    mobileMenu.innerHTML = `
      <button class="nav-mobile-close" aria-label="Menü schließen">✕</button>
      <a href="#">Home</a>
      <a href="#">Leistungen</a>
      <a href="#">Produkte</a>
      <a href="#">Blog</a>
      <a href="#kontakt">Kontakt</a>
      <a href="#kontakt" class="btn btn-primary">Angebot anfragen</a>
    `;
    document.body.appendChild(mobileMenu);

    const closeBtn = mobileMenu.querySelector('.nav-mobile-close');

    navToggle.addEventListener('click', () => {
      mobileMenu.classList.add('open');
      document.body.style.overflow = 'hidden';
    });

    closeBtn.addEventListener('click', closeMobileMenu);
    mobileMenu.addEventListener('click', (e) => {
      if (e.target.tagName === 'A') closeMobileMenu();
    });

    function closeMobileMenu() {
      mobileMenu.classList.remove('open');
      document.body.style.overflow = '';
    }
  }

  /* ── SCROLL ANIMATIONS ───────────────────────── */
  const animateElements = document.querySelectorAll(
    '.service-card, .highlight-card, .benefit-tile, .stat-item, ' +
    '.blog-card, .team-card, .coverage-stat, .stats-feature, ' +
    '.section-header, .coverage-visual, .stats-visual, .benefit-img-wrap'
  );

  animateElements.forEach(el => el.classList.add('animate-in'));

  const observer = new IntersectionObserver(
    (entries) => {
      entries.forEach((entry, i) => {
        if (entry.isIntersecting) {
          const delay = entry.target.dataset.delay || 0;
          setTimeout(() => {
            entry.target.classList.add('visible');
          }, delay);
          observer.unobserve(entry.target);
        }
      });
    },
    { threshold: 0.12, rootMargin: '0px 0px -40px 0px' }
  );

  animateElements.forEach((el, index) => {
    // Stagger siblings in grids
    const parent = el.parentElement;
    const siblings = Array.from(parent.children).filter(c => c.classList.contains(el.classList[0]));
    const siblingIndex = siblings.indexOf(el);
    el.dataset.delay = siblingIndex * 80;
    observer.observe(el);
  });

  /* ── PROGRESS BARS ANIMATION ─────────────────── */
  const progressObserver = new IntersectionObserver(
    (entries) => {
      entries.forEach(entry => {
        if (entry.isIntersecting) {
          entry.target.style.width = entry.target.getAttribute('data-width') || entry.target.style.width;
          progressObserver.unobserve(entry.target);
        }
      });
    },
    { threshold: 0.5 }
  );

  document.querySelectorAll('.progress-fill').forEach(bar => {
    const target = bar.style.width;
    bar.setAttribute('data-width', target);
    bar.style.width = '0';
    setTimeout(() => progressObserver.observe(bar), 100);
  });

  /* ── COUNTER ANIMATION ───────────────────────── */
  function animateCounter(el, target, duration = 2000) {
    const start = 0;
    const startTime = performance.now();
    const suffix = el.textContent.replace(/[\d.,]/g, '').trim();
    const prefix = el.textContent.match(/^[^\d]*/)?.[0] || '';

    function update(currentTime) {
      const elapsed = currentTime - startTime;
      const progress = Math.min(elapsed / duration, 1);
      const eased = 1 - Math.pow(1 - progress, 3); // ease-out cubic
      const current = Math.floor(eased * target);
      el.textContent = current.toLocaleString('de-DE') + suffix;
      if (progress < 1) requestAnimationFrame(update);
    }
    requestAnimationFrame(update);
  }

  const counterObserver = new IntersectionObserver(
    (entries) => {
      entries.forEach(entry => {
        if (entry.isIntersecting) {
          const el = entry.target;
          const raw = el.textContent;
          const numMatch = raw.match(/([\d.]+)/);
          if (numMatch) {
            const num = parseFloat(numMatch[1].replace('.', ''));
            const suffix = raw.replace(numMatch[1], '').trim();
            const newEl = el;
            animateCounter(newEl, num);
          }
          counterObserver.unobserve(el);
        }
      });
    },
    { threshold: 0.6 }
  );

  document.querySelectorAll('.stat-number').forEach(el => {
    counterObserver.observe(el);
  });

  /* ── FORM HANDLING ───────────────────────────── */
  const contactForm = document.querySelector('.contact-form');
  if (contactForm) {
    contactForm.addEventListener('submit', (e) => {
      e.preventDefault();
      const btn = contactForm.querySelector('button[type="submit"]');
      const originalText = btn.textContent;
      btn.textContent = 'Wird gesendet …';
      btn.disabled = true;

      setTimeout(() => {
        btn.textContent = '✓ Erfolgreich gesendet';
        btn.style.background = 'var(--green-700)';

        setTimeout(() => {
          btn.textContent = originalText;
          btn.disabled = false;
          btn.style.background = '';
          contactForm.reset();
        }, 3000);
      }, 1200);
    });
  }

  /* ── SMOOTH HOVER PARALLAX on hero badge ────── */
  const heroBadges = document.querySelectorAll('.hero-img-badge');
  document.addEventListener('mousemove', (e) => {
    if (window.innerWidth < 960) return;
    const x = (e.clientX / window.innerWidth - 0.5) * 12;
    const y = (e.clientY / window.innerHeight - 0.5) * 8;
    heroBadges.forEach((badge, i) => {
      const factor = i === 0 ? 1 : -0.7;
      badge.style.transform = `translate(${x * factor}px, ${y * factor}px)`;
    });
  });

})();
