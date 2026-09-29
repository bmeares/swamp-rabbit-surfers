// Photo grades. Each grade is one CSS filter chain + tint / vignette / grain numbers: the live preview uses them as CSS (a filter on the canvas, gradient overlays), and the
// saved postcard replays the very same maths per pixel (CSS filter matrices from the Filter Effects spec), so what you see is what the PNG holds.
export const GRADES = [
  { id: 'natural', name: 'Natural', sat: 1, con: 1, bri: 1, sep: 0, tint: null, vig: 0.14, grain: 0 },
  { id: 'warm', name: 'Warm film', sat: 0.84, con: 1.1, bri: 1.03, sep: 0.2, tint: [255, 170, 90, 0.1], vig: 0.34, grain: 0.035 },
  { id: 'dusk', name: 'Dusk', sat: 0.9, con: 1.06, bri: 0.94, sep: 0.1, tint: [120, 90, 190, 0.2], hi: [255, 190, 140, 0.1], vig: 0.3, grain: 0 },
  { id: 'vivid', name: 'Vivid', sat: 1.35, con: 1.12, bri: 1.02, sep: 0, tint: null, vig: 0.2, grain: 0 },
  { id: 'mono', name: 'Mono', sat: 0, con: 1.18, bri: 1.02, sep: 0.08, tint: null, vig: 0.4, grain: 0.03 },
];
export const cssFilter = g => `saturate(${g.sat}) contrast(${g.con}) brightness(${g.bri})${g.sep ? ` sepia(${g.sep})` : ''}`;

// per-pixel grade in place (ImageData): saturate, contrast, brightness, sepia (Filter Effects matrices), then the colour tint
export function applyGrade(im, g) {
  const d = im.data, n = d.length, s = g.sat, c = g.con, b = g.bri, sp = g.sep, t = g.tint;
  const a1 = 0.213 + 0.787 * s, a2 = 0.715 - 0.715 * s, a3 = 0.072 - 0.072 * s, b1 = 0.213 - 0.213 * s, b2 = 0.715 + 0.285 * s, b3 = 0.072 - 0.072 * s, c1 = 0.213 - 0.213 * s, c2 = 0.715 - 0.715 * s, c3 = 0.072 + 0.928 * s;
  const q = 1 - sp, s11 = 0.393 + 0.607 * q, s12 = 0.769 - 0.769 * q, s13 = 0.189 - 0.189 * q, s21 = 0.349 - 0.349 * q, s22 = 0.686 + 0.314 * q, s23 = 0.168 - 0.168 * q, s31 = 0.272 - 0.272 * q, s32 = 0.534 - 0.534 * q, s33 = 0.131 + 0.869 * q;
  const co = (1 - c) * 127.5;
  for (let i = 0; i < n; i += 4) {
    let r = d[i], gg = d[i + 1], bl = d[i + 2];
    let R = a1 * r + a2 * gg + a3 * bl, G = b1 * r + b2 * gg + b3 * bl, B = c1 * r + c2 * gg + c3 * bl;
    R = R * c + co; G = G * c + co; B = B * c + co; R *= b; G *= b; B *= b;
    if (sp) { const r2 = s11 * R + s12 * G + s13 * B, g2 = s21 * R + s22 * G + s23 * B, b2b = s31 * R + s32 * G + s33 * B; R = r2; G = g2; B = b2b; }
    if (t) { const k = t[3]; R += (t[0] - R) * k; G += (t[1] - G) * k; B += (t[2] - B) * k; }
    d[i] = R < 0 ? 0 : R > 255 ? 255 : R; d[i + 1] = G < 0 ? 0 : G > 255 ? 255 : G; d[i + 2] = B < 0 ? 0 : B > 255 ? 255 : B;
  }
}
export function addGrain(im, amt, seed = 1) {
  const d = im.data; let x = seed * 2654435761 >>> 0;
  for (let i = 0; i < d.length; i += 4) { x ^= x << 13; x >>>= 0; x ^= x >>> 17; x ^= x << 5; x >>>= 0; const n = ((x & 255) / 255 - 0.5) * 255 * amt; d[i] += n; d[i + 1] += n; d[i + 2] += n; }
}
export function vignette(g, w, h, amt) {
  const r = Math.hypot(w, h) / 2, v = g.createRadialGradient(w / 2, h / 2, r * 0.36, w / 2, h / 2, r * 0.98); v.addColorStop(0, 'rgba(10,6,3,0)'); v.addColorStop(1, `rgba(10,6,3,${Math.min(0.9, amt * 2.1)})`); g.fillStyle = v; g.fillRect(0, 0, w, h);
}
// edge blur (a cheap depth-of-field): the frame blurred by down / up scaling, faded in toward the edges by a radial mask
export function edgeBlur(src, w, h, amt) {
  if (amt <= 0.01) return null;
  const f = 1 / (2 + amt * 10), sw = Math.max(8, Math.round(w * f)), sh = Math.max(8, Math.round(h * f));
  const a = document.createElement('canvas'); a.width = sw; a.height = sh; const ag = a.getContext('2d'); ag.imageSmoothingQuality = 'high'; ag.drawImage(src, 0, 0, sw, sh);
  const b = document.createElement('canvas'); b.width = sw * 2; b.height = sh * 2; const bg = b.getContext('2d'); bg.imageSmoothingQuality = 'high'; bg.drawImage(a, 0, 0, sw * 2, sh * 2);   // two-step up for smoothness
  const o = document.createElement('canvas'); o.width = w; o.height = h; const og = o.getContext('2d'); og.imageSmoothingQuality = 'high'; og.drawImage(b, 0, 0, w, h);
  og.globalCompositeOperation = 'destination-in'; const r = Math.hypot(w, h) / 2, m = og.createRadialGradient(w / 2, h / 2, r * 0.32, w / 2, h / 2, r * 0.9); m.addColorStop(0, 'rgba(0,0,0,0)'); m.addColorStop(1, 'rgba(0,0,0,1)'); og.fillStyle = m; og.fillRect(0, 0, w, h);
  return o;
}
