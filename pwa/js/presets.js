/**
 * GR Camera — Ricoh GR III / IIIx Authentic Film Simulation Presets & Camera Specs
 * Shared parameter schema matching ios/GRCamera/Models/FilmPreset.swift
 */

window.GR_DEFAULT_PARAMS = {
  ev: 0.0,           // -2.0 .. +2.0 EV stops
  contrast: 0.0,     // -1.0 .. +1.0
  highlights: 0.0,   // -1.0 .. +1.0
  shadows: 0.0,      // -1.0 .. +1.0
  clarity: 0.0,      // -1.0 .. +1.0
  saturation: 0.0,   // -1.0 .. +1.0
  vibrance: 0.0,     // -1.0 .. +1.0
  temperature: 0.0,  // -1.0 (cool) .. +1.0 (warm)
  tint: 0.0,         // -1.0 (green) .. +1.0 (magenta)
  fade: 0.0,         //  0.0 .. +1.0
  grain: 0.0,        //  0.0 .. +1.0
  grainSize: 1.35,   //  0.8 .. 2.5
  vignette: 0.0,     //  0.0 .. +1.0
  halation: 0.0,     //  0.0 .. +1.0
  hueShift: 0.0,     // -0.2 .. +0.2
  mono: 0.0,         //  0.0 (color) .. 1.0 (monochrome)
  monoR: 0.30,
  monoG: 0.59,
  monoB: 0.11,
  shadowTint: [0.0, 0.0, 0.0],
  shadowTintAmt: 0.0,
  highlightTint: [0.0, 0.0, 0.0],
  highlightTintAmt: 0.0,
  // 3x3 dye crosstalk matrix (row-major)
  colorMatrix: [
    1, 0, 0,
    0, 1, 0,
    0, 0, 1
  ],
  lutStrength: 1.0
};

