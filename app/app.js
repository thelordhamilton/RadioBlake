(() => {
  'use strict';

  const api = window.radioBlake;
  const audio = document.getElementById('audio');
  const video = document.getElementById('video');
  audio.crossOrigin = 'anonymous';
  video.crossOrigin = 'anonymous';

  const els = {
    refractionMap: document.getElementById('refraction-map'),
    waveCanvas: document.getElementById('rb-wave-canvas'),
    domeAssembly: document.getElementById('dome-assembly'),
    discRotor: document.getElementById('disc-rotor'),
    albumArt: document.getElementById('album-art'),

    // Video
    cinemaFrame: document.getElementById('cinema-frame'),
    btnVideoSpeed: document.getElementById('btn-video-speed'),
    btnVideoMute: document.getElementById('btn-video-mute'),
    btnVideoFull: document.getElementById('btn-video-full'),
    btnSkipBack: document.getElementById('btn-skip-back'),
    btnSkipFwd: document.getElementById('btn-skip-fwd'),
    btnVideoPlay: document.getElementById('btn-video-play'),

    // Meta
    trackTitle: document.getElementById('track-title'),
    trackArtist: document.getElementById('track-artist'),
    emptyActions: document.getElementById('empty-actions'),
    btnEmptyOpen: document.getElementById('btn-empty-open'),

    // Scrubber & console
    seekTrack: document.getElementById('seek-track'),
    seekFill: document.getElementById('seek-fill'),
    seekThumb: document.getElementById('seek-thumb'),
    timeCurrent: document.getElementById('time-current'),
    timeTotal: document.getElementById('time-total'),
    btnPlay: document.getElementById('btn-play'),
    btnPrev: document.getElementById('btn-prev'),
    btnNext: document.getElementById('btn-next'),
    btnShuffle: document.getElementById('btn-shuffle'),
    btnRepeat: document.getElementById('btn-repeat'),
    volTrack: document.getElementById('vol-track'),
    volFill: document.getElementById('vol-fill'),
    volThumb: document.getElementById('vol-thumb'),
    btnFolderBrand: document.getElementById('btn-folder-brand'),

    // Library drawer
    btnDrawerOpen: document.getElementById('btn-drawer-open'),
    btnDrawerClose: document.getElementById('btn-drawer-close'),
    libraryDrawer: document.getElementById('library-drawer'),
    handleCount: document.getElementById('handle-count'),
    libraryCount: document.getElementById('library-count'),
    libraryList: document.getElementById('library-list'),
    btnOpenFolder: document.getElementById('btn-open-folder'),
    folderPathLabel: document.getElementById('folder-path-label'),
    filterButtons: [...document.querySelectorAll('.filter-pill')],
    sortSwitch: document.querySelector('.sort-switch'),
    sortButtons: [...document.querySelectorAll('.sort-btn')],
    searchInput: document.getElementById('search-input'),
    dropOverlay: document.getElementById('drop-overlay'),

    // Settings sheet
    btnSettingsOpen: document.getElementById('btn-settings-open'),
    btnSettingsClose: document.getElementById('btn-settings-close'),
    settingsSheet: document.getElementById('settings-sheet'),
    btnHapticToggle: document.getElementById('btn-haptic-toggle'),
    btnWidgetToggle: document.getElementById('btn-widget-toggle'),
    btnVizToggle: document.getElementById('btn-viz-toggle'),
    settingsFolderPath: document.getElementById('settings-folder-path'),
    btnSettingsOpenFolder: document.getElementById('btn-settings-open-folder'),
    btnSettingsChangeFolder: document.getElementById('btn-settings-change-folder'),
    btnSettingsRescan: document.getElementById('btn-settings-rescan')
  };

  const SPEEDS = [1, 1.25, 1.5, 2];
  const DEFAULT_ART = 'assets/rb-dark.jpg';
  const WORD_CHARS = [...'RADIO BLAKE'];

  const state = {
    folderPath: '',
    items: [],
    currentId: null,
    activeMedia: 'audio',
    filter: 'all',
    sortMode: 'title',
    query: '',
    isPlaying: false,
    shuffle: false,
    repeatMode: 'off',
    volume: 0.82,
    muted: false,
    speedIdx: 0,
    seeking: false,
    drawerOpen: false,
    settingsOpen: false,
    hapticsEnabled: localStorage.getItem('rb-haptics') !== '0',
    vizEnabled: localStorage.getItem('rb-viz') !== '0',
    widgetVisible: true,
    angle: 0,
    angularVelocity: 0,
    lastFrame: 0,
    hudTimer: null,
    lastWidgetSync: 0
  };

  const TARGET_SPIN_DEG_PER_SEC = 360 / 24;
  const videoThumbCache = new Map();
  const placeholderCache = new Map();

  function activeEl() {
    return state.activeMedia === 'video' ? video : audio;
  }

  function currentItem() {
    return state.items.find((t) => t.id === state.currentId) || null;
  }

  // ==================== NATURAL DEW-DROP CONVEX LENS ====================
  function generateDewDropMap(size = 256) {
    const c = document.createElement('canvas');
    c.width = size;
    c.height = size;
    const ctx = c.getContext('2d');
    const img = ctx.createImageData(size, size);
    const d = img.data;
    const half = size / 2;
    for (let y = 0; y < size; y++) {
      for (let x = 0; x < size; x++) {
        const nx = (x - half) / half;
        const ny = (y - half) / half;
        const r = Math.hypot(nx, ny);
        let dx = 0;
        let dy = 0;
        if (r > 0.0001) {
          const cr = Math.min(r, 1);
          const mag = -Math.sin(cr * Math.PI * 0.92) * cr * 0.56;
          const falloff = r <= 1 ? 1 : Math.max(0, 1 - (r - 1) * 6);
          dx = (nx / r) * mag * falloff;
          dy = (ny / r) * mag * falloff;
        }
        const i = (y * size + x) * 4;
        d[i] = Math.round(Math.max(0, Math.min(255, 128 + dx * 127)));
        d[i + 1] = Math.round(Math.max(0, Math.min(255, 128 + dy * 127)));
        d[i + 2] = 128;
        d[i + 3] = 255;
      }
    }
    ctx.putImageData(img, 0, 0);
    return c.toDataURL('image/png');
  }

  function installRefractionFilter() {
    const url = generateDewDropMap(256);
    if (els.refractionMap) {
      els.refractionMap.setAttribute('href', url);
      els.refractionMap.setAttributeNS('http://www.w3.org/1999/xlink', 'xlink:href', url);
    }
  }

  // ==================== REAL WEB AUDIO FFT LETTER VISUALIZER ====================
  let audioCtx = null;
  let analyser = null;
  let freqData = null;
  const connectedMedia = new WeakSet();

  function ensureAudioGraph(mediaEl) {
    try {
      const AC = window.AudioContext || window.webkitAudioContext;
      if (!AC) return;
      if (!audioCtx) {
        audioCtx = new AC();
        analyser = audioCtx.createAnalyser();
        analyser.fftSize = 256; // 128 crisp bins
        analyser.smoothingTimeConstant = 0.72;
        freqData = new Uint8Array(analyser.frequencyBinCount);
        analyser.connect(audioCtx.destination);
      }
      if (audioCtx.state === 'suspended') audioCtx.resume().catch(() => {});
      if (!connectedMedia.has(mediaEl)) {
        const src = audioCtx.createMediaElementSource(mediaEl);
        src.connect(analyser);
        connectedMedia.add(mediaEl);
      }
    } catch (err) {
      console.warn('Web Audio visualizer init:', err.message);
    }
  }

  let waveCtx = null;
  let cw = 0;
  let ch = 0;
  let dpr = 1;
  let charMetrics = [];
  let wordLeft = 0;
  let wordRight = 0;
  let smoothChars = new Float32Array(WORD_CHARS.length);
  let smoothSide = new Float32Array(18);

  function layoutWordmark() {
    const canvas = els.waveCanvas;
    if (!canvas) return;
    dpr = Math.min(2, window.devicePixelRatio || 1);
    const rect = canvas.getBoundingClientRect();
    cw = Math.max(300, Math.round(rect.width * dpr));
    ch = Math.max(58, Math.round(rect.height * dpr));
    canvas.width = cw;
    canvas.height = ch;
    waveCtx = canvas.getContext('2d');

    const fontSize = Math.round(Math.min(28 * dpr, cw * 0.068));
    const tracking = fontSize * 0.16;
    waveCtx.font = `700 ${fontSize}px -apple-system, BlinkMacSystemFont, "SF Pro Display", "Segoe UI", sans-serif`;

    // Measure every single character for exact centered placement
    const widths = WORD_CHARS.map((chItem) => (chItem === ' ' ? fontSize * 0.42 : waveCtx.measureText(chItem).width));
    const totalWidth = widths.reduce((sum, w) => sum + w, 0) + tracking * (WORD_CHARS.length - 1);
    let cursor = (cw - totalWidth) / 2;
    wordLeft = cursor;
    wordRight = cursor + totalWidth;

    charMetrics = WORD_CHARS.map((char, i) => {
      const w = widths[i];
      const cx = cursor + w / 2;
      cursor += w + tracking;
      return { char, cx, w, fontSize };
    });
  }

  function drawWaveWordmark() {
    if (!waveCtx || !cw || !charMetrics.length) return;
    const ctx = waveCtx;
    const midY = ch / 2;
    ctx.clearRect(0, 0, cw, ch);

    const active = state.isPlaying && state.vizEnabled && analyser && freqData;
    if (active) {
      analyser.getByteFrequencyData(freqData);
    }

    const fontSize = charMetrics[0].fontSize;
    ctx.font = `700 ${fontSize}px -apple-system, BlinkMacSystemFont, "SF Pro Display", "Segoe UI", sans-serif`;
    ctx.textAlign = 'center';
    ctx.textBaseline = 'middle';

    // Real FFT frequency band mapping for side acoustic bars (mirrored left & right)
    const sideCount = smoothSide.length;
    const pad = 12 * dpr;
    const leftAvail = Math.max(0, wordLeft - pad);
    const rightAvail = Math.max(0, cw - wordRight - pad);

    if (leftAvail > 18 * dpr && rightAvail > 18 * dpr) {
      const barW = Math.max(1.5 * dpr, 2 * dpr);
      const leftStep = leftAvail / sideCount;
      const rightStep = rightAvail / sideCount;

      for (let i = 0; i < sideCount; i++) {
        // Low-to-high FFT bins mirrored out from wordmark edges
        const bin = Math.min(72, Math.floor(Math.pow(i / sideCount, 1.15) * 60) + 1);
        const raw = active ? (freqData[bin] / 255) : 0;
        smoothSide[i] += (raw - smoothSide[i]) * (raw > smoothSide[i] ? 0.55 : 0.16);
        const v = smoothSide[i];

        const taper = Math.max(0.18, 1 - (i / sideCount) * 0.72);
        const halfH = Math.max(1.2 * dpr, v * (ch * 0.36) * taper + (active ? 1.5 * dpr : 1.0 * dpr));

        // Left side (inner edge = index 0 closest to R, outer edge fades out)
        const lx = wordLeft - pad * 0.65 - i * leftStep - barW / 2;
        const rx = wordRight + pad * 0.65 + i * rightStep - barW / 2;

        const alpha = active ? (0.28 + v * 0.72) * taper : 0.20 * taper;
        const barGrad = ctx.createLinearGradient(0, midY - halfH, 0, midY + halfH);
        barGrad.addColorStop(0, `rgba(96, 165, 250, ${alpha.toFixed(3)})`);
        barGrad.addColorStop(0.5, `rgba(240, 245, 255, ${Math.min(1, alpha + 0.12).toFixed(3)})`);
        barGrad.addColorStop(1, `rgba(167, 139, 250, ${alpha.toFixed(3)})`);
        ctx.fillStyle = barGrad;

        ctx.beginPath();
        ctx.roundRect(lx, midY - halfH, barW, halfH * 2, barW / 2);
        ctx.fill();

        ctx.beginPath();
        ctx.roundRect(rx, midY - halfH, barW, halfH * 2, barW / 2);
        ctx.fill();
      }
    }

    // Individual SOLID letters of "RADIO BLAKE" — completely solid when paused,
    // each letter physically reacting to its own real FFT frequency band when playing!
    const letterGrad = ctx.createLinearGradient(wordLeft, 0, wordRight, 0);
    letterGrad.addColorStop(0.0, '#93c5fd');
    letterGrad.addColorStop(0.45, '#f8fafc');
    letterGrad.addColorStop(1.0, '#c4b5fd');

    charMetrics.forEach((m, idx) => {
      if (m.char === ' ') return;

      // Map each letter across bass (left) -> mids (center) -> treble (right)
      const binStart = Math.floor((idx / WORD_CHARS.length) * 44) + 1;
      let raw = 0;
      if (active) {
        let sum = 0;
        for (let b = 0; b < 4; b++) sum += freqData[binStart + b] || 0;
        raw = (sum / (4 * 255));
      }
      smoothChars[idx] += (raw - smoothChars[idx]) * (raw > smoothChars[idx] ? 0.58 : 0.18);
      const energy = smoothChars[idx];

      // Subtle, premium audio-reactive vertical stretch + lift (never distorted or cheesy!)
      const scaleY = active ? 1 + energy * 0.42 : 1;
      const scaleX = active ? 1 + energy * 0.05 : 1;

      ctx.save();
      ctx.translate(m.cx, midY);
      ctx.scale(scaleX, scaleY);
      if (active && energy > 0.08) {
        ctx.shadowColor = idx < 5 ? 'rgba(96, 165, 250, 0.72)' : 'rgba(167, 139, 250, 0.72)';
        ctx.shadowBlur = energy * 14 * dpr;
      } else {
        ctx.shadowColor = 'transparent';
        ctx.shadowBlur = 0;
      }
      ctx.fillStyle = letterGrad;
      ctx.fillText(m.char, 0, 1);
      ctx.restore();
    });
  }

  // ==================== PALETTE & ARTWORK ====================
  function applyDefaultPalette() {
    const r = document.documentElement.style;
    r.setProperty('--a1-r', '72');
    r.setProperty('--a1-g', '148');
    r.setProperty('--a1-b', '245');
    r.setProperty('--a2-r', '139');
    r.setProperty('--a2-g', '92');
    r.setProperty('--a2-b', '246');
  }

  function extractPalette(src) {
    const img = new Image();
    img.crossOrigin = 'anonymous';
    img.onload = () => {
      try {
        const c = document.createElement('canvas');
        c.width = 20;
        c.height = 20;
        const ctx = c.getContext('2d');
        ctx.drawImage(img, 0, 0, 20, 20);
        const px = ctx.getImageData(0, 0, 20, 20).data;
        let r1 = 0, g1 = 0, b1 = 0, w1 = 0;
        let r2 = 0, g2 = 0, b2 = 0, w2 = 0;
        for (let i = 0; i < px.length; i += 4) {
          const r = px[i], g = px[i + 1], b = px[i + 2];
          const max = Math.max(r, g, b);
          const min = Math.min(r, g, b);
          const sat = max === 0 ? 0 : (max - min) / max;
          const wt = 0.18 + sat * 1.9;
          if (i < px.length / 2) { r1 += r * wt; g1 += g * wt; b1 += b * wt; w1 += wt; }
          else { r2 += r * wt; g2 += g * wt; b2 += b * wt; w2 += wt; }
        }
        if (w1 > 0 && w2 > 0) {
          const root = document.documentElement.style;
          root.setProperty('--a1-r', Math.round(r1 / w1));
          root.setProperty('--a1-g', Math.round(g1 / w1));
          root.setProperty('--a1-b', Math.round(b1 / w1));
          root.setProperty('--a2-r', Math.round(r2 / w2));
          root.setProperty('--a2-g', Math.round(g2 / w2));
          root.setProperty('--a2-b', Math.round(b2 / w2));
        }
      } catch { /* ignore */ }
    };
    img.src = src;
  }

  function makeVideoFallbackArt(seed) {
    if (placeholderCache.has(seed)) return placeholderCache.get(seed);
    let h = 2166136261;
    for (let i = 0; i < seed.length; i++) {
      h ^= seed.charCodeAt(i);
      h = Math.imul(h, 16777619);
    }
    const hue = Math.abs(h) % 360;
    const c = document.createElement('canvas');
    c.width = 240;
    c.height = 150;
    const ctx = c.getContext('2d');
    const g = ctx.createLinearGradient(0, 0, 240, 150);
    g.addColorStop(0, `hsl(${hue}, 38%, 18%)`);
    g.addColorStop(1, `hsl(${(hue + 52) % 360}, 44%, 28%)`);
    ctx.fillStyle = g;
    ctx.fillRect(0, 0, 240, 150);
    const url = c.toDataURL('image/jpeg', 0.85);
    placeholderCache.set(seed, url);
    return url;
  }

  function requestVideoThumb(item, imgEl) {
    if (videoThumbCache.has(item.id)) {
      imgEl.src = videoThumbCache.get(item.id);
      return;
    }
    const probe = document.createElement('video');
    probe.muted = true;
    probe.preload = 'metadata';
    probe.crossOrigin = 'anonymous';
    probe.src = item.mediaUrl;
    const done = () => { probe.removeAttribute('src'); probe.load(); };
    probe.addEventListener('loadeddata', () => {
      probe.currentTime = Math.min(2, Math.max(0.1, (probe.duration || 2) * 0.12));
    }, { once: true });
    probe.addEventListener('seeked', () => {
      try {
        const c = document.createElement('canvas');
        c.width = 160;
        c.height = 100;
        c.getContext('2d').drawImage(probe, 0, 0, 160, 100);
        const url = c.toDataURL('image/jpeg', 0.82);
        videoThumbCache.set(item.id, url);
        if (imgEl && imgEl.isConnected) imgEl.src = url;
      } catch { /* fallback stands */ }
      done();
    }, { once: true });
    probe.addEventListener('error', done, { once: true });
  }

  // ==================== MAIN 60FPS LOOP (SPIN + REAL FFT VISUALIZER) ====================
  function frameTick(now) {
    if (!state.lastFrame) state.lastFrame = now;
    const dt = Math.min(0.05, (now - state.lastFrame) / 1000);
    state.lastFrame = now;

    const shouldSpin = state.activeMedia === 'audio' && (state.isPlaying || state.items.length === 0);
    const targetVel = shouldSpin ? (state.isPlaying ? TARGET_SPIN_DEG_PER_SEC : TARGET_SPIN_DEG_PER_SEC * 0.34) : 0;
    state.angularVelocity += (targetVel - state.angularVelocity) * Math.min(1, dt * (state.isPlaying ? 3.0 : 2.0));
    if (Math.abs(state.angularVelocity) > 0.04) {
      state.angle = (state.angle + state.angularVelocity * dt) % 360;
      els.discRotor.style.transform = `rotate(${state.angle.toFixed(2)}deg)`;
    }

    drawWaveWordmark();
    requestAnimationFrame(frameTick);
  }

  function setupDomeParallax() {
    els.domeAssembly.addEventListener('pointermove', (e) => {
      const r = els.domeAssembly.getBoundingClientRect();
      const nx = ((e.clientX - r.left) / r.width - 0.5) * 2;
      const ny = ((e.clientY - r.top) / r.height - 0.5) * 2;
      els.domeAssembly.style.setProperty('--tilt-y', `${(nx * 5).toFixed(2)}deg`);
      els.domeAssembly.style.setProperty('--tilt-x', `${(-ny * 5).toFixed(2)}deg`);
      els.domeAssembly.style.setProperty('--spec-x', `${(-nx * 8).toFixed(2)}px`);
      els.domeAssembly.style.setProperty('--spec-y', `${(-ny * 6).toFixed(2)}px`);
    });
    els.domeAssembly.addEventListener('pointerleave', () => {
      els.domeAssembly.style.setProperty('--tilt-x', '0deg');
      els.domeAssembly.style.setProperty('--tilt-y', '0deg');
      els.domeAssembly.style.setProperty('--spec-x', '0px');
      els.domeAssembly.style.setProperty('--spec-y', '0px');
    });
  }

  // ==================== HELPERS & WIDGET SYNC ====================
  function formatTime(sec) {
    if (!Number.isFinite(sec) || sec <= 0) return '0:00';
    const total = Math.floor(sec);
    return `${Math.floor(total / 60)}:${String(total % 60).padStart(2, '0')}`;
  }

  function shortFolder(fullPath) {
    if (!fullPath) return 'Music\\Radio Blake';
    return fullPath.split(/[\\/]/).filter(Boolean).slice(-2).join('\\');
  }

  function pushWidgetState(force = false) {
    const now = performance.now();
    if (!force && now - state.lastWidgetSync < 180) return;
    state.lastWidgetSync = now;
    const item = currentItem();
    const el = activeEl();
    const dur = el.duration || item?.duration || 0;
    const prog = dur > 0 ? Math.min(1, Math.max(0, (el.currentTime || 0) / dur)) : 0;
    api.sendPlaybackState({
      title: item ? item.title : 'Radio Blake',
      artist: item ? item.artist : 'Ready',
      artwork: item ? (item.artwork || null) : null,
      isPlaying: state.isPlaying,
      progress: prog
    });
  }

  function getFilteredSortedItems() {
    const q = state.query.trim().toLowerCase();
    const list = state.items.filter((item) => {
      if (state.filter !== 'all' && item.mediaType !== state.filter) return false;
      if (!q) return true;
      return item.title.toLowerCase().includes(q)
        || item.artist.toLowerCase().includes(q)
        || item.album.toLowerCase().includes(q);
    });
    list.sort((a, b) => {
      if (state.sortMode === 'artist') {
        const c = a.artist.localeCompare(b.artist, undefined, { sensitivity: 'base', numeric: true });
        return c !== 0 ? c : a.title.localeCompare(b.title, undefined, { sensitivity: 'base', numeric: true });
      }
      const c = a.title.localeCompare(b.title, undefined, { sensitivity: 'base', numeric: true });
      return c !== 0 ? c : a.artist.localeCompare(b.artist, undefined, { sensitivity: 'base', numeric: true });
    });
    return list;
  }

  function sectionKey(item) {
    const chKey = (state.sortMode === 'artist' ? item.artist : item.title).trim().charAt(0).toUpperCase();
    return /[A-Z]/.test(chKey) ? chKey : '#';
  }

  function wakeVideoHud() {
    els.cinemaFrame.classList.remove('hud-hidden');
    if (state.hudTimer) clearTimeout(state.hudTimer);
    if (state.activeMedia === 'video' && state.isPlaying) {
      state.hudTimer = setTimeout(() => {
        if (state.isPlaying && state.activeMedia === 'video') els.cinemaFrame.classList.add('hud-hidden');
      }, 2400);
    }
  }

  // ==================== RENDERING ====================
  function syncProgressUI(cur, dur) {
    const pct = dur > 0 ? Math.min(100, Math.max(0, (cur / dur) * 100)) : 0;
    els.seekFill.style.width = `${pct}%`;
    els.seekThumb.style.left = `${pct}%`;
    els.seekTrack.setAttribute('aria-valuenow', String(Math.round(pct)));
    els.timeCurrent.textContent = formatTime(cur);
    els.timeTotal.textContent = formatTime(dur);
    pushWidgetState(false);
  }

  function renderCurrent() {
    const item = currentItem();
    const total = state.items.length;
    els.handleCount.textContent = `${total} ${total === 1 ? 'item' : 'items'}`;
    els.libraryCount.textContent = `${total} ${total === 1 ? 'item' : 'items'}`;
    const short = shortFolder(state.folderPath);
    els.folderPathLabel.textContent = short;
    els.folderPathLabel.title = state.folderPath || 'Music\\Radio Blake';
    if (els.settingsFolderPath) {
      els.settingsFolderPath.textContent = short;
      els.settingsFolderPath.title = state.folderPath || 'Music\\Radio Blake';
    }

    if (item) {
      state.activeMedia = item.mediaType;
      document.body.classList.toggle('mode-video', item.mediaType === 'video');
      els.emptyActions.classList.add('hidden');
      els.trackTitle.textContent = item.title;
      els.trackArtist.textContent = item.artist;

      if (item.mediaType === 'audio') {
        const isDefault = !item.artwork;
        const art = item.artwork || DEFAULT_ART;
        els.albumArt.dataset.fallbackUsed = '0';
        els.albumArt.classList.toggle('is-rb-default', isDefault);
        if (els.albumArt.getAttribute('src') !== art) els.albumArt.src = art;
        if (isDefault) applyDefaultPalette();
        else extractPalette(art);
      } else {
        els.albumArt.classList.remove('is-rb-default');
        extractPalette(videoThumbCache.get(item.id) || makeVideoFallbackArt(item.title));
      }

      const el = activeEl();
      syncProgressUI(el.currentTime || 0, el.duration || item.duration || 0);
    } else {
      state.activeMedia = 'audio';
      document.body.classList.remove('mode-video');
      els.emptyActions.classList.remove('hidden');
      els.trackTitle.textContent = 'Radio Blake';
      els.trackArtist.textContent = 'Place media in your Radio Blake folder';
      els.albumArt.classList.add('is-rb-default');
      els.albumArt.src = DEFAULT_ART;
      applyDefaultPalette();
      syncProgressUI(0, 0);
    }

    syncPlayingClass();
    pushWidgetState(true);
    renderLibrary();
  }

  function syncPlayingClass() {
    document.body.classList.toggle('is-playing', state.isPlaying);
    els.btnPlay.setAttribute('aria-label', state.isPlaying ? 'Pause' : 'Play');
    if (state.activeMedia === 'video') wakeVideoHud();
    pushWidgetState(true);
  }

  function renderLibrary() {
    const list = getFilteredSortedItems();
    els.libraryList.innerHTML = '';

    if (state.items.length === 0) {
      els.libraryList.innerHTML = `
        <div class="library-empty">
          <h3>Your Radio Blake folder is empty</h3>
          <p>Place audio or video files inside <strong>${shortFolder(state.folderPath)}</strong> (<strong>Files &rsaquo; Radio Blake</strong> on iPhone) and they appear automatically.</p>
          <button class="quiet-pill tint" id="empty-lib-open">Open Folder</button>
        </div>
      `;
      const btn = document.getElementById('empty-lib-open');
      if (btn) btn.addEventListener('click', () => api.openFolder());
      return;
    }

    if (list.length === 0) {
      els.libraryList.innerHTML = `<div class="library-empty"><h3>No matches</h3><p>Try a different filter or search phrase.</p></div>`;
      return;
    }

    let lastKey = '';
    const frag = document.createDocumentFragment();
    for (const item of list) {
      const key = sectionKey(item);
      if (key !== lastKey) {
        lastKey = key;
        const h = document.createElement('div');
        h.className = 'alpha-header';
        h.textContent = key;
        frag.appendChild(h);
      }

      const row = document.createElement('div');
      row.className = `media-row${item.id === state.currentId ? ' active' : ''}`;
      row.setAttribute('role', 'listitem');

      const thumb = document.createElement('div');
      thumb.className = `row-thumb${item.mediaType === 'video' ? ' is-video' : ''}`;
      const fb = item.mediaType === 'video' ? makeVideoFallbackArt(`${item.artist}:${item.title}`) : DEFAULT_ART;
      const img = document.createElement('img');
      img.alt = '';
      img.loading = 'lazy';
      img.onerror = () => { if (img.src !== fb) img.src = fb; };
      img.src = item.artwork || fb;
      thumb.appendChild(img);
      if (item.mediaType === 'video') requestVideoThumb(item, img);

      const info = document.createElement('div');
      info.className = 'row-info';
      const t = document.createElement('div');
      t.className = 'row-title';
      t.textContent = item.title;
      const s = document.createElement('div');
      s.className = 'row-sub';
      s.textContent = item.artist;
      info.append(t, s);

      const dur = document.createElement('div');
      dur.className = 'row-dur';
      dur.textContent = formatTime(item.duration);

      row.append(thumb, info, dur);
      row.addEventListener('click', () => {
        if (item.id === state.currentId) togglePlay();
        else loadItem(item.id, true);
        if (item.mediaType === 'video') setDrawer(false);
      });
      frag.appendChild(row);
    }
    els.libraryList.appendChild(frag);
  }

  // ==================== PLAYBACK ====================
  function pauseAll() {
    audio.pause();
    video.pause();
  }

  function loadItem(id, autoplay = false) {
    const item = state.items.find((x) => x.id === id);
    if (!item) return;
    pauseAll();
    state.currentId = item.id;
    state.activeMedia = item.mediaType;
    const target = activeEl();
    const other = item.mediaType === 'video' ? audio : video;
    other.removeAttribute('src');
    other.load();

    target.src = item.mediaUrl;
    target.volume = state.muted ? 0 : state.volume;
    target.playbackRate = item.mediaType === 'video' ? SPEEDS[state.speedIdx] : 1;
    target.load();
    renderCurrent();
    if (autoplay) {
      ensureAudioGraph(target);
      target.play().catch((err) => console.warn('Playback error:', err));
    }
  }

  function togglePlay() {
    if (!state.items.length) {
      api.openFolder();
      return;
    }
    if (!state.currentId) {
      const first = getFilteredSortedItems()[0] || state.items[0];
      if (first) loadItem(first.id, true);
      return;
    }
    const target = activeEl();
    if (target.paused) {
      ensureAudioGraph(target);
      target.play().catch((err) => console.warn('Play error:', err));
    } else {
      target.pause();
    }
  }

  function stepItem(dir) {
    const list = getFilteredSortedItems().length ? getFilteredSortedItems() : state.items;
    if (!list.length) return;
    const target = activeEl();
    if (dir < 0 && target.currentTime > 3.5) {
      target.currentTime = 0;
      return;
    }
    if (state.shuffle && list.length > 1) {
      let nextIdx = Math.floor(Math.random() * list.length);
      const curIdx = list.findIndex((x) => x.id === state.currentId);
      if (nextIdx === curIdx) nextIdx = (nextIdx + 1) % list.length;
      loadItem(list[nextIdx].id, true);
      return;
    }
    const idx = list.findIndex((x) => x.id === state.currentId);
    let nextIdx = idx === -1 ? 0 : idx + dir;
    if (nextIdx >= list.length) nextIdx = 0;
    if (nextIdx < 0) nextIdx = list.length - 1;
    loadItem(list[nextIdx].id, true);
  }

  function cycleRepeat() {
    const modes = ['off', 'all', 'one'];
    state.repeatMode = modes[(modes.indexOf(state.repeatMode) + 1) % modes.length];
    els.btnRepeat.classList.toggle('active', state.repeatMode !== 'off');
    els.btnRepeat.classList.toggle('mode-one', state.repeatMode === 'one');
    els.btnRepeat.setAttribute('aria-pressed', String(state.repeatMode !== 'off'));
  }

  function toggleShuffle() {
    state.shuffle = !state.shuffle;
    els.btnShuffle.classList.toggle('active', state.shuffle);
    els.btnShuffle.setAttribute('aria-pressed', String(state.shuffle));
  }

  function updateVolumeUI() {
    const pct = Math.round((state.muted ? 0 : state.volume) * 100);
    els.volFill.style.width = `${pct}%`;
    els.volThumb.style.left = `${pct}%`;
    els.volTrack.setAttribute('aria-valuenow', String(pct));
    audio.volume = state.muted ? 0 : state.volume;
    video.volume = state.muted ? 0 : state.volume;
    els.btnVideoMute.classList.toggle('muted', state.muted || state.volume === 0);
  }

  function setDrawer(open) {
    state.drawerOpen = open;
    document.body.classList.toggle('drawer-open', open);
    els.btnDrawerOpen.setAttribute('aria-expanded', String(open));
    els.libraryDrawer.setAttribute('aria-hidden', String(!open));
  }

  function setSettings(open) {
    state.settingsOpen = open;
    document.body.classList.toggle('settings-open', open);
    els.settingsSheet.setAttribute('aria-hidden', String(!open));
  }

  function syncSettingsToggles() {
    els.btnHapticToggle.classList.toggle('active', state.hapticsEnabled);
    els.btnHapticToggle.setAttribute('aria-checked', String(state.hapticsEnabled));
    els.btnVizToggle.classList.toggle('active', state.vizEnabled);
    els.btnVizToggle.setAttribute('aria-checked', String(state.vizEnabled));
    if (els.btnWidgetToggle) {
      els.btnWidgetToggle.classList.toggle('active', state.widgetVisible);
      els.btnWidgetToggle.setAttribute('aria-checked', String(state.widgetVisible));
    }
  }

  function toggleFullscreen() {
    if (state.activeMedia !== 'video') return;
    if (document.fullscreenElement) document.exitFullscreen().catch(() => {});
    else els.cinemaFrame.requestFullscreen().catch(() => {});
  }

  function bindSlider(el, onRatio) {
    let dragging = false;
    const calc = (x) => {
      const r = el.getBoundingClientRect();
      return Math.max(0, Math.min(1, (x - r.left) / r.width));
    };
    el.addEventListener('pointerdown', (e) => {
      dragging = true;
      el.setPointerCapture(e.pointerId);
      onRatio(calc(e.clientX), true);
    });
    el.addEventListener('pointermove', (e) => { if (dragging) onRatio(calc(e.clientX), true); });
    const end = (e) => {
      if (!dragging) return;
      dragging = false;
      onRatio(calc(e.clientX), false);
    };
    el.addEventListener('pointerup', end);
    el.addEventListener('pointercancel', end);
  }

  function applySnapshot(snapshot) {
    if (!snapshot) return;
    state.folderPath = snapshot.folderPath || state.folderPath;
    state.items = Array.isArray(snapshot.tracks) ? snapshot.tracks : [];
    const exists = state.items.some((x) => x.id === state.currentId);
    if (!exists) {
      if (state.items.length > 0) {
        const first = getFilteredSortedItems()[0] || state.items[0];
        loadItem(first.id, false);
        return;
      }
      state.currentId = null;
      pauseAll();
      audio.removeAttribute('src');
      video.removeAttribute('src');
      state.isPlaying = false;
    }
    renderCurrent();
  }

  // ==================== HAPTIC TOUCH ENGINE (NEVER BREAKS FIXED POSITIONING) ====================
  let hapticCtx = null;

  function playGlassTick(firm = false) {
    try {
      const AC = window.AudioContext || window.webkitAudioContext;
      if (!AC) return;
      if (!hapticCtx) hapticCtx = new AC();
      if (hapticCtx.state === 'suspended') hapticCtx.resume().catch(() => {});
      const now = hapticCtx.currentTime;
      const osc = hapticCtx.createOscillator();
      const gain = hapticCtx.createGain();
      const flt = hapticCtx.createBiquadFilter();
      flt.type = 'bandpass';
      flt.frequency.value = firm ? 2200 : 3200;
      flt.Q.value = 2.8;
      osc.type = 'triangle';
      osc.frequency.setValueAtTime(firm ? 480 : 820, now);
      osc.frequency.exponentialRampToValueAtTime(140, now + 0.016);
      gain.gain.setValueAtTime(0.0001, now);
      gain.gain.linearRampToValueAtTime(firm ? 0.04 : 0.022, now + 0.002);
      gain.gain.exponentialRampToValueAtTime(0.0001, now + 0.024);
      osc.connect(flt);
      flt.connect(gain);
      gain.connect(hapticCtx.destination);
      osc.start(now);
      osc.stop(now + 0.028);
    } catch { /* ignore */ }
  }

  function setupHapticTouch() {
    const sel = '.deck-play, .deck-key, .deck-micro, .icon-key, .quiet-pill, .filter-pill, .sort-btn, .glass-toggle, .library-handle, .cinema-play-orb, .cinema-skip-btn';
    document.addEventListener('pointerdown', (e) => {
      if (!state.hapticsEnabled) return;
      const target = e.target.closest(sel);
      if (!target) return;

      playGlassTick(target.matches('.deck-play, .cinema-play-orb, .library-handle'));
      target.classList.remove('haptic-pulse');
      void target.offsetWidth;
      target.classList.add('haptic-pulse');

      // NEVER apply position: relative (.haptic-target) to position: fixed/absolute controls!
      const pos = getComputedStyle(target).position;
      if (pos !== 'fixed' && pos !== 'absolute') {
        target.classList.add('haptic-target');
        const r = target.getBoundingClientRect();
        const rip = document.createElement('span');
        rip.className = 'haptic-ripple';
        const sz = Math.max(r.width, r.height);
        rip.style.width = `${sz}px`;
        rip.style.height = `${sz}px`;
        rip.style.left = `${e.clientX - r.left}px`;
        rip.style.top = `${e.clientY - r.top}px`;
        target.appendChild(rip);
        rip.addEventListener('animationend', () => rip.remove(), { once: true });
        setTimeout(() => rip.remove(), 550);
      }
    }, { passive: true });
  }

  // ==================== MEDIA EVENTS & BINDINGS ====================
  function attachMediaEvents(el, kind) {
    el.addEventListener('play', () => { if (state.activeMedia === kind) { state.isPlaying = true; syncPlayingClass(); } });
    el.addEventListener('pause', () => { if (state.activeMedia === kind) { state.isPlaying = false; syncPlayingClass(); } });
    el.addEventListener('loadedmetadata', () => { if (state.activeMedia === kind) syncProgressUI(el.currentTime, el.duration); });
    el.addEventListener('timeupdate', () => { if (state.activeMedia === kind && !state.seeking) syncProgressUI(el.currentTime, el.duration); });
    el.addEventListener('ended', () => {
      if (state.activeMedia !== kind) return;
      if (state.repeatMode === 'one') { el.currentTime = 0; el.play().catch(() => {}); }
      else stepItem(1);
    });
  }

  function setupDragDrop() {
    let depth = 0;
    window.addEventListener('dragenter', (e) => { if (e.dataTransfer?.types?.includes('Files')) { e.preventDefault(); depth++; els.dropOverlay.classList.add('visible'); } });
    window.addEventListener('dragover', (e) => { if (e.dataTransfer?.types?.includes('Files')) e.preventDefault(); });
    window.addEventListener('dragleave', () => { depth = Math.max(0, depth - 1); if (!depth) els.dropOverlay.classList.remove('visible'); });
    window.addEventListener('drop', async (e) => {
      e.preventDefault(); depth = 0; els.dropOverlay.classList.remove('visible');
      const paths = [...(e.dataTransfer?.files || [])].map((f) => api.getPathForFile(f)).filter(Boolean);
      if (paths.length) {
        const res = await api.importDropped(paths);
        if (res && res.tracks) applySnapshot(res);
      }
    });
  }

  function bindEvents() {
    attachMediaEvents(audio, 'audio');
    attachMediaEvents(video, 'video');

    els.btnPlay.addEventListener('click', togglePlay);
    els.btnPrev.addEventListener('click', () => stepItem(-1));
    els.btnNext.addEventListener('click', () => stepItem(1));
    els.btnShuffle.addEventListener('click', toggleShuffle);
    els.btnRepeat.addEventListener('click', cycleRepeat);

    els.cinemaFrame.addEventListener('pointermove', wakeVideoHud);
    els.cinemaFrame.addEventListener('dblclick', toggleFullscreen);
    els.btnVideoPlay.addEventListener('click', togglePlay);
    els.btnSkipBack.addEventListener('click', () => { video.currentTime = Math.max(0, video.currentTime - 10); wakeVideoHud(); });
    els.btnSkipFwd.addEventListener('click', () => { if (video.duration) video.currentTime = Math.min(video.duration, video.currentTime + 10); wakeVideoHud(); });
    els.btnVideoSpeed.addEventListener('click', () => {
      state.speedIdx = (state.speedIdx + 1) % SPEEDS.length;
      video.playbackRate = SPEEDS[state.speedIdx];
      els.btnVideoSpeed.textContent = `${SPEEDS[state.speedIdx]}\u00d7`;
      wakeVideoHud();
    });
    els.btnVideoMute.addEventListener('click', () => { state.muted = !state.muted; updateVolumeUI(); wakeVideoHud(); });
    els.btnVideoFull.addEventListener('click', toggleFullscreen);

    bindSlider(els.seekTrack, (ratio, drag) => {
      const t = activeEl();
      if (!t.duration) return;
      state.seeking = drag;
      syncProgressUI(ratio * t.duration, t.duration);
      if (!drag) t.currentTime = ratio * t.duration;
    });

    bindSlider(els.volTrack, (ratio) => { state.muted = false; state.volume = ratio; updateVolumeUI(); });

    const openFolder = () => api.openFolder();
    els.btnFolderBrand.addEventListener('click', openFolder);
    els.btnOpenFolder.addEventListener('click', openFolder);
    els.btnEmptyOpen.addEventListener('click', openFolder);
    els.btnSettingsOpenFolder.addEventListener('click', openFolder);
    els.btnSettingsChangeFolder.addEventListener('click', async () => { const s = await api.chooseFolder(); if (s) applySnapshot(s); });
    els.btnSettingsRescan.addEventListener('click', async () => { const s = await api.rescanLibrary(); if (s) applySnapshot(s); });

    els.btnDrawerOpen.addEventListener('click', () => setDrawer(true));
    els.btnDrawerClose.addEventListener('click', () => setDrawer(false));
    els.btnSettingsOpen.addEventListener('click', () => setSettings(true));
    els.btnSettingsClose.addEventListener('click', () => setSettings(false));

    els.btnHapticToggle.addEventListener('click', () => {
      state.hapticsEnabled = !state.hapticsEnabled;
      localStorage.setItem('rb-haptics', state.hapticsEnabled ? '1' : '0');
      syncSettingsToggles();
    });
    els.btnVizToggle.addEventListener('click', () => {
      state.vizEnabled = !state.vizEnabled;
      localStorage.setItem('rb-viz', state.vizEnabled ? '1' : '0');
      syncSettingsToggles();
    });
    if (els.btnWidgetToggle) {
      els.btnWidgetToggle.addEventListener('click', async () => {
        state.widgetVisible = await api.setWidgetVisible(!state.widgetVisible);
        syncSettingsToggles();
      });
    }

    els.filterButtons.forEach((btn) => {
      btn.addEventListener('click', () => {
        state.filter = btn.dataset.filter;
        els.filterButtons.forEach((b) => {
          const active = b.dataset.filter === state.filter;
          b.classList.toggle('active', active);
          b.setAttribute('aria-selected', String(active));
        });
        renderLibrary();
      });
    });

    els.sortButtons.forEach((btn) => {
      btn.addEventListener('click', () => {
        state.sortMode = btn.dataset.sort;
        els.sortSwitch.setAttribute('data-mode', state.sortMode);
        els.sortButtons.forEach((b) => {
          const active = b.dataset.sort === state.sortMode;
          b.classList.toggle('active', active);
          b.setAttribute('aria-selected', String(active));
        });
        renderLibrary();
      });
    });

    els.searchInput.addEventListener('input', (e) => { state.query = e.target.value; renderLibrary(); });

    window.addEventListener('keydown', (e) => {
      if (document.activeElement === els.searchInput) {
        if (e.code === 'Escape') { els.searchInput.blur(); setDrawer(false); }
        return;
      }
      if ((e.metaKey || e.ctrlKey) && e.key === ',') { e.preventDefault(); setSettings(!state.settingsOpen); }
      else if (e.code === 'Space') { e.preventDefault(); togglePlay(); }
      else if (e.code === 'KeyL') { if (state.settingsOpen) setSettings(false); setDrawer(!state.drawerOpen); }
      else if (e.code === 'KeyF') toggleFullscreen();
      else if (e.code === 'Escape') {
        if (state.settingsOpen) setSettings(false);
        else if (state.drawerOpen) setDrawer(false);
      } else if (e.code === 'ArrowRight') {
        if (e.ctrlKey) stepItem(1);
        else { const t = activeEl(); if (t.duration) t.currentTime = Math.min(t.duration, t.currentTime + 5); }
      } else if (e.code === 'ArrowLeft') {
        if (e.ctrlKey) stepItem(-1);
        else { const t = activeEl(); if (t.duration) t.currentTime = Math.max(0, t.currentTime - 5); }
      }
    });

    // Commands coming from the persistent floating Windows widget pill
    api.onWidgetCommand((cmd) => {
      if (cmd === 'toggle') togglePlay();
      else if (cmd === 'prev') stepItem(-1);
      else if (cmd === 'next') stepItem(1);
    });

    api.onLibraryUpdated((snapshot) => applySnapshot(snapshot));
  }

  // ==================== BOOT ====================
  async function init() {
    installRefractionFilter();
    layoutWordmark();
    window.addEventListener('resize', layoutWordmark);
    setupDomeParallax();
    setupDragDrop();
    bindEvents();
    setupHapticTouch();
    updateVolumeUI();

    try {
      state.widgetVisible = await api.getWidgetVisible();
    } catch { /* default true */ }
    syncSettingsToggles();

    els.albumArt.addEventListener('error', () => {
      if (els.albumArt.dataset.fallbackUsed !== '1') {
        els.albumArt.dataset.fallbackUsed = '1';
        els.albumArt.classList.add('is-rb-default');
        els.albumArt.src = DEFAULT_ART;
        applyDefaultPalette();
      }
    });
    els.albumArt.classList.add('is-rb-default');
    els.albumArt.src = DEFAULT_ART;
    applyDefaultPalette();
    requestAnimationFrame(frameTick);

    try {
      const snapshot = await api.getLibrary();
      applySnapshot(snapshot);
    } catch (err) {
      console.error('Initial library load failed:', err);
    }
  }

  init();
})();
