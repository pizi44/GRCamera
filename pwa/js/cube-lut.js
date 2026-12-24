/**
 * GR Camera — .cube 3D LUT Parser & WebGL 2D Atlas Texture Builder
 * Uses a universal RGBA 2D texture atlas (width = size*size, height = size)
 * for 100% WebGL1 & WebGL2 compatibility across iOS Safari & desktop GPUs.
 */

(function () {
  function parseCubeLUT(text, fallbackName = 'Custom LUT') {
    const lines = text.split(/\r?\n/);
    let title = fallbackName;
    let size = 0;
    let domainMin = [0, 0, 0];
    let domainMax = [1, 1, 1];
    const values = [];

    for (let i = 0; i < lines.length; i++) {
      const line = lines[i].trim();
      if (!line || line.startsWith('#')) continue;

      const upper = line.toUpperCase();
      if (upper.startsWith('TITLE')) {
        const match = line.match(/TITLE\s+"?([^"]*)"?/i);
        if (match && match[1]) title = match[1].trim();
        continue;
      }
      if (upper.startsWith('LUT_3D_SIZE')) {
        const parts = line.split(/\s+/);
        size = parseInt(parts[1], 10);
        continue;
      }
      if (upper.startsWith('LUT_1D_SIZE')) {
        throw new Error('僅支援 3D LUT（LUT_3D_SIZE），不支援 1D LUT。');
      }
      if (upper.startsWith('DOMAIN_MIN')) {
        const p = line.split(/\s+/);
        domainMin = [parseFloat(p[1]) || 0, parseFloat(p[2]) || 0, parseFloat(p[3]) || 0];
        continue;
      }
      if (upper.startsWith('DOMAIN_MAX')) {
        const p = line.split(/\s+/);
        domainMax = [parseFloat(p[1]) || 1, parseFloat(p[2]) || 1, parseFloat(p[3]) || 1];
        continue;
      }

      const parts = line.split(/\s+/);
      if (parts.length >= 3) {
        const r = parseFloat(parts[0]);
        const g = parseFloat(parts[1]);
        const b = parseFloat(parts[2]);
        if (!Number.isNaN(r) && !Number.isNaN(g) && !Number.isNaN(b)) {
          values.push(r, g, b);
        }
      }
    }

    if (!size || size < 2 || size > 65) {
      throw new Error(`無效的 LUT_3D_SIZE：${size}`);
    }
    const expected = size * size * size * 3;
    if (values.length < expected) {
      throw new Error(`LUT 資料不完整：預期 ${expected / 3} 筆色彩，實際 ${values.length / 3} 筆。`);
    }

    // Build 2D atlas: width = size * size, height = size
    // Layout: for blue slice b in [0..size-1], x = b*size + r, y = g
    const width = size * size;
    const height = size;
    const atlas = new Uint8Array(width * height * 4);

    let idx = 0;
    for (let b = 0; b < size; b++) {
      for (let g = 0; g < size; g++) {
        for (let r = 0; r < size; r++) {
          const rv = Math.max(0, Math.min(1, values[idx++]));
          const gv = Math.max(0, Math.min(1, values[idx++]));
          const bv = Math.max(0, Math.min(1, values[idx++]));

          const ax = b * size + r;
          const ay = g;
          const out = (ay * width + ax) * 4;
          atlas[out] = Math.round(rv * 255);
          atlas[out + 1] = Math.round(gv * 255);
          atlas[out + 2] = Math.round(bv * 255);
          atlas[out + 3] = 255;
        }
      }
    }

    return {
      title,
      size,
      width,
      height,
      domainMin,
      domainMax,
      atlas
    };
  }

  window.GRCubeLUT = {
    parse: parseCubeLUT,
    async loadFromURL(url, name) {
      const res = await fetch(url);
      if (!res.ok) throw new Error(`無法載入 LUT：${url}`);
      const text = await res.text();
      return parseCubeLUT(text, name);
    }
  };
})();
