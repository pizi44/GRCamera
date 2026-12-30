/**
 * GR Film Cam — Main Interactive Camera & Photo Editor Controller
 */

(function () {
  const SLIDER_DEFS = [
    { key: 'ev', label: '曝光補償 EV', min: -2, max: 2, step: 0.05, fmt: (v) => (v > 0 ? `+${v.toFixed(2)}` : v.toFixed(2)) },
    { key: 'contrast', label: '對比度 Contrast', min: -1, max: 1, step: 0.01 },
    { key: 'highlights', label: '亮部 Highlights', min: -1, max: 1, step: 0.01 },
    { key: 'shadows', label: '暗部 Shadows', min: -1, max: 1, step: 0.01 },
    { key: 'clarity', label: '清晰度 Clarity', min: -1, max: 1, step: 0.01 },
    { key: 'saturation', label: '飽和度 Saturation', min: -1, max: 1, step: 0.01 },
    { key: 'vibrance', label: '鮮豔度 Vibrance', min: -1, max: 1, step: 0.01 },
    { key: 'temperature', label: '色溫 Temp', min: -1, max: 1, step: 0.01 },
    { key: 'tint', label: '色調 Tint', min: -1, max: 1, step: 0.01 },
    { key: 'fade', label: '褪色 Fade', min: 0, max: 1, step: 0.01 },
    { key: 'grain', label: '底片顆粒 Grain', min: 0, max: 1, step: 0.01 },
    { key: 'vignette', label: '鏡頭暗角 Vignette', min: 0, max: 1, step: 0.01 },
    { key: 'halation', label: '高光暈影 Halation', min: 0, max: 1, step: 0.01 },
    { key: 'hueShift', label: '色相微偏 Hue', min: -0.2, max: 0.2, step: 0.005, fmt: (v) => `${Math.round(v * 180)}°` }
  ];

  const state = {
    sourceMode: 'none', // 'none' | 'camera' | 'photo'
    facingMode: 'environment',
    stream: null,
    importedImg: null,

    activePresetId: 'pos',
    customRecipes: [],
    params: Object.assign({}, window.GR_DEFAULT_PARAMS),
    activeLUT: null,
    lutName: null,

    aspectIndex: 0,
    focalId: '1x',
    hardwareLenses: [],
    activeDeviceId: null,
    activeResLabel: '48MP',
    usingHardwareZoom: false,
    gridIndex: 0,
    showLevel: true,
    compareActive: false,
    compareX: 0.5,

    snapId: '2.5',
    shutter: '1/250',
    iso: '400',
    wbId: 'auto',
    soundOn: true,
    dateStamp: false,
    frameStyle: 'classic-white',
    modelTag: 'RICOH GR III',
    noteTag: '',

    deferredInstallPrompt: null,
    rafId: null,
    lastFrameTime: 0,
    gallery: [],
    audioCtx: null
  };

  // Elements
  const $ = (id) => document.getElementById(id);
  const canvas = $('gl-canvas');
  const video = $('camera-video');
  const vfFrame = $('viewfinder-frame');

  let engine;
  try {
    engine = new window.GRWebGLEngine(canvas);
  } catch (err) {
    showToast(err.message);
    return;
  }

  // Utilities
  function showToast(msg) {
    const t = $('toast');
    t.textContent = msg;
    t.classList.add('show');
    clearTimeout(showToast._timer);
    showToast._timer = setTimeout(() => t.classList.remove('show'), 2200);
  }

  function playShutterSound() {
    if (!state.soundOn) return;
    try {
      if (!state.audioCtx) state.audioCtx = new (window.AudioContext || window.webkitAudioContext)();
      const ctx = state.audioCtx;
      if (ctx.state === 'suspended') ctx.resume();
      const now = ctx.currentTime;
      // Crisp leaf-shutter mechanical double-click
      [0, 0.045].forEach((offset, idx) => {
        const bufferSize = ctx.sampleRate * 0.025;
        const buf = ctx.createBuffer(1, bufferSize, ctx.sampleRate);
        const data = buf.getChannelData(0);
        for (let i = 0; i < bufferSize; i++) {
          data[i] = (Math.random() * 2 - 1) * Math.exp(-i / (bufferSize * 0.22));
        }
        const src = ctx.createBufferSource();
        src.buffer = buf;
        const filter = ctx.createBiquadFilter();
        filter.type = 'bandpass';
        filter.frequency.value = idx === 0 ? 1900 : 1250;
        filter.Q.value = 1.6;
        const gain = ctx.createGain();
        gain.gain.setValueAtTime(idx === 0 ? 0.35 : 0.22, now + offset);
        gain.gain.exponentialRampToValueAtTime(0.001, now + offset + 0.028);
        src.connect(filter).connect(gain).connect(ctx.destination);
        src.start(now + offset);
      });
    } catch {}
  }

  function getAllPresets() {
    return [...window.GR_PRESETS, ...state.customRecipes];
  }

  function getActivePreset() {
    return getAllPresets().find((p) => p.id === state.activePresetId) || window.GR_PRESETS[0];
  }

  function getActiveAspect() {
    return window.GR_ASPECT_RATIOS[state.aspectIndex];
  }

  function getLensList() {
    return state.hardwareLenses.length > 0 ? state.hardwareLenses : window.GR_FOCAL_LENGTHS;
  }

  function getActiveFocal() {
    const list = getLensList();
    return list.find((f) => f.id === state.focalId) || list.find((f) => f.id === '1x') || list[0];
  }

  function applyPreset(presetId, toast = false) {
    const preset = getAllPresets().find((p) => p.id === presetId);
    if (!preset) return;
    state.activePresetId = preset.id;
    state.params = Object.assign({}, window.GR_DEFAULT_PARAMS, JSON.parse(JSON.stringify(preset.params || {})));
    // Keep WB offset if user chose non-auto
    const wb = window.GR_WB_PRESETS.find((w) => w.id === state.wbId);
    if (wb && wb.id !== 'auto') {
      state.params.temperature = Math.max(-1, Math.min(1, state.params.temperature + wb.temp));
      state.params.tint = Math.max(-1, Math.min(1, state.params.tint + wb.tint));
    }
    syncSlidersUI();
    renderPresetStripActive();
    updateHUD();
    renderFramePreviewIfOpen();
    if (toast) showToast(`已套用：${preset.nameZh}`);
    persistSettings();
  }

  function persistSettings() {
    window.GRStorage.saveSettings({
      activePresetId: state.activePresetId,
      aspectIndex: state.aspectIndex,
      focalId: state.focalId,
      snapId: state.snapId,
      shutter: state.shutter,
      iso: state.iso,
      soundOn: state.soundOn,
      dateStamp: state.dateStamp,
      frameStyle: state.frameStyle,
      modelTag: state.modelTag
    });
  }

  // Sizing & Rendering Loop — Always full-screen edge-to-edge canvas
  function updateAspectGuide() {
    const guide = $('aspect-guide');
    if (!guide) return;
    const aspect = getActiveAspect();
    if (!aspect.ratio) {
      guide.classList.add('hidden-guide');
      return;
    }
    const vw = window.innerWidth;
    const vh = window.innerHeight;
    const screenAspect = vw / Math.max(vh, 1);
    const effective = (vh > vw && aspect.ratio > 1.0) ? (1 / aspect.ratio) : aspect.ratio;
    if (Math.abs(effective - screenAspect) < 0.05) {
      guide.classList.add('hidden-guide');
      return;
    }
    guide.classList.remove('hidden-guide');
    if (screenAspect > effective) {
      guide.style.height = `${vh}px`;
      guide.style.width = `${Math.round(vh * effective)}px`;
    } else {
      guide.style.width = `${vw}px`;
      guide.style.height = `${Math.round(vw / effective)}px`;
    }
  }

  function syncCanvasSize() {
    const rect = vfFrame.getBoundingClientRect();
    const dpr = Math.min(window.devicePixelRatio || 1, 2);
    const w = Math.max(2, Math.round(rect.width * dpr));
    const h = Math.max(2, Math.round(rect.height * dpr));
    if (canvas.width !== w || canvas.height !== h) {
      canvas.width = w;
      canvas.height = h;
    }
    updateAspectGuide();
  }

  function getCurrentSource() {
    if (state.sourceMode === 'camera' && video.readyState >= 2 && video.videoWidth > 0) {
      return { el: video, w: video.videoWidth, h: video.videoHeight, mirror: state.facingMode === 'user' };
    }
    if (state.sourceMode === 'photo' && state.importedImg) {
      return { el: state.importedImg, w: state.importedImg.naturalWidth, h: state.importedImg.naturalHeight, mirror: false };
    }
    return null;
  }

  function renderOnce(timeSec = 1.0) {
    syncCanvasSize();
    const src = getCurrentSource();
    if (!src) return;
    const focal = getActiveFocal();
    // When live hardware optical zoom / lens switching is active, keep cropZoom = 1.0 (zero software crop)
    const effectiveZoom = (state.sourceMode === 'camera' && state.usingHardwareZoom) ? 1.0 : (focal.crop || 1.0);
    engine.render(src.el, src.w, src.h, state.params, {
      cropZoom: effectiveZoom,
      mirror: src.mirror,
      time: timeSec,
      compareX: state.compareActive ? state.compareX : -1.0
    });
  }

  function startLoop() {
    const tick = (now) => {
      if (state.sourceMode === 'camera') {
        renderOnce(now * 0.001);
      } else if (now - state.lastFrameTime > 120) {
        renderOnce(1.0);
        state.lastFrameTime = now;
      }
      state.rafId = requestAnimationFrame(tick);
    };
    state.rafId = requestAnimationFrame(tick);
  }

  // Native Hardware Lens Discovery & Max-Resolution Camera Control
  function buildFocalButtons() {
    const wrap = $('focal-switch');
    if (!wrap) return;
    wrap.innerHTML = '';
    const list = getLensList();
    list.forEach((lens) => {
      const b = document.createElement('button');
      const active = lens.id === state.focalId;
      b.className = 'focal-btn' + (active ? ' active' : '');
      b.dataset.focal = lens.id;
      b.textContent = active && lens.focalLabel ? `${lens.label} ${lens.focalLabel}` : lens.label;
      b.addEventListener('click', () => selectLens(lens));
      wrap.appendChild(b);
    });
  }

  async function discoverWebLenses(activeTrack) {
    try {
      const caps = activeTrack && activeTrack.getCapabilities ? activeTrack.getCapabilities() : {};
      const devices = navigator.mediaDevices.enumerateDevices
        ? (await navigator.mediaDevices.enumerateDevices()).filter((d) => d.kind === 'videoinput')
        : [];
      const rearDevices = devices.filter((d) => /back|rear|environment|ultra|wide|telephoto/i.test(d.label || ''));
      const discovered = [];

      // Case 1: browser exposes multiple physical rear cameras by label
      if (rearDevices.length >= 2) {
        for (const dev of rearDevices) {
          const lbl = dev.label || '';
          if (/ultra\s*wide|0\.5/i.test(lbl)) {
            discovered.push({ id: dev.deviceId, label: '0.5×', focalLabel: '13mm', deviceId: dev.deviceId, crop: 1.0, model: 'iPhone Ultra Wide', aperture: 'f/2.2', zoom: 1.0, isHardware: true });
          } else if (/telephoto|3x|5x/i.test(lbl)) {
            const is5x = /5x/i.test(lbl);
            discovered.push({ id: dev.deviceId, label: is5x ? '5×' : '3×', focalLabel: is5x ? '120mm' : '77mm', deviceId: dev.deviceId, crop: 1.0, model: 'iPhone Telephoto', aperture: 'f/2.8', zoom: 1.0, isHardware: true });
          } else if (/back\s*camera|dual|triple|wide/i.test(lbl) && !discovered.some((x) => x.label === '1×')) {
            discovered.push({ id: dev.deviceId, label: '1×', focalLabel: '24mm', deviceId: dev.deviceId, crop: 1.0, model: 'iPhone Pro Main', aperture: 'f/1.8', zoom: 1.0, isHardware: true });
          }
        }
      }

      // Case 2: browser exposes continuous optical hardware zoom capabilities on track
      if (discovered.length < 2 && caps.zoom && caps.zoom.max >= 2) {
        const zMin = caps.zoom.min || 1;
        const zMax = caps.zoom.max;
        if (zMin <= 0.6) discovered.push({ id: '0.5x', label: '0.5×', focalLabel: '13mm', crop: 1.0, model: 'Ultra Wide', aperture: 'f/2.2', zoom: zMin, isHardware: true });
        discovered.push({ id: '1x', label: '1×', focalLabel: '24mm', crop: 1.0, model: 'Main Wide', aperture: 'f/1.8', zoom: 1.0, isHardware: true });
        if (zMax >= 2) discovered.push({ id: '2x', label: '2×', focalLabel: '48mm', crop: 1.0, model: 'Main 2×', aperture: 'f/1.8', zoom: 2.0, isHardware: true });
        if (zMax >= 3) discovered.push({ id: '3x', label: '3×', focalLabel: '77mm', crop: 1.0, model: 'Telephoto', aperture: 'f/2.8', zoom: Math.min(3.0, zMax), isHardware: true });
        if (zMax >= 5) discovered.push({ id: '5x', label: '5×', focalLabel: '120mm', crop: 1.0, model: 'Telephoto 5×', aperture: 'f/2.8', zoom: Math.min(5.0, zMax), isHardware: true });
      }

      if (discovered.length >= 2) {
        discovered.sort((a, b) => (parseFloat(a.label) || 1) - (parseFloat(b.label) || 1));
        state.hardwareLenses = discovered;
        state.usingHardwareZoom = true;
        const def = discovered.find((x) => x.label === '1×') || discovered[0];
        state.focalId = def.id;
        buildFocalButtons();
      }
    } catch {}
  }

  async function selectLens(lens) {
    state.focalId = lens.id;
    state.modelTag = lens.model || 'iPhone Pro';
    $('input-model').value = state.modelTag;
    if (state.sourceMode === 'camera') {
      if (lens.deviceId && lens.deviceId !== state.activeDeviceId) {
        await startCamera(lens.deviceId);
        return;
      }
      const track = state.stream?.getVideoTracks()?.[0];
      if (track && lens.isHardware && typeof lens.zoom === 'number') {
        try {
          const caps = track.getCapabilities ? track.getCapabilities() : {};
          if (caps.zoom) {
            const z = Math.max(caps.zoom.min, Math.min(caps.zoom.max, lens.zoom));
            await track.applyConstraints({ advanced: [{ zoom: z }] });
            state.usingHardwareZoom = true;
          } else {
            state.usingHardwareZoom = false;
          }
        } catch {
          state.usingHardwareZoom = false;
        }
      }
    }
    buildFocalButtons();
    updateHUD();
    renderOnce(1.0);
    renderFramePreviewIfOpen();
    persistSettings();
  }

  function updateResolutionBadge() {
    if (state.sourceMode === 'camera' && video.videoWidth > 0) {
      const mp = ((video.videoWidth * video.videoHeight) / 1_000_000).toFixed(video.videoWidth >= 6000 ? 0 : 1);
      state.activeResLabel = `${mp}MP`;
    } else if (state.sourceMode === 'photo' && state.importedImg) {
      const mp = ((state.importedImg.naturalWidth * state.importedImg.naturalHeight) / 1_000_000).toFixed(1);
      state.activeResLabel = `${mp}MP`;
    } else {
      state.activeResLabel = '48MP';
    }
    const badge = $('hud-res-badge');
    if (badge) badge.textContent = state.activeResLabel;
  }

  function syncPermissionOverlay(title, desc) {
    const ov = $('camera-permission-overlay');
    if (!ov) return;
    const hasActiveSource = (state.sourceMode === 'camera' && state.stream) || (state.sourceMode === 'photo' && state.importedImg);
    ov.hidden = Boolean(hasActiveSource);
    if (title && $('cam-perm-title')) $('cam-perm-title').textContent = title;
    if (desc && $('cam-perm-desc')) $('cam-perm-desc').textContent = desc;
  }

  // Camera Control — request native max resolution (up to 48MP 8064×6048)
  async function startCamera(deviceIdOverride = null) {
    stopCamera();
    if (!navigator.mediaDevices || !navigator.mediaDevices.getUserMedia) {
      syncPermissionOverlay('無法直接存取相機', '請確認使用 HTTPS 安全連線（如 iPhone Safari）開啟，或先點「匯入相簿照片」。');
      showToast('此環境不支援即時相機');
      return;
    }
    syncPermissionOverlay('正在啟用原生相機…', '請允許瀏覽器存取相機權限，以開啟即時 48MP 原生鏡頭取景。');
    try {
      const videoConstraints = deviceIdOverride
        ? { deviceId: { exact: deviceIdOverride }, width: { ideal: 8064 }, height: { ideal: 6048 } }
        : { facingMode: { ideal: state.facingMode }, width: { ideal: 8064 }, height: { ideal: 6048 } };
      const stream = await navigator.mediaDevices.getUserMedia({ video: videoConstraints, audio: false });
      state.stream = stream;
      const track = stream.getVideoTracks()[0];
      state.activeDeviceId = track?.getSettings?.().deviceId || deviceIdOverride || null;
      video.srcObject = stream;
      await video.play();
      state.sourceMode = 'camera';
      $('btn-flip-cam').hidden = false;
      $('btn-live-cam').classList.add('active');
      if (!deviceIdOverride && state.facingMode === 'environment') {
        await discoverWebLenses(track);
      }
      updateResolutionBadge();
      buildFocalButtons();
      syncPermissionOverlay();
      updateHUD();
      const s = track?.getSettings?.();
      showToast(s?.width ? `已開啟原生相機（${s.width}×${s.height}）` : '已開啟即時取景相機');
      applyFocusDistanceHint();
    } catch (err) {
      console.warn(err);
      state.sourceMode = state.importedImg ? 'photo' : 'none';
      syncPermissionOverlay('需要相機權限', '請點擊下方「啟用相機權限」並在系統視窗允許，或前往「設定 → Safari → 相機」開啟。');
      updateHUD();
      showToast('尚未取得相機權限');
    }
  }

  function stopCamera() {
    if (state.stream) {
      state.stream.getTracks().forEach((t) => t.stop());
      state.stream = null;
    }
    state.activeDeviceId = null;
    video.srcObject = null;
    $('btn-flip-cam').hidden = true;
    $('btn-live-cam').classList.remove('active');
  }

  async function applyFocusDistanceHint() {
    if (!state.stream) return;
    const track = state.stream.getVideoTracks()[0];
    if (!track || !track.getCapabilities) return;
    try {
      const caps = track.getCapabilities();
      if (caps.focusMode && caps.focusDistance) {
        if (state.snapId === 'AF') {
          await track.applyConstraints({ advanced: [{ focusMode: 'continuous' }] });
        } else {
          const distMap = { '1.0': 1.0, '1.5': 1.5, '2.0': 2.0, '2.5': 2.5, '5.0': 5.0, INF: caps.focusDistance.max || 10 };
          const d = Math.max(caps.focusDistance.min || 0.1, Math.min(caps.focusDistance.max || 10, distMap[state.snapId] || 2.5));
          await track.applyConstraints({ advanced: [{ focusMode: 'manual', focusDistance: d }] });
        }
      }
    } catch {}
  }

  // UI Rendering
  function buildPresetStrip() {
    const strip = $('preset-strip');
    strip.innerHTML = '';
    const all = getAllPresets();
    for (const preset of all) {
      const btn = document.createElement('button');
      btn.className = 'preset-chip' + (preset.id === state.activePresetId ? ' active' : '');
      btn.dataset.id = preset.id;
      btn.setAttribute('role', 'option');
      btn.setAttribute('aria-selected', String(preset.id === state.activePresetId));
      const bg = preset.swatch || 'linear-gradient(135deg,#2c2e33,#8d6443)';
      btn.innerHTML = `
        <div class="preset-swatch" style="background:${bg};">
          <span class="code">${preset.code}</span>
        </div>
        <span class="preset-zh">${preset.nameZh || preset.name}</span>
      `;
      btn.addEventListener('click', () => applyPreset(preset.id, false));
      strip.appendChild(btn);
    }
  }

  function renderPresetStripActive() {
    document.querySelectorAll('.preset-chip').forEach((el) => {
      const active = el.dataset.id === state.activePresetId;
      el.classList.toggle('active', active);
      el.setAttribute('aria-selected', String(active));
    });
  }

  function buildSliders() {
    const grid = $('sliders-grid');
    grid.innerHTML = '';
    for (const s of SLIDER_DEFS) {
      const item = document.createElement('div');
      item.className = 'slider-item';
      const val = state.params[s.key] ?? 0;
      const fmtVal = s.fmt ? s.fmt(val) : (Math.round(val * 100));
      item.innerHTML = `
        <div class="slider-label-row">
          <label for="sl-${s.key}">${s.label}</label>
          <span id="val-${s.key}" class="mono">${fmtVal}</span>
        </div>
        <input id="sl-${s.key}" type="range" min="${s.min}" max="${s.max}" step="${s.step}" value="${val}" />
      `;
      const input = item.querySelector('input');
      input.addEventListener('input', () => {
        const v = parseFloat(input.value);
        state.params[s.key] = v;
        $(`val-${s.key}`).textContent = s.fmt ? s.fmt(v) : Math.round(v * 100);
        updateHUD();
        renderOnce(1.0);
        renderFramePreviewIfOpen();
      });
      grid.appendChild(item);
    }
  }

  function syncSlidersUI() {
    for (const s of SLIDER_DEFS) {
      const input = $(`sl-${s.key}`);
      const label = $(`val-${s.key}`);
      if (!input || !label) continue;
      const v = state.params[s.key] ?? 0;
      input.value = v;
      label.textContent = s.fmt ? s.fmt(v) : Math.round(v * 100);
    }
    const preset = getActivePreset();
    $('preset-description').textContent = preset.desc || '自訂理光 GR 色彩配方。';
  }

  function buildOptionPills() {
    // Snap focus
    const snapWrap = $('snap-pills');
    snapWrap.innerHTML = '';
    window.GR_SNAP_DISTANCES.forEach((opt) => {
      const b = document.createElement('button');
      b.className = 'opt-pill' + (opt.id === state.snapId ? ' active' : '');
      b.textContent = opt.label;
      b.addEventListener('click', () => {
        state.snapId = opt.id;
        $('snap-desc').textContent = opt.desc;
        snapWrap.querySelectorAll('.opt-pill').forEach((el) => el.classList.toggle('active', el === b));
        updateHUD();
        applyFocusDistanceHint();
        persistSettings();
      });
      snapWrap.appendChild(b);
    });

    // Shutter
    const shWrap = $('shutter-pills');
    shWrap.innerHTML = '';
    window.GR_SHUTTERS.forEach((val) => {
      const b = document.createElement('button');
      b.className = 'opt-pill' + (val === state.shutter ? ' active' : '');
      b.textContent = val;
      b.addEventListener('click', () => {
        state.shutter = val;
        shWrap.querySelectorAll('.opt-pill').forEach((el) => el.classList.toggle('active', el === b));
        updateHUD();
        renderFramePreviewIfOpen();
        persistSettings();
      });
      shWrap.appendChild(b);
    });

    // ISO
    const isoWrap = $('iso-pills');
    isoWrap.innerHTML = '';
    window.GR_ISOS.forEach((val) => {
      const b = document.createElement('button');
      b.className = 'opt-pill' + (val === state.iso ? ' active' : '');
      b.textContent = val;
      b.addEventListener('click', () => {
        state.iso = val;
        isoWrap.querySelectorAll('.opt-pill').forEach((el) => el.classList.toggle('active', el === b));
        updateHUD();
        renderFramePreviewIfOpen();
        persistSettings();
      });
      isoWrap.appendChild(b);
    });

    // WB
    const wbWrap = $('wb-pills');
    wbWrap.innerHTML = '';
    window.GR_WB_PRESETS.forEach((wb) => {
      const b = document.createElement('button');
      b.className = 'opt-pill' + (wb.id === state.wbId ? ' active' : '');
      b.textContent = `${wb.label} ${wb.kelvin}`;
      b.addEventListener('click', () => {
        state.wbId = wb.id;
        wbWrap.querySelectorAll('.opt-pill').forEach((el) => el.classList.toggle('active', el === b));
        applyPreset(state.activePresetId, false);
        showToast(`白平衡：${wb.label} (${wb.kelvin})`);
      });
      wbWrap.appendChild(b);
    });

    // Frames
    const fWrap = $('frame-pills');
    fWrap.innerHTML = '';
    window.GR_FRAMES.forEach((fr) => {
      const b = document.createElement('button');
      b.className = 'opt-pill' + (fr.id === state.frameStyle ? ' active' : '');
      b.textContent = fr.label;
      b.addEventListener('click', () => {
        state.frameStyle = fr.id;
        fWrap.querySelectorAll('.opt-pill').forEach((el) => el.classList.toggle('active', el === b));
        renderFramePreview();
        persistSettings();
      });
      fWrap.appendChild(b);
    });
  }

  function updateHUD() {
    const preset = getActivePreset();
    const aspect = getActiveAspect();
    const focal = getActiveFocal();
    $('btn-aspect').textContent = aspect.label;

    const pill = $('source-label');
    if (state.sourceMode === 'camera') {
      pill.textContent = 'LIVE';
      pill.classList.add('live');
    } else if (state.sourceMode === 'photo') {
      pill.textContent = 'EDIT';
      pill.classList.remove('live');
    } else {
      pill.textContent = 'CAM';
      pill.classList.remove('live');
    }

    $('hud-preset-name').textContent = `${preset.code} · ${(preset.name || '').toUpperCase()}`;
    $('hud-lut-badge').hidden = !state.activeLUT;
    if (state.activeLUT) $('hud-lut-badge').textContent = `LUT ${Math.round((state.params.lutStrength ?? 1) * 100)}%`;

    const evStr = state.params.ev >= 0 ? `+${state.params.ev.toFixed(1)}` : state.params.ev.toFixed(1);
    $('hud-exposure').textContent = `${focal.aperture}  ${state.shutter}  ISO ${state.iso}  EV ${evStr}`;
    const snapObj = window.GR_SNAP_DISTANCES.find((d) => d.id === state.snapId);
    $('hud-snap').textContent = state.snapId === 'AF' ? 'AF-S' : `SNAP ${snapObj ? snapObj.label : state.snapId}`;

    document.querySelectorAll('.focal-btn').forEach((b) => {
      b.classList.toggle('active', b.dataset.focal === state.focalId);
    });
  }

  // Capture & Frame Export
  function buildFramedExport(maxEdge = 8192) {
    const src = getCurrentSource();
    if (!src) return null;
    const aspect = getActiveAspect();
    const focal = getActiveFocal();
    const preset = getActivePreset();
    const effectiveZoom = (state.sourceMode === 'camera' && state.usingHardwareZoom) ? 1.0 : (focal.crop || 1.0);
    const effectiveAspect = aspect.ratio
      ? ((src.h > src.w && aspect.ratio > 1.0) ? (1 / aspect.ratio) : aspect.ratio)
      : (src.w / Math.max(src.h, 1));

    const filteredCanvas = window.GRWebGLEngine.captureToCanvas(src.el, src.w, src.h, state.params, {
      aspectRatio: effectiveAspect,
      cropZoom: effectiveZoom,
      mirror: src.mirror,
      lut: state.activeLUT,
      maxEdge,
      time: Math.random() * 100
    });

    return window.GRFrameRenderer.renderFrame(filteredCanvas, {
      frameStyle: state.frameStyle,
      model: state.modelTag || focal.model,
      focal: focal.focalLabel || focal.label,
      aperture: focal.aperture,
      shutter: `${state.shutter}s`,
      iso: state.iso === 'AUTO' ? '400' : state.iso,
      recipeName: state.lutName ? `${preset.name} + LUT` : preset.name,
      customNote: state.noteTag,
      showDate: state.dateStamp,
      date: new Date()
    });
  }

  function renderFramePreview() {
    const preview = $('frame-preview-canvas');
    const framed = buildFramedExport(760);
    if (!framed) return;
    preview.width = framed.width;
    preview.height = framed.height;
    preview.getContext('2d').drawImage(framed, 0, 0);
  }

  function renderFramePreviewIfOpen() {
    if ($('pro-drawer').classList.contains('open') && $('tab-frame').classList.contains('active')) {
      renderFramePreview();
    }
  }

  async function captureToGallery() {
    const src = getCurrentSource();
    if (!src) {
      showToast('目前沒有可拍攝的影像');
      return;
    }
    playShutterSound();
    const flash = $('shutter-flash');
    flash.classList.add('flash');
    setTimeout(() => flash.classList.remove('flash'), 90);

    const outCanvas = buildFramedExport(8192);
    if (!outCanvas) return;

    const thumbCanvas = document.createElement('canvas');
    const tW = 360;
    const tH = Math.round((outCanvas.height / outCanvas.width) * tW);
    thumbCanvas.width = tW;
    thumbCanvas.height = tH;
    thumbCanvas.getContext('2d').drawImage(outCanvas, 0, 0, tW, tH);

    const preset = getActivePreset();
    const focal = getActiveFocal();
    const entry = {
      id: `gr_${Date.now()}`,
      createdAt: Date.now(),
      dataUrl: outCanvas.toDataURL('image/jpeg', 0.95),
      thumbUrl: thumbCanvas.toDataURL('image/jpeg', 0.8),
      presetName: `${preset.code} ${preset.nameZh || preset.name}`,
      exif: `${focal.focalLabel || focal.label} · ${focal.aperture} · ${state.shutter} · ISO ${state.iso} · ${outCanvas.width}×${outCanvas.height}`
    };

    try {
      await window.GRStorage.savePhoto(entry);
      state.gallery.unshift(entry);
      updateGalleryBadge();
      showToast(`已儲存 ${outCanvas.width}×${outCanvas.height} 至相簿`);
    } catch (e) {
      console.warn(e);
      downloadDataUrl(entry.dataUrl, `${entry.id}.jpg`);
      showToast('已直接下載相片');
    }
  }

  function downloadDataUrl(url, filename) {
    const a = document.createElement('a');
    a.href = url;
    a.download = filename;
    document.body.appendChild(a);
    a.click();
    a.remove();
  }

  async function shareCanvas(outCanvas) {
    const blob = await new Promise((resolve) => outCanvas.toBlob(resolve, 'image/jpeg', 0.94));
    const file = new File([blob], `GR_${Date.now()}.jpg`, { type: 'image/jpeg' });
    if (navigator.canShare && navigator.canShare({ files: [file] })) {
      await navigator.share({ files: [file], title: 'GR Film Cam' });
    } else {
      downloadDataUrl(outCanvas.toDataURL('image/jpeg', 0.94), `GR_${Date.now()}.jpg`);
      showToast('已下載高畫質 JPEG');
    }
  }

  function updateGalleryBadge() {
    $('gallery-count').textContent = state.gallery.length;
    $('modal-gallery-count').textContent = state.gallery.length;
    const thumb = $('gallery-thumb');
    if (state.gallery.length > 0) {
      thumb.style.backgroundImage = `url(${state.gallery[0].thumbUrl})`;
      thumb.innerHTML = '';
    }
  }

  function renderGalleryModal() {
    const grid = $('gallery-grid');
    grid.innerHTML = '';
    if (state.gallery.length === 0) {
      grid.innerHTML = '<div class="gallery-empty">底片盒還是空的，按下快門拍下第一張 GR 作品吧！</div>';
      return;
    }
    state.gallery.forEach((item) => {
      const card = document.createElement('div');
      card.className = 'gallery-item';
      card.innerHTML = `
        <img src="${item.thumbUrl}" alt="${item.presetName}" loading="lazy" />
        <div class="gallery-item-meta">
          <span class="mono">${item.presetName}</span>
          <div class="gallery-item-actions">
            <button data-act="dl">存</button>
            <button data-act="del" class="del">刪</button>
          </div>
        </div>
      `;
      card.querySelector('[data-act="dl"]').addEventListener('click', () => {
        downloadDataUrl(item.dataUrl, `${item.id}.jpg`);
        showToast('已開始下載');
      });
      card.querySelector('[data-act="del"]').addEventListener('click', async () => {
        await window.GRStorage.deletePhoto(item.id);
        state.gallery = state.gallery.filter((x) => x.id !== item.id);
        updateGalleryBadge();
        renderGalleryModal();
        showToast('已刪除相片');
      });
      grid.appendChild(card);
    });
  }

  // LUT loading
  async function loadBuiltinLUT(url, name) {
    try {
      const lut = await window.GRCubeLUT.loadFromURL(url, name);
      state.activeLUT = lut;
      state.lutName = lut.title || name;
      engine.setLUT(lut);
      $('lut-active-name').textContent = `${state.lutName} (${lut.size}³)`;
      $('btn-clear-lut').hidden = false;
      updateHUD();
      renderOnce(1.0);
      renderFramePreviewIfOpen();
      showToast(`已載入 3D LUT：${state.lutName}`);
    } catch (e) {
      showToast(`LUT 載入失敗：${e.message}`);
    }
  }

  // Horizon Level (Real DeviceOrientation on iOS + safe fallback)
  function initHorizon() {
    const updateTilt = (deg) => {
      const clamped = Math.max(-25, Math.min(25, deg));
      $('horizon-bar').style.transform = `rotate(${-clamped}deg)`;
      $('horizon-deg').textContent = `${Math.abs(deg).toFixed(1)}°`;
      $('horizon-overlay').classList.toggle('level-locked', Math.abs(deg) < 1.2);
    };
    window.addEventListener('deviceorientation', (e) => {
      if (!state.showLevel) return;
      if (typeof e.gamma === 'number') updateTilt(e.gamma);
    });
  }

  // Bind Events
  function bindEvents() {
    window.addEventListener('resize', () => { syncCanvasSize(); renderOnce(1.0); });

    // Top bar
    $('btn-source-mode').addEventListener('click', () => {
      if (state.sourceMode === 'camera') {
        stopCamera();
        state.sourceMode = state.importedImg ? 'photo' : 'none';
        syncPermissionOverlay();
        updateHUD();
        renderOnce(1.0);
      } else {
        startCamera();
      }
    });

    $('btn-grant-camera')?.addEventListener('click', () => startCamera());
    $('btn-perm-import')?.addEventListener('click', () => $('file-photo-input').click());

    $('btn-aspect').addEventListener('click', () => {
      state.aspectIndex = (state.aspectIndex + 1) % window.GR_ASPECT_RATIOS.length;
      const asp = getActiveAspect();
      updateHUD();
      syncCanvasSize();
      renderOnce(1.0);
      renderFramePreviewIfOpen();
      persistSettings();
      showToast(`比例：${asp.label}（${asp.note}）`);
    });

    $('btn-grid').addEventListener('click', () => {
      state.gridIndex = (state.gridIndex + 1) % window.GR_GRIDS.length;
      const g = window.GR_GRIDS[state.gridIndex];
      $('grid-overlay').dataset.grid = g.id;
      $('btn-grid').classList.toggle('active', g.id !== 'off');
      showToast(`構圖格線：${g.label}`);
    });

    $('btn-level').addEventListener('click', async () => {
      state.showLevel = !state.showLevel;
      $('horizon-overlay').classList.toggle('hidden-level', !state.showLevel);
      $('btn-level').classList.toggle('active', state.showLevel);
      if (state.showLevel && typeof DeviceOrientationEvent !== 'undefined' && typeof DeviceOrientationEvent.requestPermission === 'function') {
        try { await DeviceOrientationEvent.requestPermission(); } catch {}
      }
    });

    $('btn-compare').addEventListener('click', () => {
      state.compareActive = !state.compareActive;
      $('btn-compare').classList.toggle('active', state.compareActive);
      $('compare-handle').hidden = !state.compareActive;
      renderOnce(1.0);
    });

    // Compare wipe drag
    const handle = $('compare-handle');
    let draggingCompare = false;
    const moveCompare = (clientX) => {
      const rect = vfFrame.getBoundingClientRect();
      state.compareX = Math.max(0.04, Math.min(0.96, (clientX - rect.left) / rect.width));
      handle.style.left = `${state.compareX * 100}%`;
      renderOnce(1.0);
    };
    handle.addEventListener('pointerdown', (e) => {
      draggingCompare = true;
      handle.setPointerCapture(e.pointerId);
      e.stopPropagation();
    });
    handle.addEventListener('pointermove', (e) => { if (draggingCompare) moveCompare(e.clientX); });
    handle.addEventListener('pointerup', () => { draggingCompare = false; });

    // Tap-to-focus reticle on viewfinder
    vfFrame.addEventListener('pointerdown', (e) => {
      if (e.target.closest('#compare-handle')) return;
      const rect = vfFrame.getBoundingClientRect();
      const x = e.clientX - rect.left;
      const y = e.clientY - rect.top;
      const ret = $('focus-reticle');
      ret.style.left = `${x}px`;
      ret.style.top = `${y}px`;
      ret.hidden = false;
      clearTimeout(ret._timer);
      ret._timer = setTimeout(() => { ret.hidden = true; }, 1100);
    });

    // Photo Import / Flip
    $('btn-live-cam').addEventListener('click', () => startCamera());
    $('btn-flip-cam').addEventListener('click', () => {
      state.facingMode = state.facingMode === 'environment' ? 'user' : 'environment';
      startCamera();
    });
    $('btn-import-photo').addEventListener('click', () => $('file-photo-input').click());
    $('file-photo-input').addEventListener('change', (e) => {
      const file = e.target.files?.[0];
      if (!file) return;
      const img = new Image();
      const url = URL.createObjectURL(file);
      img.onload = () => {
        stopCamera();
        state.importedImg = img;
        state.sourceMode = 'photo';
        syncPermissionOverlay();
        updateResolutionBadge();
        updateHUD();
        renderOnce(1.0);
        renderFramePreviewIfOpen();
        showToast(`已匯入相片（${img.naturalWidth}×${img.naturalHeight}）`);
      };
      img.src = url;
      e.target.value = '';
    });

    // Shutter
    $('btn-shutter').addEventListener('click', captureToGallery);

    // Drawer open / close / tabs
    const drawer = $('pro-drawer');
    $('btn-drawer-toggle').addEventListener('click', () => {
      const open = drawer.classList.toggle('open');
      drawer.setAttribute('aria-hidden', String(!open));
      if (open && $('tab-frame').classList.contains('active')) renderFramePreview();
    });
    $('btn-drawer-close').addEventListener('click', () => {
      drawer.classList.remove('open');
      drawer.setAttribute('aria-hidden', 'true');
    });
    document.querySelectorAll('.drawer-tab').forEach((tab) => {
      tab.addEventListener('click', () => {
        document.querySelectorAll('.drawer-tab').forEach((t) => t.classList.toggle('active', t === tab));
        document.querySelectorAll('.tab-panel').forEach((p) => p.classList.toggle('active', p.id === `tab-${tab.dataset.tab}`));
        if (tab.dataset.tab === 'frame') renderFramePreview();
      });
    });

    // Recipe actions
    $('btn-reset-params').addEventListener('click', () => {
      applyPreset(state.activePresetId, false);
      showToast('已重置配方數值');
    });
    $('btn-save-recipe').addEventListener('click', () => {
      $('recipe-modal').hidden = false;
      $('input-recipe-name').focus();
    });
    $('btn-recipe-close').addEventListener('click', () => { $('recipe-modal').hidden = true; });
    $('btn-confirm-save-recipe').addEventListener('click', () => {
      const name = $('input-recipe-name').value.trim() || '我的 GR 配方';
      const code = ($('input-recipe-code').value.trim() || 'CUS').toUpperCase().slice(0, 5);
      const custom = {
        id: `custom_${Date.now()}`,
        code,
        name,
        nameZh: name,
        desc: '使用者自訂儲存的理光 GR 調色配方。',
        swatch: 'linear-gradient(135deg, #2b2220 0%, #7d4332 52%, #e0a563 100%)',
        params: JSON.parse(JSON.stringify(state.params))
      };
      state.customRecipes.push(custom);
      window.GRStorage.saveCustomRecipes(state.customRecipes);
      state.activePresetId = custom.id;
      buildPresetStrip();
      syncSlidersUI();
      updateHUD();
      $('recipe-modal').hidden = true;
      $('input-recipe-name').value = '';
      $('input-recipe-code').value = '';
      showToast(`已儲存配方：${name}`);
    });

    $('btn-export-recipe').addEventListener('click', () => {
      const preset = getActivePreset();
      const payload = {
        schema: 'gr-camera-recipe-v1',
        name: preset.nameZh || preset.name,
        code: preset.code,
        params: state.params,
        exportedAt: new Date().toISOString()
      };
      const blob = new Blob([JSON.stringify(payload, null, 2)], { type: 'application/json' });
      downloadDataUrl(URL.createObjectURL(blob), `GR_Recipe_${preset.code}.json`);
      showToast('已匯出 JSON 配方檔');
    });

    $('btn-import-recipe').addEventListener('click', () => $('file-recipe-input').click());
    $('file-recipe-input').addEventListener('change', async (e) => {
      const file = e.target.files?.[0];
      if (!file) return;
      try {
        const data = JSON.parse(await file.text());
        if (!data.params) throw new Error('無效配方格式');
        const custom = {
          id: `imp_${Date.now()}`,
          code: (data.code || 'IMP').toUpperCase().slice(0, 5),
          name: data.name || '匯入配方',
          nameZh: data.name || '匯入配方',
          desc: '由 JSON 匯入的 GR 配方。',
          swatch: 'linear-gradient(135deg, #1b2833 0%, #5c6c70 50%, #d99b52 100%)',
          params: Object.assign({}, window.GR_DEFAULT_PARAMS, data.params)
        };
        state.customRecipes.push(custom);
        window.GRStorage.saveCustomRecipes(state.customRecipes);
        buildPresetStrip();
        applyPreset(custom.id, false);
        showToast(`已匯入配方：${custom.nameZh}`);
      } catch (err) {
        showToast(`匯入失敗：${err.message}`);
      }
      e.target.value = '';
    });

    // LUT Tab
    $('btn-upload-lut').addEventListener('click', () => $('file-lut-input').click());
    $('file-lut-input').addEventListener('change', async (e) => {
      const file = e.target.files?.[0];
      if (!file) return;
      try {
        const text = await file.text();
        const lut = window.GRCubeLUT.parse(text, file.name.replace(/\.cube$/i, ''));
        state.activeLUT = lut;
        state.lutName = lut.title;
        engine.setLUT(lut);
        $('lut-active-name').textContent = `${state.lutName} (${lut.size}³)`;
        $('btn-clear-lut').hidden = false;
        updateHUD();
        renderOnce(1.0);
        renderFramePreviewIfOpen();
        showToast(`已載入自訂 LUT：${state.lutName}`);
      } catch (err) {
        showToast(err.message);
      }
      e.target.value = '';
    });

    $('btn-clear-lut').addEventListener('click', () => {
      state.activeLUT = null;
      state.lutName = null;
      engine.setLUT(null);
      $('lut-active-name').textContent = '未載入 LUT';
      $('btn-clear-lut').hidden = true;
      updateHUD();
      renderOnce(1.0);
      renderFramePreviewIfOpen();
      showToast('已清除 3D LUT');
    });

    $('slider-lut-strength').addEventListener('input', (e) => {
      const v = parseFloat(e.target.value);
      state.params.lutStrength = v;
      $('val-lut-strength').textContent = `${Math.round(v * 100)}%`;
      updateHUD();
      renderOnce(1.0);
      renderFramePreviewIfOpen();
    });

    document.querySelectorAll('.lut-preset-btn').forEach((btn) => {
      btn.addEventListener('click', () => loadBuiltinLUT(btn.dataset.lutUrl, btn.dataset.lutName));
    });

    // Toggles
    $('toggle-sound').addEventListener('change', (e) => { state.soundOn = e.target.checked; persistSettings(); });
    $('toggle-date').addEventListener('change', (e) => {
      state.dateStamp = e.target.checked;
      renderFramePreviewIfOpen();
      persistSettings();
    });

    // Frame inputs & exports
    $('input-model').addEventListener('input', (e) => {
      state.modelTag = e.target.value;
      renderFramePreview();
      persistSettings();
    });
    $('input-note').addEventListener('input', (e) => {
      state.noteTag = e.target.value;
      renderFramePreview();
    });
    $('btn-export-save').addEventListener('click', () => {
      const out = buildFramedExport(8192);
      if (!out) return;
      downloadDataUrl(out.toDataURL('image/jpeg', 0.95), `GR_${state.activePresetId}_${Date.now()}.jpg`);
      showToast(`已匯出高畫質照片（${out.width}×${out.height}）`);
    });
    $('btn-export-share').addEventListener('click', async () => {
      const out = buildFramedExport(8192);
      if (!out) return;
      try { await shareCanvas(out); } catch {}
    });

    // Gallery Modal
    $('btn-gallery').addEventListener('click', () => {
      renderGalleryModal();
      $('gallery-modal').hidden = false;
    });
    $('btn-gallery-close').addEventListener('click', () => { $('gallery-modal').hidden = true; });
    $('gallery-modal').addEventListener('click', (e) => { if (e.target.id === 'gallery-modal') $('gallery-modal').hidden = true; });

    // Install Guide Modal
    $('btn-install').addEventListener('click', () => { $('install-modal').hidden = false; });
    $('btn-install-close').addEventListener('click', () => { $('install-modal').hidden = true; });
    $('install-modal').addEventListener('click', (e) => { if (e.target.id === 'install-modal') $('install-modal').hidden = true; });

    window.addEventListener('beforeinstallprompt', (e) => {
      e.preventDefault();
      state.deferredInstallPrompt = e;
      $('btn-pwa-install').hidden = false;
    });
    $('btn-pwa-install').addEventListener('click', async () => {
      if (!state.deferredInstallPrompt) return;
      state.deferredInstallPrompt.prompt();
      await state.deferredInstallPrompt.userChoice;
      state.deferredInstallPrompt = null;
      $('btn-pwa-install').hidden = true;
    });
  }

  // Bootstrap
  async function init() {
    state.customRecipes = window.GRStorage.loadCustomRecipes();
    const saved = window.GRStorage.loadSettings();
    if (saved) {
      state.activePresetId = saved.activePresetId || 'pos';
      state.aspectIndex = saved.aspectIndex ?? 0;
      state.focalId = saved.focalId || '1x';
      state.snapId = saved.snapId || '2.5';
      state.shutter = saved.shutter || '1/250';
      state.iso = saved.iso || '400';
      state.soundOn = saved.soundOn ?? true;
      state.dateStamp = saved.dateStamp ?? false;
      state.frameStyle = saved.frameStyle || 'classic-white';
      state.modelTag = saved.modelTag || 'iPhone Pro Main';
    }
    $('toggle-sound').checked = state.soundOn;
    $('toggle-date').checked = state.dateStamp;
    $('input-model').value = state.modelTag;

    buildPresetStrip();
    buildSliders();
    buildOptionPills();
    buildFocalButtons();
    updateResolutionBadge();
    applyPreset(state.activePresetId, false);
    bindEvents();
    initHorizon();

    // Load saved gallery
    try {
      state.gallery = await window.GRStorage.listPhotos();
      updateGalleryBadge();
    } catch {}

    // Register Service Worker for offline installable PWA
    if ('serviceWorker' in navigator) {
      navigator.serviceWorker.register('./sw.js').catch(() => {});
    }

    startLoop();

    // Immediately request native camera permission on launch (no sample photo)
    startCamera();
  }

  init();
})();
