/* ==========================================================================
   Lucentra Studio Documentation — Vanilla ES Module Interactivity
   Zero external dependencies · Progressive enhancement
   ========================================================================== */

const STORAGE_THEME_KEY = 'lucentra-docs-theme';
const RELEASES_API = 'https://api.github.com/repos/kobenguyent/Lucentra/releases/latest';

// 1. Cursor-Tracking Specular Refraction on Interactive Glass Surfaces
function initSpecularRefraction() {
  if (window.matchMedia('(prefers-reduced-motion: reduce)').matches) return;

  document.querySelectorAll('.glass-interactive').forEach((card) => {
    card.addEventListener('pointermove', (event) => {
      const rect = card.getBoundingClientRect();
      card.style.setProperty('--mx', `${event.clientX - rect.left}px`);
      card.style.setProperty('--my', `${event.clientY - rect.top}px`);
    });
  });
}

// 2. Dark / Light Liquid Glass Theme Toggle (with localStorage + OS preference)
function initThemeToggle() {
  const htmlEl = document.documentElement;
  const toggleBtn = document.getElementById('themeToggle');
  const themeIcon = document.getElementById('themeIcon');

  const applyTheme = (theme) => {
    htmlEl.dataset.theme = theme;
    if (themeIcon) themeIcon.textContent = theme === 'dark' ? '☀️' : '🌙';
  };

  let initial = 'dark';
  try {
    const saved = localStorage.getItem(STORAGE_THEME_KEY);
    if (saved === 'light' || saved === 'dark') {
      initial = saved;
    } else if (window.matchMedia('(prefers-color-scheme: light)').matches) {
      initial = 'light';
    }
  } catch {
    // Storage unavailable in restricted contexts; keep dark default
  }
  applyTheme(initial);

  toggleBtn?.addEventListener('click', () => {
    const next = htmlEl.dataset.theme === 'dark' ? 'light' : 'dark';
    applyTheme(next);
    try {
      localStorage.setItem(STORAGE_THEME_KEY, next);
    } catch {
      // Ignore storage write failure
    }
  });
}

// 3. Visual Workflow Switcher & Gallery Card Jump
function selectWorkflow(id) {
  document.querySelectorAll('[data-wf]').forEach((btn) => {
    const active = btn.dataset.wf === id;
    btn.classList.toggle('is-active', active);
    btn.setAttribute('aria-selected', String(active));
  });
  document.querySelectorAll('.wf-panel').forEach((panel) => {
    panel.classList.toggle('hidden', panel.id !== `wf-${id}`);
  });
}

function initWorkflows() {
  document.querySelectorAll('[data-wf]').forEach((btn) => {
    btn.addEventListener('click', () => selectWorkflow(btn.dataset.wf));
  });

  document.querySelectorAll('[data-jump-wf]').forEach((card) => {
    card.addEventListener('click', () => {
      selectWorkflow(card.dataset.jumpWf);
      document.getElementById('workflows')?.scrollIntoView({ behavior: 'smooth' });
    });
  });
}

// 4. Quick Reference Segmented Tabs
function initReferenceTabs() {
  document.querySelectorAll('[data-ref]').forEach((btn) => {
    btn.addEventListener('click', () => {
      const target = btn.dataset.ref;
      document.querySelectorAll('[data-ref]').forEach((other) => {
        const active = other === btn;
        other.classList.toggle('is-active', active);
        other.setAttribute('aria-selected', String(active));
      });
      document.querySelectorAll('.ref-panel').forEach((panel) => {
        panel.classList.toggle('hidden', panel.id !== `ref-${target}`);
      });
    });
  });
}

// 5. Copy-to-Clipboard with Live Feedback
function initCopyButtons() {
  document.querySelectorAll('.copy-btn').forEach((btn) => {
    btn.addEventListener('click', async () => {
      const text = btn.dataset.copy || '';
      try {
        await navigator.clipboard.writeText(text);
        btn.textContent = 'Copied ✓';
      } catch {
        btn.textContent = 'Copy';
      }
      window.setTimeout(() => {
        btn.textContent = 'Copy';
      }, 1600);
    });
  });
}