window.GR_PRESETS = [
  {
    id: 'pos',
    code: 'POS',
    name: 'Positive Film',
    nameZh: '正片',
    badge: 'GR Classic',
    desc: '深沉暗部、飽滿高對比、微微青冷暗部與醇厚琥珀高光，理光最具代表性的街拍靈魂。',
    swatch: 'linear-gradient(135deg, #1b2833 0%, #314b59 42%, #c96f32 100%)',
    params: {
      ev: -0.05,
      contrast: 0.34,
      highlights: -0.18,
      shadows: -0.22,
      clarity: 0.28,
      saturation: 0.22,
      vibrance: 0.14,
      temperature: 0.06,
      tint: -0.04,
      fade: 0.04,
      grain: 0.16,
      vignette: 0.26,
      halation: 0.14,
      shadowTint: [0.0, 0.32, 0.45],
      shadowTintAmt: 0.16,
      highlightTint: [1.0, 0.72, 0.38],
      highlightTintAmt: 0.10,
      colorMatrix: [
        1.06, -0.04, -0.02,
        -0.02, 1.02, 0.00,
        -0.03, 0.01, 1.04
      ]
    }
  },
  {
    id: 'neg',
    code: 'NEG',
    name: 'Negative Film',
    nameZh: '負片',
    badge: 'Soft Color',
    desc: '溫潤低反差、微提暗部階調與柔和褪色感，還原日本經典負片街景空氣感。',
    swatch: 'linear-gradient(135deg, #2d3e3f 0%, #6b8882 48%, #d8b58a 100%)',
    params: {
      ev: 0.12,
      contrast: -0.08,
      highlights: -0.32,
      shadows: 0.30,
      clarity: -0.08,
      saturation: -0.12,
      vibrance: 0.10,
      temperature: 0.10,
      tint: -0.08,
      fade: 0.18,
      grain: 0.24,
      vignette: 0.16,
      halation: 0.18,
      shadowTint: [0.08, 0.38, 0.36],
      shadowTintAmt: 0.15,
      highlightTint: [1.0, 0.85, 0.62],
      highlightTintAmt: 0.14,
      colorMatrix: [
        1.01, 0.03, -0.02,
        0.01, 1.00, 0.01,
        -0.04, 0.04, 0.96
      ]
    }
  },
  {
    id: 'hbw',
    code: 'Hi-BW',
    name: 'Hi-Contrast B&W',
    nameZh: '高對比黑白',
    badge: 'Moriyama',
    desc: '致敬森山大道「粗糙、搖晃、失焦」，極致黑白反差、濃郁顆粒與戲劇性暗角。',
    swatch: 'linear-gradient(135deg, #070707 0%, #3d3d3d 55%, #ececec 100%)',
    params: {
      ev: -0.08,
      contrast: 0.78,
      highlights: 0.28,
      shadows: -0.58,
      clarity: 0.65,
      saturation: 0.0,
      temperature: 0.0,
      fade: 0.06,
      grain: 0.52,
      grainSize: 1.65,
      vignette: 0.44,
      halation: 0.08,
      mono: 1.0,
      monoR: 0.48,
      monoG: 0.42,
      monoB: 0.10
    }
  },
  {
    id: 'blb',
    code: 'BLB',
    name: 'Bleach Bypass',
    nameZh: '漂白效果',
    badge: 'Cinema',
    desc: '保留銀鹽顆粒的電影沖印風格，低飽和、冷硬金屬質感與銳利光影結構。',
    swatch: 'linear-gradient(135deg, #1b2023 0%, #5c6669 52%, #b7bcc0 100%)',
    params: {
      ev: -0.05,
      contrast: 0.44,
      highlights: 0.16,
      shadows: -0.28,
      clarity: 0.42,
      saturation: -0.58,
      temperature: -0.10,
      tint: -0.04,
      fade: 0.08,
      grain: 0.30,
      vignette: 0.32,
      shadowTint: [0.18, 0.28, 0.34],
      shadowTintAmt: 0.16,
      highlightTint: [0.85, 0.88, 0.82],
      highlightTintAmt: 0.08
    }
  },
  {
    id: 'ret',
    code: 'RET',
    name: 'Retro',
    nameZh: '復古底片',
    badge: 'Warm',
    desc: '溫暖懷舊的黃褐色高光、柔和微褪黑階，彷彿八零年代老相機留下的午後記憶。',
    swatch: 'linear-gradient(135deg, #3c2b1f 0%, #8a6b48 50%, #dfbe8f 100%)',
    params: {
      ev: 0.08,
      contrast: 0.06,
      highlights: -0.26,
      shadows: 0.20,
      clarity: -0.10,
      saturation: -0.22,
      temperature: 0.36,
      tint: 0.06,
      fade: 0.24,
      grain: 0.34,
      vignette: 0.30,
      halation: 0.24,
      shadowTint: [0.35, 0.24, 0.12],
      shadowTintAmt: 0.18,
      highlightTint: [1.0, 0.84, 0.56],
      highlightTintAmt: 0.20
    }
  },
  {
    id: 'cny',
    code: 'CN-Y',
    name: 'Cinema Yellow',
    nameZh: '電影黃',
    badge: 'GR IV Tone',
    desc: '琥珀金黃高光搭配微青陰影，營造夜間霓虹與黃昏街角的戲劇電影氛圍。',
    swatch: 'linear-gradient(135deg, #1b2f35 0%, #58613f 48%, #e2b84b 100%)',
    params: {
      ev: -0.04,
      contrast: 0.24,
      highlights: -0.20,
      shadows: -0.10,
      clarity: 0.18,
      saturation: 0.08,
      temperature: 0.22,
      tint: -0.14,
      fade: 0.12,
      grain: 0.22,
      vignette: 0.28,
      halation: 0.32,
      shadowTint: [0.05, 0.30, 0.36],
      shadowTintAmt: 0.24,
      highlightTint: [1.0, 0.82, 0.28],
      highlightTintAmt: 0.24
    }
  },
  {
    id: 'cng',
    code: 'CN-G',
    name: 'Cinema Green',
    nameZh: '電影綠',
    badge: 'Wong Kar-wai',
    desc: '王家衛式雨夜港味翡翠色調，沉鬱暗部綠意與溫潤霓虹暈光交織。',
    swatch: 'linear-gradient(135deg, #0d211d 0%, #24594c 48%, #d2b67c 100%)',
    params: {
      ev: -0.06,
      contrast: 0.26,
      highlights: -0.22,
      shadows: -0.12,
      clarity: 0.14,
      saturation: -0.04,
      temperature: -0.06,
      tint: -0.26,
      fade: 0.14,
      grain: 0.28,
      vignette: 0.34,
      halation: 0.36,
      shadowTint: [0.04, 0.42, 0.32],
      shadowTintAmt: 0.28,
      highlightTint: [0.95, 0.86, 0.56],
      highlightTintAmt: 0.14
    }
  },
  {
    id: 'crp',
    code: 'CRP',
    name: 'Cross Process',
    nameZh: '負沖正片',
    badge: 'Experimental',
    desc: 'Lomo 實驗室交叉沖洗效果，偏移的青綠暗部與洋紅高光，個性鮮明。',
    swatch: 'linear-gradient(135deg, #0d3a42 0%, #4b7d65 45%, #d6658b 100%)',
    params: {
      ev: 0.04,
      contrast: 0.38,
      highlights: 0.08,
      shadows: -0.18,
      clarity: 0.20,
      saturation: 0.32,
      temperature: 0.04,
      tint: 0.14,
      fade: 0.10,
      grain: 0.28,
      vignette: 0.32,
      halation: 0.22,
      shadowTint: [0.0, 0.45, 0.46],
      shadowTintAmt: 0.26,
      highlightTint: [1.0, 0.58, 0.72],
      highlightTintAmt: 0.20,
      colorMatrix: [
        1.10, -0.06, 0.02,
        0.04, 0.96, 0.04,
        -0.06, 0.08, 1.06
      ]
    }
  },
  {
    id: 'hmn',
    code: 'HMN',
    name: 'Hard Monotone',
    nameZh: '硬調單色',
    badge: 'Silver',
    desc: '紮實銳利的傳統銀鹽黑白，保留豐富灰階過渡與俐落邊緣反差。',
    swatch: 'linear-gradient(135deg, #121212 0%, #585858 50%, #e0e0e0 100%)',
    params: {
      ev: 0.0,
      contrast: 0.46,
      highlights: 0.06,
      shadows: -0.26,
      clarity: 0.36,
      fade: 0.04,
      grain: 0.26,
      vignette: 0.22,
      mono: 1.0,
      monoR: 0.38,
      monoG: 0.48,
      monoB: 0.14
    }
  },
  {
    id: 'smn',
    code: 'SMN',
    name: 'Soft Monotone',
    nameZh: '柔調單色',
    badge: 'Delicate',
    desc: '細膩柔順的高階灰黑白影調，適合人像、陰天街道與靜謐建築光影。',
    swatch: 'linear-gradient(135deg, #2d2d2d 0%, #868686 52%, #e6e4e0 100%)',
    params: {
      ev: 0.12,
      contrast: -0.10,
      highlights: -0.22,
      shadows: 0.24,
      clarity: -0.12,
      fade: 0.16,
      grain: 0.18,
      vignette: 0.14,
      mono: 1.0,
      monoR: 0.26,
      monoG: 0.56,
      monoB: 0.18,
      highlightTint: [0.95, 0.92, 0.86],
      highlightTintAmt: 0.06
    }
  },
  {
    id: 'viv',
    code: 'VIV',
    name: 'Vivid',
    nameZh: '鮮豔',
    badge: 'Punchy',
    desc: '通透清脆的色彩飽滿度，特別強化雨夜燈火與晴朗藍天層次。',
    swatch: 'linear-gradient(135deg, #0d3a73 0%, #1d8a7e 48%, #e86c2f 100%)',
    params: {
      ev: 0.02,
      contrast: 0.22,
      highlights: -0.10,
      shadows: -0.06,
      clarity: 0.22,
      saturation: 0.42,
      vibrance: 0.26,
      temperature: 0.04,
      vignette: 0.14
    }
  },
  {
    id: 'std',
    code: 'STD',
    name: 'Standard',
    nameZh: '標準',
    badge: 'Original',
    desc: '忠實還原鏡頭光學層次與自然白平衡，適合作為自訂配方與 LUT 調色基礎。',
    swatch: 'linear-gradient(135deg, #23272c 0%, #636b73 50%, #c6ccd2 100%)',
    params: {}
  }
];

