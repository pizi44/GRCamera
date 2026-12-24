/**
 * GR Camera — Ricoh GR-Style Film Frame & EXIF Watermark Exporter
 * Renders gallery matte borders, camera model badges, EXIF telemetry, and film date stamps.
 */

(function () {
  function formatDateStamp(date = new Date()) {
    const yy = String(date.getFullYear()).slice(-2);
    const mm = String(date.getMonth() + 1).padStart(2, '0');
    const dd = String(date.getDate()).padStart(2, '0');
    return `'${yy} ${mm} ${dd}`;
  }

  function formatFullDate(date = new Date()) {
    const yyyy = date.getFullYear();
    const mm = String(date.getMonth() + 1).padStart(2, '0');
    const dd = String(date.getDate()).padStart(2, '0');
    return `${yyyy}.${mm}.${dd}`;
  }

  /**
   * Compose a photo canvas with optional GR EXIF frame.
   * @param {HTMLCanvasElement|HTMLImageElement} imgCanvas
   * @param {Object} meta { frameStyle, model, focal, aperture, shutter, iso, recipeName, customNote, showDate, date }
   * @returns {HTMLCanvasElement}
   */
  function renderFrame(imgCanvas, meta = {}) {
    const style = meta.frameStyle || 'none';
    const w = imgCanvas.width;
    const h = imgCanvas.height;

    if (style === 'none') {
      const out = document.createElement('canvas');
      out.width = w;
      out.height = h;
      const ctx = out.getContext('2d');
      ctx.drawImage(imgCanvas, 0, 0, w, h);
      if (meta.showDate) {
        drawDateStamp(ctx, w, h, meta.date);
      }
      return out;
    }

    const base = Math.max(w, h);
    const padSide = Math.round(base * (style === 'film-border' ? 0.045 : 0.052));
    const padTop = style === 'gallery-bottom' ? 0 : padSide;
    const footerH = Math.round(base * (style === 'gallery-bottom' ? 0.115 : 0.13));

    const outW = w + (style === 'gallery-bottom' ? 0 : padSide * 2);
    const outH = h + padTop + footerH;

    const out = document.createElement('canvas');
    out.width = outW;
    out.height = outH;
    const ctx = out.getContext('2d');

    const isDark = style === 'darkroom-black' || style === 'film-border';
    ctx.fillStyle = isDark ? (style === 'film-border' ? '#0b0b0c' : '#111113') : '#f6f5f2';
    ctx.fillRect(0, 0, outW, outH);

    // Subtle hairline shadow around image for tactile gallery print look
    const imgX = style === 'gallery-bottom' ? 0 : padSide;
    const imgY = padTop;
    if (style === 'classic-white') {
      ctx.save();
      ctx.strokeStyle = 'rgba(0,0,0,0.08)';
      ctx.lineWidth = Math.max(1, Math.round(base * 0.0012));
      ctx.strokeRect(imgX - 0.5, imgY - 0.5, w + 1, h + 1);
      ctx.restore();
    }

    ctx.drawImage(imgCanvas, imgX, imgY, w, h);

    if (meta.showDate || style === 'film-border') {
      drawDateStamp(ctx, w, h, meta.date, imgX, imgY);
    }

    // Typography metrics
    const primaryColor = isDark ? '#f2efe9' : '#141416';
    const secondaryColor = isDark ? 'rgba(242,239,233,0.58)' : 'rgba(20,20,22,0.56)';
    const accentColor = '#d13a2f'; // GR crimson accent dot
    const leftX = style === 'gallery-bottom' ? Math.round(outW * 0.045) : padSide;
    const rightX = style === 'gallery-bottom' ? outW - Math.round(outW * 0.045) : outW - padSide;
    const centerY = imgY + h + footerH * 0.52;

    const titleSize = Math.max(14, Math.round(footerH * 0.25));
    const subSize = Math.max(10, Math.round(footerH * 0.145));

    // Left: Model + GR crimson dot + Recipe
    ctx.textBaseline = 'middle';
    ctx.textAlign = 'left';

    ctx.font = `700 ${titleSize}px "Inter", "SF Pro Display", -apple-system, sans-serif`;
    const modelText = (meta.model || 'RICOH GR III').toUpperCase();
    ctx.fillStyle = primaryColor;
    ctx.fillText(modelText, leftX, centerY - subSize * 0.72);

    const modelW = ctx.measureText(modelText).width;
    ctx.beginPath();
    ctx.arc(leftX + modelW + titleSize * 0.42, centerY - subSize * 0.76, Math.max(2.5, titleSize * 0.14), 0, Math.PI * 2);
    ctx.fillStyle = accentColor;
    ctx.fill();

    ctx.font = `500 ${subSize}px "JetBrains Mono", "SF Mono", monospace`;
    ctx.fillStyle = secondaryColor;
    const recipeText = `${(meta.recipeName || 'Positive Film').toUpperCase()}${meta.customNote ? '  ·  ' + meta.customNote : ''}`;
    ctx.fillText(recipeText, leftX, centerY + subSize * 0.92);

    // Subtle vertical divider on right metadata block
    const exifLine = `${meta.focal || '28mm'}   ${meta.aperture || 'f/2.8'}   ${meta.shutter || '1/250s'}   ISO ${meta.iso || '400'}`;
    ctx.textAlign = 'right';
    ctx.font = `600 ${Math.round(subSize * 1.15)}px "JetBrains Mono", "SF Mono", monospace`;
    ctx.fillStyle = primaryColor;
    ctx.fillText(exifLine, rightX, centerY - subSize * 0.72);

    ctx.font = `400 ${Math.round(subSize * 0.95)}px "JetBrains Mono", "SF Mono", monospace`;
    ctx.fillStyle = secondaryColor;
    ctx.fillText(formatFullDate(meta.date || new Date()), rightX, centerY + subSize * 0.92);

    return out;
  }

  function drawDateStamp(ctx, w, h, date = new Date(), offsetX = 0, offsetY = 0) {
    const fontSize = Math.max(16, Math.round(Math.min(w, h) * 0.036));
    const text = formatDateStamp(date);
    ctx.save();
    ctx.font = `700 ${fontSize}px "JetBrains Mono", "Courier New", monospace`;
    ctx.textAlign = 'right';
    ctx.textBaseline = 'bottom';
    const x = offsetX + w - fontSize * 1.25;
    const y = offsetY + h - fontSize * 0.95;
    ctx.shadowColor = 'rgba(255, 110, 20, 0.85)';
    ctx.shadowBlur = fontSize * 0.45;
    ctx.fillStyle = '#ff9d3b';
    ctx.fillText(text, x, y);
    ctx.restore();
  }

  window.GRFrameRenderer = {
    renderFrame,
    formatDateStamp,
    formatFullDate
  };
})();
