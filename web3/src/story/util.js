// Small helpers shared by the story modules (no THREE, safe under Node).
export const emit = (name, detail) => { if (typeof window !== 'undefined') window.dispatchEvent(new CustomEvent(name, { detail })); };
export const toast = (text) => emit('srs:toast', { text });
export const norm = (s) => String(s).toUpperCase().replace(/[^A-Z0-9]/g, '');
export const esc = (s) => String(s ?? '').replace(/[&<>"]/g, c => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;' }[c]));
export const dist2 = (ax, az, bx, bz) => Math.hypot(ax - bx, az - bz);
export function inPoly(x, z, r) {
  let c = false;
  for (let i = 0, j = r.length - 1; i < r.length; j = i++) {
    const a = r[i], b = r[j];
    if ((a[1] > z) !== (b[1] > z) && x < (b[0] - a[0]) * (z - a[1]) / (b[1] - a[1]) + a[0]) c = !c;
  }
  return c;
}
export function inRings(rings, x, z) { for (const r of rings) if (inPoly(x, z, r)) return true; return false; }
// distance along / to a flat [x,z,x,z,...] polyline
export function pathLen(p) { let l = 0; for (let i = 2; i < p.length; i += 2) l += Math.hypot(p[i] - p[i - 2], p[i + 1] - p[i - 1]); return l; }
export function pathAt(p, s) {
  for (let i = 0; i + 3 < p.length; i += 2) {
    const dx = p[i + 2] - p[i], dz = p[i + 3] - p[i + 1], l = Math.hypot(dx, dz) || 1e-6;
    if (s <= l || i + 4 >= p.length) { const t = Math.max(0, Math.min(s, l)); return { x: p[i] + dx / l * t, z: p[i + 1] + dz / l * t, dx: dx / l, dz: dz / l }; }
    s -= l;
  }
  return { x: p[0] || 0, z: p[1] || 0, dx: 0, dz: -1 };
}
export function distToPath(p, x, z) {
  let best = 1e9;
  for (let i = 0; i + 3 < p.length; i += 2) {
    const ax = p[i], az = p[i + 1], bx = p[i + 2], bz = p[i + 3], dx = bx - ax, dz = bz - az, l2 = dx * dx + dz * dz || 1e-6;
    const t = Math.max(0, Math.min(1, ((x - ax) * dx + (z - az) * dz) / l2)); best = Math.min(best, Math.hypot(x - ax - dx * t, z - az - dz * t));
  }
  return best;
}
export function hash(s) { let h = 2166136261; for (let i = 0; i < s.length; i++) { h ^= s.charCodeAt(i); h = Math.imul(h, 16777619); } return ((h >>> 0) % 100000) / 100000; }