// 6. Native <dialog> Cmd+K Quick Search
function initQuickSearch() {
  const dialog = document.getElementById('searchDialog');
  const input = document.getElementById('searchInput');
  const results = document.getElementById('searchResults');
  const openBtn = document.getElementById('openSearchBtn');
  if (!dialog || !input || !results) return;

  const index = [
    { title: 'Workflow: RAW Photo to Cinema Grade', href: '#workflows', wf: 'raw', tag: 'Workflow' },
    { title: 'Workflow: 3-Way Cinema Color Wheels & .cube LUTs', href: '#workflows', wf: 'color', tag: 'Workflow' },
    { title: 'Workflow: One-Click Apple Vision AI Portrait Bokeh', href: '#workflows', wf: 'bokeh', tag: 'Workflow' },
    { title: 'Workflow: Multi-Clip 4K Movie Cut & ProRes Export', href: '#workflows', wf: 'video', tag: 'Workflow' },
    { title: 'Download Universal .dmg or Build with make install', href: '#install', tag: 'Install' },
    { title: 'In-App CryptoKit SHA-256 Auto-Update', href: '#install', tag: 'Updates' },
    { title: 'Keyboard Shortcuts (⌘O, ⇧⌘E, J/K/L, ⌘B)', href: '#reference', ref: 'shortcuts', tag: 'Shortcuts' },
    { title: 'Supported Formats (RAW, ProRes 422 HQ, Display P3)', href: '#reference', ref: 'formats', tag: 'Formats' },
    { title: 'LucentraCore & SwiftUI Architecture', href: '#reference', ref: 'arch', tag: 'Architecture' },
  ];

  const renderHits = (query = '') => {
    const q = query.trim().toLowerCase();
    const hits = index.filter(
      (item) => !q || item.title.toLowerCase().includes(q) || item.tag.toLowerCase().includes(q)
    );

    if (!hits.length) {
      results.innerHTML = '<div class="search-empty">No matching topics found.</div>';
      return;
    }

    results.innerHTML = hits
      .map(
        (hit, i) => `
          <button type="button" class="search-hit" data-hit="${i}">
            <span>${hit.title}</span>
            <span class="search-tag font-mono">${hit.tag}</span>
          </button>`
      )
      .join('');

    results.querySelectorAll('[data-hit]').forEach((el) => {
      el.addEventListener('click', () => {
        const chosen = hits[Number(el.dataset.hit)];
        if (chosen.wf) selectWorkflow(chosen.wf);
        if (chosen.ref) {
          document.querySelector(`[data-ref="${chosen.ref}"]`)?.click();
        }
        dialog.close();
        document.querySelector(chosen.href)?.scrollIntoView({ behavior: 'smooth' });
      });
    });
  };

  const openSearch = () => {
    renderHits('');
    input.value = '';
    dialog.showModal();
    input.focus();
  };

  openBtn?.addEventListener('click', openSearch);
  input.addEventListener('input', (e) => renderHits(e.target.value));
  dialog.addEventListener('click', (e) => {
    if (e.target === dialog) dialog.close();
  });

  window.addEventListener('keydown', (e) => {
    if ((e.metaKey || e.ctrlKey) && e.key.toLowerCase() === 'k') {
      e.preventDefault();
      if (dialog.open) {
        dialog.close();
      } else {
        openSearch();
      }
    }
  });
}

// 7. Progressive Latest Release Tag (Graceful Offline Fallback)
async function enhanceReleaseBadge() {
  try {
    const response = await fetch(RELEASES_API, {
      headers: { Accept: 'application/vnd.github+json' },
    });
    if (!response.ok) return;
    const data = await response.json();
    if (typeof data?.tag_name === 'string' && data.tag_name.startsWith('v')) {
      document.querySelectorAll('[data-release-tag]').forEach((el) => {
        el.textContent = data.tag_name;
      });
    }
  } catch {
    // Keep static fallback badge when offline or rate-limited
  }
}

initSpecularRefraction();
initThemeToggle();
initWorkflows();
initReferenceTabs();
initCopyButtons();
initQuickSearch();
enhanceReleaseBadge();