window.GR_ASPECT_RATIOS = [
  { id: '4:3', label: '4:3', ratio: 4 / 3, note: '原生感光元件滿畫素（最高 48MP）' },
  { id: 'full', label: 'FULL', ratio: null, note: '全螢幕滿版視窗' },
  { id: '3:2', label: '3:2', ratio: 3 / 2, note: 'GR 原生全片幅比例' },
  { id: '1:1', label: '1:1', ratio: 1, note: '方正街拍構圖' },
  { id: '16:9', label: '16:9', ratio: 16 / 9, note: '電影寬銀幕' },
  { id: '65:24', label: 'XPAN', ratio: 65 / 24, note: '寬景全景比例' }
];

window.GR_FOCAL_LENGTHS = [
  { id: '0.5x', label: '0.5×', focalLabel: '13mm', crop: 1.0, model: 'iPhone Ultra Wide', aperture: 'f/2.2', zoom: 0.5 },
  { id: '1x', label: '1×', focalLabel: '24mm', crop: 1.0, model: 'iPhone Pro Main', aperture: 'f/1.8', zoom: 1.0 },
  { id: '2x', label: '2×', focalLabel: '48mm', crop: 2.0, model: 'iPhone 48MP Crop', aperture: 'f/1.8', zoom: 2.0 },
  { id: '3x', label: '3×', focalLabel: '77mm', crop: 3.0, model: 'iPhone Telephoto', aperture: 'f/2.8', zoom: 3.0 }
];

