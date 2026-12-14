/* Pli: the desktop folding with the lid. The shader is the app's (Packages/PliKit, ShaderSource.swift), written in GLSL:
   glass hinged on the bottom edge, tilted toward the eye, while the picture behind it stays where it was. Its settings
   are the app's defaults. The picture is the desktop of this page as it stands, painted on a canvas. */
const TILT = 50, EYE = 450, EYE_HEIGHT = 0.3, FROST = 0.09, GRAIN = 0.3, DARKENING = 0.05, BLACKOUT = 0.12, SOFT = 3, MAX_BLUR = 18;
const PANEL = 196; // millimeters, the height of a 14-inch MacBook Pro's screen

const vertex = `#version 300 es
void main() { vec2 c = vec2(float((gl_VertexID << 1) & 2), float(gl_VertexID & 2)); gl_Position = vec4(c * 2.0 - 1.0, 0.0, 1.0); }`;

const fragment = `#version 300 es
precision highp float;
uniform sampler2D source;
uniform vec2 size;
uniform float tilt, eyeDistance, maxBlur, darkening, softness, blackout, mips, texels;
uniform vec2 eye;
out vec4 result;
const int TAPS = 20;
float hash(vec2 p) { vec3 q = fract(vec3(p.xyx) * 0.1031); q += dot(q, q.yzx + 33.33); return fract((q.x + q.y) * q.z); }
vec3 at(vec2 p, float lod) {
  vec2 uv = p / size;
  float inside = step(0.0, uv.x) * step(uv.x, 1.0) * step(0.0, uv.y) * step(uv.y, 1.0);
  return textureLod(source, clamp(uv, 0.0, 1.0), lod).rgb * inside;
}
vec3 blurred(vec2 point, float radius, vec2 pixel) {
  if (radius < 0.5) return at(point, 0.0);
  float lod = max(clamp(log2(max(radius * texels * 0.5, 1.0)), 0.0, mips - 1.0) - 1.0, 0.0);
  float rotation = hash(pixel) * 6.2831853;
  vec2 direction = vec2(cos(rotation), sin(rotation));
  const vec2 golden = vec2(-0.7373688, 0.6754903);
  vec3 sum = vec3(0.0);
  for (int i = 0; i < TAPS; i++) {
    float f = float(i);
    float r = radius * 0.5 * sqrt((f + 0.5) / float(TAPS));
    vec2 jitter = (vec2(hash(pixel + f * 17.0), hash(pixel.yx + f * 31.0)) - 0.5) * ${GRAIN.toFixed(2)} * radius;
    sum += at(point + r * direction + jitter, lod);
    direction = vec2(direction.x * golden.x - direction.y * golden.y, direction.x * golden.y + direction.y * golden.x);
  }
  return sum / float(TAPS);
}
void main() {
  vec2 P = vec2(gl_FragCoord.x, size.y - gl_FragCoord.y);
  float d = size.y - P.y;
  vec2 g = vec2(P.x, size.y - d * cos(tilt));
  float z = d * sin(tilt);
  float depth = eyeDistance - z;
  result = vec4(0.0, 0.0, 0.0, 1.0);
  if (depth <= 1.0) return;
  vec2 q = eye + (g - eye) * (eyeDistance / depth);
  float radius = min(${FROST.toFixed(2)} * z, maxBlur);
  vec2 outside = max(max(-q, q - size), vec2(0.0));
  float coverage = clamp(1.0 - length(outside) / max(softness + radius, 1.0), 0.0, 1.0);
  if (coverage <= 0.0) return;
  float attenuation = max(1.0 - darkening * radius, 0.0) * blackout;
  result = vec4(clamp(blurred(q, radius, P) * attenuation * coverage, 0.0, 1.0), 1.0);
}`;

/** From the lid's angle to the fold, as the app's FoldMapper does with its defaults. */
export const fold = (angle, rest = 110) => {
  const full = 20;
  const start = Math.max(Math.min(rest - 6, 90), Math.min(rest, full + 10));
  return Math.max(0, Math.min(1, (start - angle) / (start - full)));
};

