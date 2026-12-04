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

// ==========================================================================
// 8. Interactive Hero Playground: Live 16-bit Display P3 Darkroom
// ==========================================================================
function initDarkroomPlayground() {
  const viewport = document.getElementById('drViewport');
  const gradedImg = document.getElementById('drGradedImg');
  const divider = document.getElementById('drDivider');
  const leftBadge = document.getElementById('drLeftBadge');
  const rightBadge = document.getElementById('drRightBadge');
  const histogram = document.getElementById('drHistogram');
  const lookLabel = document.getElementById('drLookLabel');

  const expInput = document.getElementById('drExp');
  const conInput = document.getElementById('drCon');
  const warmInput = document.getElementById('drWarm');
  const satInput = document.getElementById('drSat');
  const expVal = document.getElementById('drExpVal');
  const conVal = document.getElementById('drConVal');
  const warmVal = document.getElementById('drWarmVal');
  const satVal = document.getElementById('drSatVal');

  const compareBtn = document.getElementById('drCompareBtn');
  const autoBtn = document.getElementById('drAutoBtn');
  const resetBtn = document.getElementById('drResetBtn');
  const presetBtns = document.querySelectorAll('[data-dr-preset]');

  if (!viewport || !gradedImg || !expInput) return;

  const PRESETS = {
    golden: { label: 'Golden P3', exp: 0.25, con: 22, warm: 18, sat: 24 },
    cinema: { label: 'Teal & Amber', exp: 0.10, con: 32, warm: -14, sat: 16 },
    film: { label: 'Analog Film', exp: 0.05, con: 12, warm: 26, sat: -18 },
    noir: { label: 'Noir B&W', exp: 0.15, con: 40, warm: 0, sat: -100 },
    reset: { label: 'Original RAW', exp: 0, con: 0, warm: 0, sat: 0 },
  };

  let splitPct = 50;
  let compareEnabled = true;

  // Build 28 reactive histogram bars
  const histBars = [];
  if (histogram) {
    for (let i = 0; i < 28; i += 1) {
      const bar = document.createElement('div');
      bar.className = 'hist-bar';
      histogram.appendChild(bar);
      histBars.push(bar);
    }
  }

  const formatSigned = (n, decimals = 0) => {
    const num = Number(n);
    const fixed = num.toFixed(decimals);
    return num > 0 ? `+${fixed}` : fixed;
  };

  const updateHistogram = (exp, con, sat) => {
    if (!histBars.length) return;
    const shift = exp * 6;
    const spread = 1 + con / 140;
    const boost = 1 + sat / 240;
    histBars.forEach((bar, idx) => {
      const center = 13.5 + shift;
      const dist = (idx - center) / (6.8 * spread);
      const bell = Math.exp(-0.5 * dist * dist);
      const ripple = 0.72 + 0.28 * Math.sin(idx * 0.9 + exp * 4);
      const h = Math.max(12, Math.min(100, Math.round(bell * ripple * boost * 96)));
      bar.style.height = `${h}%`;
    });
  };

  const renderGrade = () => {
    const exp = parseFloat(expInput.value);
    const con = parseFloat(conInput.value);
    const warm = parseFloat(warmInput.value);
    const sat = parseFloat(satInput.value);

    const brightness = (1 + exp * 0.48).toFixed(3);
    const contrast = (1 + con / 100).toFixed(3);
    const saturate = Math.max(0, 1 + sat / 100).toFixed(3);
    const sepia = warm > 0 ? (warm / 115).toFixed(3) : '0';
    const hueRotate = warm < 0 ? `${Math.round(warm * 0.55)}deg` : `${Math.round(-warm * 0.14)}deg`;

    gradedImg.style.filter = `brightness(${brightness}) contrast(${contrast}) saturate(${saturate}) sepia(${sepia}) hue-rotate(${hueRotate})`;

    expVal.textContent = `${formatSigned(exp, 2)} EV`;
    conVal.textContent = formatSigned(con);
    warmVal.textContent = formatSigned(warm);
    satVal.textContent = formatSigned(sat);

    updateHistogram(exp, con, sat);
  };

  const setSplit = (pct) => {
    splitPct = Math.max(5, Math.min(95, pct));
    const cssVal = compareEnabled ? `${splitPct.toFixed(1)}%` : '0%';
    viewport.style.setProperty('--split', cssVal);
    viewport.setAttribute('aria-valuenow', String(Math.round(splitPct)));
    divider?.classList.toggle('hidden', !compareEnabled);
    leftBadge?.classList.toggle('hidden', !compareEnabled);
    if (rightBadge) {
      rightBadge.textContent = compareEnabled ? 'Live Grade · P3' : 'Full Graded Preview';
    }
  };

  const applyPreset = (key) => {
    const p = PRESETS[key];
    if (!p) return;
    expInput.value = String(p.exp);
    conInput.value = String(p.con);
    warmInput.value = String(p.warm);
    satInput.value = String(p.sat);
    if (lookLabel) lookLabel.textContent = p.label;
    presetBtns.forEach((b) => b.classList.toggle('is-active', b.dataset.drPreset === key));
    renderGrade();
  };

  // Dragging split-wipe handle
  let dragging = false;
  const updateFromPointer = (clientX) => {
    if (!compareEnabled) return;
    const rect = viewport.getBoundingClientRect();
    const pct = ((clientX - rect.left) / rect.width) * 100;
    setSplit(pct);
  };

  viewport.addEventListener('pointerdown', (e) => {
    dragging = true;
    viewport.setPointerCapture(e.pointerId);
    updateFromPointer(e.clientX);
  });
  viewport.addEventListener('pointermove', (e) => {
    if (dragging) updateFromPointer(e.clientX);
  });
  viewport.addEventListener('pointerup', () => { dragging = false; });
  viewport.addEventListener('pointercancel', () => { dragging = false; });

  viewport.addEventListener('keydown', (e) => {
    if (!compareEnabled) return;
    if (e.key === 'ArrowLeft') { e.preventDefault(); setSplit(splitPct - 4); }
    if (e.key === 'ArrowRight') { e.preventDefault(); setSplit(splitPct + 4); }
  });

  [expInput, conInput, warmInput, satInput].forEach((input) => {
    input.addEventListener('input', () => {
      if (lookLabel) lookLabel.textContent = 'Custom Grade';
      presetBtns.forEach((b) => b.classList.remove('is-active'));
      renderGrade();
    });
  });

  presetBtns.forEach((btn) => {
    btn.addEventListener('click', () => applyPreset(btn.dataset.drPreset));
  });

  compareBtn?.addEventListener('click', () => {
    compareEnabled = !compareEnabled;
    compareBtn.classList.toggle('is-active', compareEnabled);
    compareBtn.setAttribute('aria-pressed', String(compareEnabled));
    setSplit(splitPct);
  });

  autoBtn?.addEventListener('click', () => applyPreset('golden'));
  resetBtn?.addEventListener('click', () => applyPreset('reset'));

  setSplit(50);
  applyPreset('golden');
}