window.GR_SNAP_DISTANCES = [
  { id: 'AF', label: 'AF', desc: '自動對焦' },
  { id: '1.0', label: '1m', desc: '近距離街拍' },
  { id: '1.5', label: '1.5m', desc: '半身人物' },
  { id: '2.0', label: '2m', desc: '經典盲拍' },
  { id: '2.5', label: '2.5m', desc: 'GR 招牌泛焦' },
  { id: '5.0', label: '5m', desc: '景觀建築' },
  { id: 'INF', label: '∞', desc: '無限遠' }
];

window.GR_WB_PRESETS = [
  { id: 'auto', label: 'AWB', temp: 0.0, tint: 0.0, kelvin: '5500K' },
  { id: 'day', label: '日光', temp: 0.05, tint: 0.0, kelvin: '5600K' },
  { id: 'shade', label: '陰影', temp: 0.24, tint: 0.02, kelvin: '7000K' },
  { id: 'cloud', label: '陰天', temp: 0.14, tint: 0.0, kelvin: '6200K' },
  { id: 'tungsten', label: '鎢絲燈', temp: -0.26, tint: -0.02, kelvin: '3200K' },
  { id: 'fluor', label: '日光燈', temp: -0.10, tint: 0.08, kelvin: '4200K' }
];

window.GR_SHUTTERS = ['1/4000', '1/2000', '1/1000', '1/500', '1/250', '1/125', '1/60', '1/30', '1/15', '1/8', '1/4'];
window.GR_ISOS = ['AUTO', '100', '200', '400', '800', '1600', '3200', '6400'];

window.GR_GRIDS = [
  { id: 'off', label: '關閉' },
  { id: 'thirds', label: '九宮格' },
  { id: 'golden', label: '黃金比例' },
  { id: 'cross', label: '十字準星' },
  { id: 'square', label: '方框參考' }
];

window.GR_FRAMES = [
  { id: 'none', label: '無邊框' },
  { id: 'classic-white', label: '經典白框' },
  { id: 'darkroom-black', label: '暗房黑框' },
  { id: 'gallery-bottom', label: '策展資訊欄' },
  { id: 'film-border', label: '底片日期框' }
];