export function createFold(canvas) {
  let gl = null;
  let uniforms = null;
  let ready = false;

  function begin() {
    if (gl) return true;
    gl = canvas.getContext('webgl2', { alpha: false, antialias: false, powerPreference: 'low-power' });
    if (!gl) return false;
    const program = gl.createProgram();
    for (const [type, text] of [[gl.VERTEX_SHADER, vertex], [gl.FRAGMENT_SHADER, fragment]]) {
      const shader = gl.createShader(type);
      gl.shaderSource(shader, text);
      gl.compileShader(shader);
      if (!gl.getShaderParameter(shader, gl.COMPILE_STATUS)) { console.error(gl.getShaderInfoLog(shader)); gl = null; return false; }
      gl.attachShader(program, shader);
    }
    gl.linkProgram(program);
    gl.useProgram(program);
    uniforms = Object.fromEntries(['size', 'tilt', 'eyeDistance', 'maxBlur', 'darkening', 'softness', 'blackout', 'mips', 'texels', 'eye'].map((name) => [name, gl.getUniformLocation(program, name)]));
    gl.bindTexture(gl.TEXTURE_2D, gl.createTexture());
    gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_WRAP_S, gl.CLAMP_TO_EDGE);
    gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_WRAP_T, gl.CLAMP_TO_EDGE);
    gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_MIN_FILTER, gl.LINEAR_MIPMAP_LINEAR);
    gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_MAG_FILTER, gl.LINEAR);
    return true;
  }

  return {
    /** Takes the picture of the desktop the fold will show. False when this browser cannot draw it. */
    capture(screen, root) {
      if (!begin()) return false;
      const density = Math.min(devicePixelRatio || 1, 2, 2200 / screen.clientWidth);
      const width = Math.round(screen.clientWidth * density), height = Math.round(screen.clientHeight * density);
      canvas.width = width;
      canvas.height = height;
      const picture = paint(screen, root, width, height, density);
      gl.viewport(0, 0, width, height);
      gl.texImage2D(gl.TEXTURE_2D, 0, gl.RGBA, gl.RGBA, gl.UNSIGNED_BYTE, picture);
      gl.generateMipmap(gl.TEXTURE_2D);
      ready = true;
      return true;
    },
    draw(progress) {
      if (!ready) return;
      const { width, height } = canvas;
      const perMM = height / PANEL;
      const t = Math.max(0, Math.min(1, (progress - (1 - BLACKOUT)) / BLACKOUT));
      gl.uniform2f(uniforms.size, width, height);
      gl.uniform1f(uniforms.tilt, progress * TILT * Math.PI / 180);
      gl.uniform1f(uniforms.eyeDistance, EYE * perMM);
      gl.uniform2f(uniforms.eye, width / 2, EYE_HEIGHT * height);
      gl.uniform1f(uniforms.maxBlur, MAX_BLUR * perMM);
      gl.uniform1f(uniforms.darkening, DARKENING / perMM);
      gl.uniform1f(uniforms.softness, SOFT * perMM);
      gl.uniform1f(uniforms.blackout, 1 - t * t * (3 - 2 * t));
      gl.uniform1f(uniforms.mips, Math.floor(Math.log2(Math.max(width, height))) + 1);
      gl.uniform1f(uniforms.texels, 1);
      gl.drawArrays(gl.TRIANGLES, 0, 3);
    },
  };
}