// ==========================================================================
// 9. Interactive Movie Timeline & Export Studio Playground
// ==========================================================================
function initNlePlayground() {
  const studio = document.getElementById('nleStudio');
  if (!studio) return;

  const playBtn = document.getElementById('nlePlayBtn');
  const splitBtn = document.getElementById('nleSplitBtn');
  const dipBtn = document.getElementById('nleDipBtn');
  const speedBtns = document.querySelectorAll('[data-nle-speed]');
  const clipBtns = document.querySelectorAll('[data-nle-clip]');
  const track = document.getElementById('nleTrack');
  const playhead = document.getElementById('nlePlayhead');
  const timecode = document.getElementById('nleTimecode');
  const clipStatus = document.getElementById('nleClipStatus');
  const waveform = document.getElementById('nleWaveform');
  const dipOverlay = document.getElementById('nleDipOverlay');
  const skyTop = document.getElementById('skyTop');
  const skyBot = document.getElementById('skyBot');
  const sun = document.getElementById('nleSun');
  const mtnBack = document.getElementById('nleMountainBack');
  const mtnFront = document.getElementById('nleMountainFront');

  // Export Studio controls
  const fmtBtns = document.querySelectorAll('[data-exp-fmt]');
  const codecSelect = document.getElementById('expCodec');
  const resSelect = document.getElementById('expRes');
  const fpsSelect = document.getElementById('expFps');
  const qualInput = document.getElementById('expQual');
  const qualVal = document.getElementById('expQualVal');
  const expThumb = document.getElementById('expThumb');
  const expSummary = document.getElementById('expSummary');
  const codecBadge = document.getElementById('nleCodecBadge');
  const fpsReadout = document.getElementById('nleFpsReadout');
  const expRunBtn = document.getElementById('expRunBtn');
  const expProgressFill = document.getElementById('expProgressFill');
  const expStatus = document.getElementById('expStatus');

  const TOTAL_SECONDS = 24;
  const CLIPS = [
    { name: 'Intro Shot', start: 0, end: 8, speed: 1.0, skyTop: '#101d32', skyBot: '#293e5c', sun: '#fbbf24', sunX: 620, sunY: 120, back: '#182436', front: '#0c1320' },
    { name: 'Aerial Coast', start: 8, end: 17.2, speed: 2.0, skyTop: '#0d2538', skyBot: '#1d4e66', sun: '#38bdf8', sunX: 430, sunY: 96, back: '#133145', front: '#0a1c28' },
    { name: 'Golden Finale', start: 17.2, end: 24, speed: 0.5, skyTop: '#2a1829', skyBot: '#6b3626', sun: '#f59e0b', sunX: 250, sunY: 165, back: '#2b1b24', front: '#160e15' },
  ];

  let currentSec = 8.0;
  let activeClipIdx = 0;
  let playing = false;
  let dipEnabled = true;
  let splitCount = 3;
  let rafId = 0;
  let lastTs = 0;

  // Build 48 waveform bars
  const waveBars = [];
  if (waveform) {
    const pattern = [28, 52, 74, 44, 86, 62, 36, 90, 68, 48, 80, 56, 40, 72, 94, 58];
    for (let i = 0; i < 48; i += 1) {
      const bar = document.createElement('div');
      bar.className = 'wave-bar';
      bar.style.height = `${pattern[i % pattern.length]}%`;
      waveform.appendChild(bar);
      waveBars.push(bar);
    }
  }

  const formatTime = (sec) => {
    const clamped = Math.max(0, Math.min(TOTAL_SECONDS, sec));
    const whole = Math.floor(clamped);
    const frames = Math.floor((clamped - whole) * 24);
    return `00:${String(whole).padStart(2, '0')}.${String(frames).padStart(2, '0')}`;
  };

  const syncTimelineUI = () => {
    const pct = (currentSec / TOTAL_SECONDS) * 100;
    track?.style.setProperty('--playhead', `${pct.toFixed(2)}%`);
    if (timecode) timecode.textContent = `${formatTime(currentSec)} / 00:24.00`;

    const idx = CLIPS.findIndex((c) => currentSec >= c.start && currentSec < c.end);
    activeClipIdx = idx === -1 ? CLIPS.length - 1 : idx;
    const clip = CLIPS[activeClipIdx];

    clipBtns.forEach((btn) => {
      btn.classList.toggle('is-selected', Number(btn.dataset.nleClip) === activeClipIdx);
    });
    speedBtns.forEach((btn) => {
      btn.classList.toggle('is-active', Number(btn.dataset.nleSpeed) === clip.speed);
    });
    if (clipStatus) clipStatus.textContent = `${splitCount} Clips · ${clip.speed.toFixed(1)}×`;

    // Update live monitor scene colors & parallax sun position
    const localProgress = (currentSec - clip.start) / Math.max(0.1, clip.end - clip.start);
    if (skyTop) skyTop.setAttribute('stop-color', clip.skyTop);
    if (skyBot) skyBot.setAttribute('stop-color', clip.skyBot);
    if (mtnBack) mtnBack.setAttribute('fill', clip.back);
    if (mtnFront) mtnFront.setAttribute('fill', clip.front);
    if (sun) {
      sun.setAttribute('fill', clip.sun);
      sun.setAttribute('cx', String(Math.round(clip.sunX + (localProgress - 0.5) * 90)));
      sun.setAttribute('cy', String(Math.round(clip.sunY - Math.sin(localProgress * Math.PI) * 18)));
    }

    // Dip-to-Black near clip boundaries
    if (dipOverlay) {
      const distToCut = Math.min(Math.abs(currentSec - 8), Math.abs(currentSec - 17.2));
      dipOverlay.style.opacity = dipEnabled && distToCut < 0.45 ? String((1 - distToCut / 0.45) * 0.85) : '0';
    }

    // Waveform highlight
    const playedCount = Math.round((pct / 100) * waveBars.length);
    waveBars.forEach((bar, i) => bar.classList.toggle('is-played', i < playedCount));
  };

  const tick = (ts) => {
    if (!playing) return;
    if (!lastTs) lastTs = ts;
    const dt = (ts - lastTs) / 1000;
    lastTs = ts;
    const clip = CLIPS[activeClipIdx];
    currentSec += dt * clip.speed;
    if (currentSec >= TOTAL_SECONDS) currentSec = 0;
    syncTimelineUI();
    rafId = window.requestAnimationFrame(tick);
  };

  playBtn?.addEventListener('click', () => {
    playing = !playing;
    playBtn.textContent = playing ? '⏸ Pause' : '▶ Play';
    lastTs = 0;
    if (playing) {
      rafId = window.requestAnimationFrame(tick);
    } else {
      window.cancelAnimationFrame(rafId);
    }
  });

  splitBtn?.addEventListener('click', () => {
    splitCount = splitCount >= 6 ? 3 : splitCount + 1;
    splitBtn.textContent = `Split ⌘B (${splitCount})`;
    syncTimelineUI();
  });

  dipBtn?.addEventListener('click', () => {
    dipEnabled = !dipEnabled;
    dipBtn.classList.toggle('is-active', dipEnabled);
    dipBtn.setAttribute('aria-pressed', String(dipEnabled));
    syncTimelineUI();
  });

  speedBtns.forEach((btn) => {
    btn.addEventListener('click', () => {
      const spd = Number(btn.dataset.nleSpeed);
      CLIPS[activeClipIdx].speed = spd;
      const badge = document.querySelector(`[data-clip-speed-badge="${activeClipIdx}"]`);
      if (badge) badge.textContent = `${spd.toFixed(1)}×`;
      syncTimelineUI();
    });
  });

  clipBtns.forEach((btn) => {
    btn.addEventListener('click', (e) => {
      e.stopPropagation();
      const idx = Number(btn.dataset.nleClip);
      currentSec = CLIPS[idx].start + 0.5;
      syncTimelineUI();
    });
  });

  // Scrubbing anywhere on the timeline track
  let scrubbing = false;
  const scrubFromClientX = (clientX) => {
    if (!track) return;
    const rect = track.getBoundingClientRect();
    const ratio = Math.max(0, Math.min(1, (clientX - rect.left) / rect.width));
    currentSec = ratio * TOTAL_SECONDS;
    syncTimelineUI();
  };
  track?.addEventListener('pointerdown', (e) => {
    if (e.target.closest('.nle-clip')) return;
    scrubbing = true;
    track.setPointerCapture(e.pointerId);
    scrubFromClientX(e.clientX);
  });
  track?.addEventListener('pointermove', (e) => { if (scrubbing) scrubFromClientX(e.clientX); });
  track?.addEventListener('pointerup', () => { scrubbing = false; });

  // Export Studio live estimator & simulated Metal 3 export
  const FORMAT_MAP = {
    MOV: { codec: 'prores-hq', badge: 'ProRes 422 HQ', baseMB: 482, ext: 'mov' },
    MP4: { codec: 'h264', badge: 'H.264 High', baseMB: 74, ext: 'mp4' },
    HEVC: { codec: 'hevc', badge: 'H.265 10-bit', baseMB: 46, ext: 'mp4' },
    GIF: { codec: 'gif', badge: 'Animated GIF', baseMB: 18, ext: 'gif' },
    M4A: { codec: 'm4a', badge: 'AAC Audio', baseMB: 6.4, ext: 'm4a' },
  };
  let activeFmt = 'MOV';

  const updateExportEstimate = () => {
    const spec = FORMAT_MAP[activeFmt];
    const resMult = resSelect?.value === '4k' ? 1 : resSelect?.value === '1080p' ? 0.45 : 0.6;
    const fpsMult = fpsSelect?.value === '60' ? 1.25 : fpsSelect?.value === '30' ? 1.05 : 1;
    const qualMult = (Number(qualInput?.value || 95) / 95);
    const est = Math.max(1.2, spec.baseMB * resMult * fpsMult * qualMult);
    const formatted = est >= 20 ? `${Math.round(est)} MB` : `${est.toFixed(1)} MB`;

    if (qualVal) qualVal.textContent = `${qualInput?.value || 95}% · ~${formatted}`;
    if (expThumb) expThumb.textContent = activeFmt;
    if (codecBadge) codecBadge.textContent = spec.badge;
    if (fpsReadout && fpsSelect) fpsReadout.textContent = `${fpsSelect.value} fps`;
    if (expSummary && resSelect) {
      const dims = resSelect.value === '4k' ? '3840 × 2160' : resSelect.value === '1080p' ? '1920 × 1080' : '1080 × 1920';
      expSummary.textContent = activeFmt === 'M4A' ? '48 kHz Stereo · AAC' : `${dims} · Display P3`;
    }
    return { formatted, ext: spec.ext };
  };

  fmtBtns.forEach((btn) => {
    btn.addEventListener('click', () => {
      activeFmt = btn.dataset.expFmt;
      fmtBtns.forEach((b) => b.classList.toggle('is-active', b === btn));
      if (codecSelect) codecSelect.value = FORMAT_MAP[activeFmt].codec;
      updateExportEstimate();
    });
  });

  [codecSelect, resSelect, fpsSelect, qualInput].forEach((el) => {
    el?.addEventListener('change', updateExportEstimate);
    el?.addEventListener('input', updateExportEstimate);
  });

  let exporting = false;
  expRunBtn?.addEventListener('click', () => {
    if (exporting) return;
    exporting = true;
    const { formatted, ext } = updateExportEstimate();
    expRunBtn.disabled = true;
    expRunBtn.textContent = 'Rendering Metal 3…';
    if (expStatus) expStatus.textContent = 'Encoding frames on GPU…';
    let progress = 0;
    const timer = window.setInterval(() => {
      progress += 14;
      if (progress >= 100) {
        progress = 100;
        window.clearInterval(timer);
        if (expProgressFill) expProgressFill.style.width = '100%';
        if (expStatus) expStatus.textContent = `Exported Cinema_Reel_4K.${ext} (${formatted}) ✓`;
        expRunBtn.textContent = 'Export Master File…';
        expRunBtn.disabled = false;
        exporting = false;
      } else if (expProgressFill) {
        expProgressFill.style.width = `${progress}%`;
      }
    }, 90);
  });

  syncTimelineUI();
  updateExportEstimate();
}

initDarkroomPlayground();
initNlePlayground();
