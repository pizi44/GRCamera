/**
 * GR Camera — Real-Time WebGL Ricoh GR Film Simulation & 3D LUT Shader Engine
 * Supports live <video>, imported <img>/ImageBitmap, offscreen full-res export,
 * split Before/After comparison, optical halation, organic grain, and .cube 3D LUTs.
 */

(function () {
  const VERT_SRC = `
    attribute vec2 a_pos;
    varying vec2 v_uv;
    void main() {
      v_uv = a_pos * 0.5 + 0.5;
      v_uv.y = 1.0 - v_uv.y;
      gl_Position = vec4(a_pos, 0.0, 1.0);
    }
  `;

  const FRAG_SRC = `
    precision highp float;
    varying vec2 v_uv;

    uniform sampler2D u_tex;
    uniform sampler2D u_lut;
    uniform float u_hasLut;
    uniform float u_lutSize;
    uniform float u_lutStrength;
    uniform vec3 u_lutDomainMin;
    uniform vec3 u_lutDomainMax;

    uniform vec2 u_srcSize;
    uniform vec2 u_dstSize;
    uniform float u_cropZoom;
    uniform float u_mirror;
    uniform float u_time;
    uniform float u_compareX; // < 0 means disabled; 0..1 split wipe

    // Grading parameters
    uniform float u_ev;
    uniform float u_contrast;
    uniform float u_highlights;
    uniform float u_shadows;
    uniform float u_clarity;
    uniform float u_saturation;
    uniform float u_vibrance;
    uniform float u_temperature;
    uniform float u_tint;
    uniform float u_fade;
    uniform float u_grain;
    uniform float u_grainSize;
    uniform float u_vignette;
    uniform float u_halation;
    uniform float u_hueShift;
    uniform float u_mono;
    uniform vec3 u_monoMix;
    uniform vec3 u_shadowTint;
    uniform float u_shadowTintAmt;
    uniform vec3 u_highlightTint;
    uniform float u_highlightTintAmt;
    uniform mat3 u_colorMatrix;

    float luma(vec3 c) {
      return dot(c, vec3(0.2126, 0.7152, 0.0722));
    }

    // Hash-based film grain noise
    float hash12(vec2 p) {
      vec3 p3 = fract(vec3(p.xyx) * 0.1031);
      p3 += dot(p3, p3.yzx + 33.33);
      return fract((p3.x + p3.y) * p3.z);
    }

    // Map destination UV to aspect-matched center-cropped source UV
    vec2 mapUV(vec2 uv) {
      float srcAspect = u_srcSize.x / max(u_srcSize.y, 1.0);
      float dstAspect = u_dstSize.x / max(u_dstSize.y, 1.0);
      vec2 scale = vec2(1.0);
      if (srcAspect > dstAspect) {
        scale.x = dstAspect / srcAspect;
      } else {
        scale.y = srcAspect / dstAspect;
      }
      scale /= max(u_cropZoom, 1.0);
      vec2 outUV = (uv - 0.5) * scale + 0.5;
      if (u_mirror > 0.5) {
        outUV.x = 1.0 - outUV.x;
      }
      return clamp(outUV, 0.0, 1.0);
    }

    // Trilinear sample from 2D LUT atlas (width = N*N, height = N)
    vec3 sampleLUT(vec3 col) {
      float n = u_lutSize;
      vec3 norm = clamp((col - u_lutDomainMin) / max(u_lutDomainMax - u_lutDomainMin, vec3(0.0001)), 0.0, 1.0);
      float bSlice = norm.b * (n - 1.0);
      float b0 = floor(bSlice);
      float b1 = min(b0 + 1.0, n - 1.0);
      float bFrac = bSlice - b0;

      float invW = 1.0 / (n * n);
      float invH = 1.0 / n;
      float rCoord = norm.r * (n - 1.0) + 0.5;
      float gCoord = (norm.g * (n - 1.0) + 0.5) * invH;

      vec2 uv0 = vec2((b0 * n + rCoord) * invW, gCoord);
      vec2 uv1 = vec2((b1 * n + rCoord) * invW, gCoord);

      vec3 c0 = texture2D(u_lut, uv0).rgb;
      vec3 c1 = texture2D(u_lut, uv1).rgb;
      return mix(c0, c1, bFrac);
    }

    // Hue rotation in YIQ-like space
    vec3 applyHueShift(vec3 col, float angle) {
      const vec3 k = vec3(0.57735);
      float cosA = cos(angle);
      return col * cosA + cross(k, col) * sin(angle) + k * dot(k, col) * (1.0 - cosA);
    }

    vec3 applyToneCurve(vec3 c, float contrastAmt) {
      // Smooth photographic S-curve around midtone pivot
      vec3 centered = c - 0.5;
      vec3 s = c + contrastAmt * 0.42 * (centered * (1.0 - 4.0 * centered * centered)) * 2.0;
      return clamp(s, 0.0, 1.0);
    }

    void main() {
      vec2 suv = mapUV(v_uv);
      vec3 orig = texture2D(u_tex, suv).rgb;

      // Split wipe compare: left side shows original
      if (u_compareX >= 0.0 && v_uv.x < u_compareX) {
        gl_FragColor = vec4(orig, 1.0);
        return;
      }

      vec3 col = orig;
      vec2 texel = vec2(1.0) / max(u_srcSize, vec2(1.0));

      // 1. Clarity (multi-tap local contrast)
      if (abs(u_clarity) > 0.005) {
        vec2 o = texel * 2.2;
        vec3 blur = (
          texture2D(u_tex, clamp(suv + vec2(o.x, 0.0), 0.0, 1.0)).rgb +
          texture2D(u_tex, clamp(suv - vec2(o.x, 0.0), 0.0, 1.0)).rgb +
          texture2D(u_tex, clamp(suv + vec2(0.0, o.y), 0.0, 1.0)).rgb +
          texture2D(u_tex, clamp(suv - vec2(0.0, o.y), 0.0, 1.0)).rgb
        ) * 0.25;
        float midMask = 1.0 - abs(luma(col) * 2.0 - 1.0);
        col = clamp(col + (col - blur) * u_clarity * 0.95 * (0.4 + 0.6 * midMask), 0.0, 1.0);
      }

      // 2. Optical Halation (warm amber-red bloom around bright highlights)
      if (u_halation > 0.005) {
        vec3 bloom = vec3(0.0);
        float r1 = 3.5;
        float r2 = 8.0;
        vec2 d1 = texel * r1;
        vec2 d2 = texel * r2;
        vec3 s1 = texture2D(u_tex, clamp(suv + vec2(d1.x, 0.0), 0.0, 1.0)).rgb;
        vec3 s2 = texture2D(u_tex, clamp(suv - vec2(d1.x, 0.0), 0.0, 1.0)).rgb;
        vec3 s3 = texture2D(u_tex, clamp(suv + vec2(0.0, d1.y), 0.0, 1.0)).rgb;
        vec3 s4 = texture2D(u_tex, clamp(suv - vec2(0.0, d1.y), 0.0, 1.0)).rgb;
        vec3 s5 = texture2D(u_tex, clamp(suv + vec2(d2.x, d2.y), 0.0, 1.0)).rgb;
        vec3 s6 = texture2D(u_tex, clamp(suv + vec2(-d2.x, d2.y), 0.0, 1.0)).rgb;
        vec3 s7 = texture2D(u_tex, clamp(suv + vec2(d2.x, -d2.y), 0.0, 1.0)).rgb;
        vec3 s8 = texture2D(u_tex, clamp(suv + vec2(-d2.x, -d2.y), 0.0, 1.0)).rgb;
        vec3 avg = (s1 + s2 + s3 + s4 + s5 + s6 + s7 + s8) * 0.125;
        float hl = smoothstep(0.62, 1.0, luma(avg));
        bloom = avg * hl * vec3(1.18, 0.68, 0.34);
        col = clamp(col + bloom * u_halation * 0.55, 0.0, 1.0);
      }

      // 3. Exposure EV
      col *= pow(2.0, u_ev);
      col = clamp(col, 0.0, 1.0);

      // 4. White Balance (Temperature & Tint)
      col.r += u_temperature * 0.10 + u_tint * 0.04;
      col.g += -u_tint * 0.07;
      col.b += -u_temperature * 0.11 + u_tint * 0.04;
      col = clamp(col, 0.0, 1.0);

      // 5. Shadows & Highlights
      float y = luma(col);
      float shMask = pow(clamp(1.0 - y, 0.0, 1.0), 1.75);
      float hiMask = pow(clamp(y, 0.0, 1.0), 1.75);
      col += col * (u_shadows * 0.58 * shMask);
      col += (1.0 - col) * (u_highlights * 0.45 * hiMask);
      // Allow shadow deepening / highlight recovery
      col = clamp(col + u_shadows * 0.09 * shMask + u_highlights * 0.08 * hiMask, 0.0, 1.0);

      // 6. 3x3 Color Dye Matrix
      col = clamp(u_colorMatrix * col, 0.0, 1.0);

      // 7. Hue shift
      if (abs(u_hueShift) > 0.001) {
        col = clamp(applyHueShift(col, u_hueShift * 3.14159), 0.0, 1.0);
      }

      // 8. Contrast S-curve
      col = applyToneCurve(col, u_contrast);

      // 9. Saturation & Vibrance
      float lumPost = luma(col);
      if (u_mono < 0.999) {
        float satCurr = max(col.r, max(col.g, col.b)) - min(col.r, min(col.g, col.b));
        float vibBoost = u_vibrance * (1.0 - satCurr);
        float satFactor = max(0.0, 1.0 + u_saturation + vibBoost);
        col = mix(vec3(lumPost), col, satFactor);
      }

      // 10. Split toning
      float lumST = luma(col);
      float sW = smoothstep(0.62, 0.0, lumST);
      float hW = smoothstep(0.38, 1.0, lumST);
      col = mix(col, col * 0.65 + u_shadowTint * 0.55, u_shadowTintAmt * sW);
      col = mix(col, col * 0.72 + u_highlightTint * 0.42, u_highlightTintAmt * hW);

      // 11. Monochrome channel mixer (for GR Hi-BW, HMN, SMN)
      if (u_mono > 0.001) {
        float m = clamp(dot(col, u_monoMix), 0.0, 1.0);
        // Apply extra crisp silver curve on monochrome
        vec3 monoCol = vec3(m);
        if (u_highlightTintAmt > 0.001) {
          monoCol = mix(monoCol, monoCol * vec3(1.02, 0.99, 0.94), u_highlightTintAmt * hW);
        }
        col = mix(col, monoCol, u_mono);
      }

      // 12. Matte Film Fade (Toe Lift)
      if (u_fade > 0.001) {
        float lift = u_fade * 0.145;
        col = lift + col * (1.0 - lift * 1.12);
      }

      // 13. Optional .cube 3D LUT blending
      if (u_hasLut > 0.5 && u_lutStrength > 0.001) {
        vec3 lutCol = sampleLUT(clamp(col, 0.0, 1.0));
        col = mix(col, lutCol, u_lutStrength);
      }

      // 14. Optical Vignette
      if (u_vignette > 0.001) {
        vec2 vd = (v_uv - 0.5) * vec2(1.05, 1.0);
        float dist = length(vd);
        float vig = smoothstep(0.36, 0.92, dist);
        col *= (1.0 - vig * u_vignette * 0.68);
      }

      // 15. Luminance-weighted organic Film Grain
      if (u_grain > 0.001) {
        vec2 gCoord = floor(v_uv * u_dstSize / max(u_grainSize, 0.8));
        float n1 = hash12(gCoord + fract(u_time * 0.173) * 100.0);
        float n2 = hash12(gCoord + 17.31 + fract(u_time * 0.291) * 100.0);
        float grainNoise = (n1 + n2 - 1.0); // triangular distribution, softer & more filmic
        float gLum = luma(col);
        float gWeight = 0.38 + 0.62 * (1.0 - abs(gLum * 2.0 - 1.0));
        col += grainNoise * u_grain * 0.16 * gWeight;
      }

      gl_FragColor = vec4(clamp(col, 0.0, 1.0), 1.0);
    }
  `;

  function compileShader(gl, type, source) {
    const shader = gl.createShader(type);
    gl.shaderSource(shader, source);
    gl.compileShader(shader);
    if (!gl.getShaderParameter(shader, gl.COMPILE_STATUS)) {
      const log = gl.getShaderInfoLog(shader);
      gl.deleteShader(shader);
      throw new Error('Shader compile error: ' + log);
    }
    return shader;
  }

  class GRWebGLEngine {
    constructor(canvas) {
      this.canvas = canvas;
      const opts = { preserveDrawingBuffer: true, premultipliedAlpha: false, antialias: false };
      this.gl = canvas.getContext('webgl2', opts) || canvas.getContext('webgl', opts) || canvas.getContext('experimental-webgl', opts);
      if (!this.gl) {
        throw new Error('您的瀏覽器不支援 WebGL 即時濾鏡引擎。');
      }
      this.init();
      this.hasLut = false;
      this.lutMeta = { size: 2, domainMin: [0, 0, 0], domainMax: [1, 1, 1] };
    }

    init() {
      const gl = this.gl;
      const vs = compileShader(gl, gl.VERTEX_SHADER, VERT_SRC);
      const fs = compileShader(gl, gl.FRAGMENT_SHADER, FRAG_SRC);
      const prog = gl.createProgram();
      gl.attachShader(prog, vs);
      gl.attachShader(prog, fs);
      gl.linkProgram(prog);
      if (!gl.getProgramParameter(prog, gl.LINK_STATUS)) {
        throw new Error('Program link error: ' + gl.getProgramInfoLog(prog));
      }
      this.prog = prog;
      gl.useProgram(prog);

      const verts = new Float32Array([-1, -1, 1, -1, -1, 1, 1, 1]);
      const buf = gl.createBuffer();
      gl.bindBuffer(gl.ARRAY_BUFFER, buf);
      gl.bufferData(gl.ARRAY_BUFFER, verts, gl.STATIC_DRAW);
      const loc = gl.getAttribLocation(prog, 'a_pos');
      gl.enableVertexAttribArray(loc);
      gl.vertexAttribPointer(loc, 2, gl.FLOAT, false, 0, 0);

      // Source texture
      this.srcTex = gl.createTexture();
      gl.bindTexture(gl.TEXTURE_2D, this.srcTex);
      gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_WRAP_S, gl.CLAMP_TO_EDGE);
      gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_WRAP_T, gl.CLAMP_TO_EDGE);
      gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_MIN_FILTER, gl.LINEAR);
      gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_MAG_FILTER, gl.LINEAR);

      // 3D LUT 2D atlas texture
      this.lutTex = gl.createTexture();
      gl.bindTexture(gl.TEXTURE_2D, this.lutTex);
      gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_WRAP_S, gl.CLAMP_TO_EDGE);
      gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_WRAP_T, gl.CLAMP_TO_EDGE);
      gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_MIN_FILTER, gl.LINEAR);
      gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_MAG_FILTER, gl.LINEAR);
      // Upload dummy 2x1 pixel so sampler is always complete
      gl.texImage2D(gl.TEXTURE_2D, 0, gl.RGBA, 2, 1, 0, gl.RGBA, gl.UNSIGNED_BYTE, new Uint8Array(8));

      // Cache uniform locations
      const uNames = [
        'u_tex', 'u_lut', 'u_hasLut', 'u_lutSize', 'u_lutStrength', 'u_lutDomainMin', 'u_lutDomainMax',
        'u_srcSize', 'u_dstSize', 'u_cropZoom', 'u_mirror', 'u_time', 'u_compareX',
        'u_ev', 'u_contrast', 'u_highlights', 'u_shadows', 'u_clarity', 'u_saturation', 'u_vibrance',
        'u_temperature', 'u_tint', 'u_fade', 'u_grain', 'u_grainSize', 'u_vignette', 'u_halation',
        'u_hueShift', 'u_mono', 'u_monoMix', 'u_shadowTint', 'u_shadowTintAmt',
        'u_highlightTint', 'u_highlightTintAmt', 'u_colorMatrix'
      ];
      this.u = {};
      for (const n of uNames) this.u[n] = gl.getUniformLocation(prog, n);
    }

    setLUT(lutObj) {
      const gl = this.gl;
      if (!lutObj) {
        this.hasLut = false;
        return;
      }
      gl.bindTexture(gl.TEXTURE_2D, this.lutTex);
      gl.pixelStorei(gl.UNPACK_ALIGNMENT, 1);
      gl.texImage2D(gl.TEXTURE_2D, 0, gl.RGBA, lutObj.width, lutObj.height, 0, gl.RGBA, gl.UNSIGNED_BYTE, lutObj.atlas);
      this.lutMeta = {
        size: lutObj.size,
        domainMin: lutObj.domainMin || [0, 0, 0],
        domainMax: lutObj.domainMax || [1, 1, 1]
      };
      this.hasLut = true;
    }

    render(source, srcW, srcH, params, opts = {}) {
      const gl = this.gl;
      const dstW = this.canvas.width;
      const dstH = this.canvas.height;
      if (!srcW || !srcH || !dstW || !dstH) return;

      gl.viewport(0, 0, dstW, dstH);
      gl.useProgram(this.prog);

      gl.activeTexture(gl.TEXTURE0);
      gl.bindTexture(gl.TEXTURE_2D, this.srcTex);
      gl.texImage2D(gl.TEXTURE_2D, 0, gl.RGBA, gl.RGBA, gl.UNSIGNED_BYTE, source);
      gl.uniform1i(this.u.u_tex, 0);

      gl.activeTexture(gl.TEXTURE1);
      gl.bindTexture(gl.TEXTURE_2D, this.lutTex);
      gl.uniform1i(this.u.u_lut, 1);

      const p = Object.assign({}, window.GR_DEFAULT_PARAMS, params);
      gl.uniform1f(this.u.u_hasLut, this.hasLut ? 1.0 : 0.0);
      gl.uniform1f(this.u.u_lutSize, this.lutMeta.size);
      gl.uniform1f(this.u.u_lutStrength, p.lutStrength ?? 1.0);
      gl.uniform3fv(this.u.u_lutDomainMin, this.lutMeta.domainMin);
      gl.uniform3fv(this.u.u_lutDomainMax, this.lutMeta.domainMax);

      gl.uniform2f(this.u.u_srcSize, srcW, srcH);
      gl.uniform2f(this.u.u_dstSize, dstW, dstH);
      gl.uniform1f(this.u.u_cropZoom, opts.cropZoom || 1.0);
      gl.uniform1f(this.u.u_mirror, opts.mirror ? 1.0 : 0.0);
      gl.uniform1f(this.u.u_time, opts.time ?? 1.0);
      gl.uniform1f(this.u.u_compareX, opts.compareX ?? -1.0);

      gl.uniform1f(this.u.u_ev, p.ev);
      gl.uniform1f(this.u.u_contrast, p.contrast);
      gl.uniform1f(this.u.u_highlights, p.highlights);
      gl.uniform1f(this.u.u_shadows, p.shadows);
      gl.uniform1f(this.u.u_clarity, p.clarity);
      gl.uniform1f(this.u.u_saturation, p.saturation);
      gl.uniform1f(this.u.u_vibrance, p.vibrance);
      gl.uniform1f(this.u.u_temperature, p.temperature);
      gl.uniform1f(this.u.u_tint, p.tint);
      gl.uniform1f(this.u.u_fade, p.fade);
      gl.uniform1f(this.u.u_grain, p.grain);
      gl.uniform1f(this.u.u_grainSize, p.grainSize || 1.35);
      gl.uniform1f(this.u.u_vignette, p.vignette);
      gl.uniform1f(this.u.u_halation, p.halation);
      gl.uniform1f(this.u.u_hueShift, p.hueShift);
      gl.uniform1f(this.u.u_mono, p.mono);
      gl.uniform3f(this.u.u_monoMix, p.monoR, p.monoG, p.monoB);
      gl.uniform3fv(this.u.u_shadowTint, p.shadowTint);
      gl.uniform1f(this.u.u_shadowTintAmt, p.shadowTintAmt);
      gl.uniform3fv(this.u.u_highlightTint, p.highlightTint);
      gl.uniform1f(this.u.u_highlightTintAmt, p.highlightTintAmt);

      // WebGL expects column-major mat3; transpose from row-major
      const m = p.colorMatrix;
      gl.uniformMatrix3fv(this.u.u_colorMatrix, false, [
        m[0], m[3], m[6],
        m[1], m[4], m[7],
        m[2], m[5], m[8]
      ]);

      gl.drawArrays(gl.TRIANGLE_STRIP, 0, 4);
    }

    /**
     * Render full-resolution still capture onto an offscreen canvas.
     */
    static captureToCanvas(source, srcW, srcH, params, opts = {}) {
      const targetRatio = opts.aspectRatio || (srcW / srcH);
      const cropZoom = opts.cropZoom || 1.0;

      // Determine largest crisp output fitting source crop without upscaling excessively
      let cropW = srcW;
      let cropH = srcH;
      if (srcW / srcH > targetRatio) {
        cropW = srcH * targetRatio;
      } else {
        cropH = srcW / targetRatio;
      }
      cropW = cropW / cropZoom;
      cropH = cropH / cropZoom;

      const maxEdge = opts.maxEdge || 8192;
      let outW = Math.round(cropW);
      let outH = Math.round(cropH);
      if (Math.max(outW, outH) > maxEdge) {
        const s = maxEdge / Math.max(outW, outH);
        outW = Math.round(outW * s);
        outH = Math.round(outH * s);
      }
      outW = Math.max(200, outW);
      outH = Math.max(200, outH);

      const off = document.createElement('canvas');
      off.width = outW;
      off.height = outH;
      const engine = new GRWebGLEngine(off);
      const glMax = engine.gl.getParameter(engine.gl.MAX_TEXTURE_SIZE) || 4096;
      if (Math.max(off.width, off.height) > glMax) {
        const gs = glMax / Math.max(off.width, off.height);
        off.width = Math.round(off.width * gs);
        off.height = Math.round(off.height * gs);
      }
      if (opts.lut) engine.setLUT(opts.lut);
      engine.render(source, srcW, srcH, params, {
        cropZoom,
        mirror: opts.mirror || false,
        time: opts.time ?? Math.random() * 100,
        compareX: -1.0
      });
      return off;
    }
  }

  window.GRWebGLEngine = GRWebGLEngine;
})();