/** Paints what is on the screen: boxes, pictures, drawings and words, where the page laid them out. */
function paint(screen, root, width, height, density) {
  const canvas = document.createElement('canvas');
  canvas.width = width;
  canvas.height = height;
  const ctx = canvas.getContext('2d');
  const origin = screen.getBoundingClientRect();
  const box = (rect) => [(rect.left - origin.left) * density, (rect.top - origin.top) * density, rect.width * density, rect.height * density];
  const zoom = (root.getBoundingClientRect().width / root.offsetWidth) * density;
  const seen = (color) => color && color !== 'transparent' && !/, 0\)$/.test(color) && !/\/ 0\)$/.test(color);

  function visit(node, opacity) {
    if (node.nodeType === Node.TEXT_NODE) { text(node, opacity); return; }
    if (node.nodeType !== Node.ELEMENT_NODE) return;
    if (node.matches('.pull, .hint, .fold, .dim, .over, button.isl-hit')) return;
    const style = getComputedStyle(node);
    if (style.display === 'none' || style.visibility === 'hidden') return;
    const alpha = opacity * Number(style.opacity);
    if (alpha < 0.02) return;
    const [x, y, w, h] = box(node.getBoundingClientRect());
    ctx.save();
    ctx.globalAlpha = alpha;
    const radii = ['TopLeft', 'TopRight', 'BottomRight', 'BottomLeft'].map((corner) => Math.min(parseFloat(style[`border${corner}Radius`]) * zoom || 0, w / 2, h / 2));
    const shape = () => { ctx.beginPath(); ctx.roundRect(x, y, w, h, radii); };
    if (node instanceof SVGSVGElement) {
      for (const part of node.querySelectorAll('path')) {
        const style2 = getComputedStyle(part);
        const m = part.getScreenCTM();
        ctx.setTransform(m.a * density, m.b * density, m.c * density, m.d * density, (m.e - origin.left) * density, (m.f - origin.top) * density);
        const path = new Path2D(part.getAttribute('d'));
        if (style2.fill !== 'none') { ctx.fillStyle = style2.fill; ctx.fill(path, style2.fillRule); }
        if (style2.stroke !== 'none') {
          ctx.strokeStyle = style2.stroke;
          ctx.lineWidth = parseFloat(style2.strokeWidth);
          ctx.lineCap = style2.strokeLinecap;
          ctx.lineJoin = style2.strokeLinejoin;
          ctx.stroke(path);
        }
      }
      ctx.restore();
      return;
    }
    if (seen(style.backgroundColor)) {
      shape();
      ctx.fillStyle = style.backgroundColor;
      if (node.classList.contains('win')) { ctx.shadowColor = 'rgb(0 0 0 / 0.5)'; ctx.shadowBlur = 40 * zoom; ctx.shadowOffsetY = 14 * zoom; }
      ctx.fill();
      ctx.shadowColor = 'transparent';
    }
    if (node instanceof HTMLImageElement && node.complete && node.naturalWidth) {
      const cover = style.objectFit === 'cover';
      const scale = (cover ? Math.max : Math.min)(w / node.naturalWidth, h / node.naturalHeight);
      const iw = node.naturalWidth * scale, ih = node.naturalHeight * scale;
      shape();
      ctx.clip();
      ctx.drawImage(node, x + (w - iw) / 2, y + (h - ih) / 2, iw, ih);
    } else if (node instanceof HTMLTextAreaElement) {
      ctx.fillStyle = style.color;
      ctx.font = `${style.fontWeight} ${parseFloat(style.fontSize) * zoom}px ${style.fontFamily}`;
      const pad = parseFloat(style.paddingLeft) * zoom, step = parseFloat(style.lineHeight) * zoom;
      let line = '', top = y + parseFloat(style.paddingTop) * zoom + step * 0.75;
      for (const word of node.value.split(/\s+/)) {
        if (ctx.measureText(`${line}${word} `).width > w - pad * 2) { ctx.fillText(line, x + pad, top); line = ''; top += step; }
        line += `${word} `;
      }
      ctx.fillText(line, x + pad, top);
    } else {
      if (style.overflow === 'hidden') { shape(); ctx.clip(); }
      node.childNodes.forEach((child) => visit(child, alpha));
    }
    ctx.restore();
  }

  function text(node, opacity) {
    if (!node.data.trim()) return;
    const style = getComputedStyle(node.parentElement);
    const range = document.createRange();
    ctx.save();
    ctx.globalAlpha = opacity;
    ctx.fillStyle = style.color;
    ctx.font = `${style.fontWeight} ${parseFloat(style.fontSize) * zoom}px ${style.fontFamily}`;
    if ('letterSpacing' in ctx) ctx.letterSpacing = `${(parseFloat(style.letterSpacing) || 0) * zoom}px`;
    if (style.textShadow !== 'none') { ctx.shadowColor = 'rgb(0 0 0 / 0.55)'; ctx.shadowBlur = 3 * zoom; ctx.shadowOffsetY = zoom; }
    for (const match of node.data.matchAll(/\S+/g)) {
      range.setStart(node, match.index);
      range.setEnd(node, match.index + match[0].length);
      const rect = range.getBoundingClientRect();
      if (!rect.width) continue;
      const [x, y, , h] = box(rect);
      const metrics = ctx.measureText(match[0]);
      const tall = metrics.fontBoundingBoxAscent + metrics.fontBoundingBoxDescent;
      ctx.fillText(match[0], x, y + (h - tall) / 2 + metrics.fontBoundingBoxAscent);
    }
    ctx.restore();
  }

  visit(root, 1);
  return canvas;
}
