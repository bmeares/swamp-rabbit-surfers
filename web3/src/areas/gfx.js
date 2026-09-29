// Geometry batcher for the special areas: boxes, cylinders, blobs, roofs, draped ribbons / polygons, all merged into a few vertex-coloured meshes drawn with
// the shared kit material (night windows: aMask 3 = emissive at night). Pure geometry, no scene access. Ground-following pieces take a `ground(x, z)` function.
import * as THREE from 'three';
import { ShapeUtils } from 'three';
import { lin } from '../kit.js';
import { kitMaterial } from '../materials.js';

const M4 = new THREE.Matrix4(), Q = new THREE.Quaternion(), E = new THREE.Euler(), V = new THREE.Vector3(), S = new THREE.Vector3(), N3 = new THREE.Matrix3();
let KIT = null, KIT_DECAL = null;
export const kitMat = () => KIT || (KIT = kitMaterial());
export const decalMat = () => KIT_DECAL || (KIT_DECAL = kitMaterial({ polygonOffset: true, polygonOffsetFactor: -2, polygonOffsetUnits: -2 }));

export class Batch {
  constructor() { this.pos = []; this.nor = []; this.col = []; this.msk = []; this.idx = []; this.n = 0; this.base = new THREE.Matrix4(); }
  get tris() { return this.idx.length / 3; }
  // append a THREE geometry (indexed or not) with a transform, one colour, optional vertical shade gradient (grad 0..1) and mask (0 fixed colour, 3 emissive at night)
  add(g, m4, hex, mask = 0, grad = 0) {
    const [r, gg, b] = lin(hex), p = g.attributes.position, nr = g.attributes.normal, ix = g.index;
    N3.getNormalMatrix(m4);
    let y0 = 1e9, y1 = -1e9;
    if (grad) for (let i = 0; i < p.count; i++) { V.fromBufferAttribute(p, i).applyMatrix4(m4); if (V.y < y0) y0 = V.y; if (V.y > y1) y1 = V.y; }
    const base = this.n;
    for (let i = 0; i < p.count; i++) {
      V.fromBufferAttribute(p, i).applyMatrix4(m4); this.pos.push(V.x, V.y, V.z);
      S.fromBufferAttribute(nr, i).applyMatrix3(N3).normalize(); this.nor.push(S.x, S.y, S.z);
      const k = grad ? 1 - grad + grad * ((V.y - y0) / Math.max(1e-3, y1 - y0)) * 1.2 : 1;
      this.col.push(r * k, gg * k, b * k); this.msk.push(mask);
    }
    if (ix) for (let i = 0; i < ix.count; i++) this.idx.push(base + ix.getX(i)); else for (let i = 0; i < p.count; i++) this.idx.push(base + i);
    this.n += p.count; return this;
  }
  _m(x, y, z, ry = 0, rx = 0, rz = 0, sx = 1, sy = 1, sz = 1) { E.set(rx, ry, rz, 'YXZ'); Q.setFromEuler(E); return this.base.clone().multiply(M4.compose(V.set(x, y, z), Q, S.set(sx, sy, sz))); }
  // local frame: everything added inside fn is placed relative to (x, y, z) rotated by yaw ry (three.js rotation.y: local -z -> world heading = -ry)
  group(x, y, z, ry, fn) { const prev = this.base; E.set(0, ry, 0); Q.setFromEuler(E); this.base = prev.clone().multiply(new THREE.Matrix4().compose(new THREE.Vector3(x, y, z), Q.clone(), new THREE.Vector3(1, 1, 1))); fn(this); this.base = prev; return this; }
  // vertical wall quad from (ax, az) to (bx, bz), y0..y1, facing (nx, nz) (outward), flat colour (mask 3 = lit at night)
  vq(ax, az, bx, bz, y0, y1, hex, nx, nz, mask = 0) {
    const B = this.base, P = [[ax, y0, az], [bx, y0, bz], [bx, y1, bz], [ax, y1, az]].map(p => new THREE.Vector3(...p).applyMatrix4(B));
    const n = new THREE.Vector3(nx, 0, nz).transformDirection(B), c = new THREE.Vector3().subVectors(P[1], P[0]).cross(new THREE.Vector3().subVectors(P[3], P[0])), [r, g, b] = lin(hex), base = this.n;
    const ord = c.dot(n) >= 0 ? [0, 1, 2, 3] : [0, 3, 2, 1];
    for (const i of ord) { this.pos.push(P[i].x, P[i].y, P[i].z); this.nor.push(n.x, n.y, n.z); this.col.push(r, g, b); this.msk.push(mask); }
    this.idx.push(base, base + 1, base + 2, base, base + 2, base + 3); this.n += 4; return this;
  }
  // extruded polygon [[x,z],...]: walls (flat wall colour) + flat roof; y = ground level of the base (walls also go `skirt` m below it)
  prism(pts, y, h, wallHex, roofHex, o = {}) {
    const ar = pts.reduce((a, p, i) => { const q = pts[(i + 1) % pts.length]; return a + p[0] * q[1] - q[0] * p[1]; }, 0), sg = ar > 0 ? 1 : -1, sk = o.skirt || 0;
    for (let i = 0; i < pts.length; i++) { const a = pts[i], c = pts[(i + 1) % pts.length], dx = c[0] - a[0], dz = c[1] - a[1], L = Math.hypot(dx, dz) || 1; this.vq(a[0], a[1], c[0], c[1], y - sk, y + h, wallHex, sg * dz / L, -sg * dx / L, o.mask || 0); }
    const v2 = pts.map(p => new THREE.Vector2(p[0], p[1])), tri = ShapeUtils.triangulateShape(v2, []), [r, g, b] = lin(roofHex);
    for (const t of tri) { const i0 = this.n; for (const k of t) { const p = new THREE.Vector3(pts[k][0], y + h, pts[k][1]).applyMatrix4(this.base); this.pos.push(p.x, p.y, p.z); this.nor.push(0, 1, 0); this.col.push(r, g, b); this.msk.push(0); } this.n += 3; this.idx.push(i0, i0 + 1, i0 + 2); }
    return this;
  }
  // box with its bottom centre at (x, y, z); size w (x) h (y) d (z); yaw ry about y
  box(x, y, z, w, h, d, hex, o = {}) { return this.add(BOX, this._m(x, y + h / 2, z, o.ry, o.rx, o.rz, w, h, d), hex, o.mask || 0, o.grad || 0); }
  // vertical cylinder / frustum, bottom centre (x, y, z)
  cyl(x, y, z, rTop, rBot, h, hex, o = {}) { const g = cylGeo(o.seg || 8, rTop / Math.max(rBot, 1e-4)); return this.add(g, this._m(x, y + h / 2, z, o.ry, o.rx, o.rz, rBot, h, rBot), hex, o.mask || 0, o.grad || 0); }
  cone(x, y, z, r, h, hex, o = {}) { return this.add(coneGeo(o.seg || 8), this._m(x, y + h / 2, z, o.ry, 0, 0, r, h, r), hex, o.mask || 0, o.grad === undefined ? 0.35 : o.grad); }
  // smooth ellipsoid centred at (x, y, z) with radii rx ry rz
  ell(x, y, z, rx, ry, rz, hex, o = {}) { return this.add(sphereGeo(o.seg || 8), this._m(x, y, z, o.ry, o.rx, o.rz, rx, ry, rz), hex, o.mask || 0, o.grad === undefined ? 0.4 : o.grad); }
  // gable roof: footprint w (x) by d (z), ridge along z, rising h, bottom at y; eave overhang o.over
  gable(x, y, z, w, d, h, hex, o = {}) { const ov = o.over || 0; return this.add(gableGeo(), this._m(x, y, z, o.ry, 0, 0, w + ov * 2, h, d + ov * 2), hex, o.mask || 0, 0); }
  // hip-ish low pyramid roof over w x d
  hip(x, y, z, w, d, h, hex, o = {}) { return this.add(hipGeo(o.top || 0.35), this._m(x, y, z, o.ry, 0, 0, w + (o.over || 0) * 2, h, d + (o.over || 0) * 2), hex, o.mask || 0, 0); }
  // a tube between two points
  tube(ax, ay, az, bx, by, bz, r, hex, o = {}) {
    const dx = bx - ax, dy = by - ay, dz = bz - az, L = Math.hypot(dx, dy, dz) || 1e-3;
    Q.setFromUnitVectors(V.set(0, 1, 0), S.set(dx / L, dy / L, dz / L)); M4.compose(V.set((ax + bx) / 2, (ay + by) / 2, (az + bz) / 2), Q, S.set(r, L, r));
    return this.add(cylGeo(o.seg || 5, 1), this.base.clone().multiply(M4), hex, o.mask || 0, 0);
  }
  // a flat quad from four points (any winding, faces up when given counter-clockwise seen from above with z down)
  quad(a, b, c, d, hex, mask = 0, faceUp = false) {
    const g = new THREE.BufferGeometry(); let p = new Float32Array([...a, ...b, ...c, ...d]);
    const u = new THREE.Vector3(b[0] - a[0], b[1] - a[1], b[2] - a[2]), v = new THREE.Vector3(d[0] - a[0], d[1] - a[1], d[2] - a[2]), nn = u.cross(v).normalize();
    if (faceUp && nn.y < 0) { nn.negate(); p = new Float32Array([...a, ...d, ...c, ...b]); }
    g.setAttribute('position', new THREE.BufferAttribute(p, 3)); g.setAttribute('normal', new THREE.BufferAttribute(new Float32Array([nn.x, nn.y, nn.z, nn.x, nn.y, nn.z, nn.x, nn.y, nn.z, nn.x, nn.y, nn.z]), 3)); g.setIndex([0, 1, 2, 0, 2, 3]);
    return this.add(g, M4.identity().clone(), hex, mask, 0);
  }
  // draped ribbon along a polyline [[x,z],...]: width w, lifted lift metres over ground(x,z), samples every `step` m. o.hex2 = second colour (centre stripe fraction o.mix)
  ribbon(pts, w, hex, lift, ground, o = {}) {
    const step = o.step || 4, [r, g, b] = lin(hex), off = o.offset || 0, n0 = this.n;
    const pl = []; for (let i = 0; i < pts.length - 1; i++) { const a = pts[i], c = pts[i + 1], L = Math.hypot(c[0] - a[0], c[1] - a[1]), k = Math.max(1, Math.ceil(L / step)); for (let j = 0; j < k; j++) pl.push([a[0] + (c[0] - a[0]) * j / k, a[1] + (c[1] - a[1]) * j / k]); }
    pl.push(pts[pts.length - 1]);
    let prev = null;
    for (let i = 0; i < pl.length; i++) {
      const a = pl[Math.max(0, i - 1)], c = pl[Math.min(pl.length - 1, i + 1)]; let tx = c[0] - a[0], tz = c[1] - a[1]; const L = Math.hypot(tx, tz) || 1; tx /= L; tz /= L;
      const nx = -tz, nz = tx, hw = (o.taper ? w * o.taper(i / (pl.length - 1)) : w) / 2;
      const ox = pl[i][0] + nx * off, oz = pl[i][1] + nz * off;
      for (const s of [-1, 1]) { const x = ox + nx * hw * s, z = oz + nz * hw * s; this.pos.push(x, ground(x, z) + lift, z); this.nor.push(0, 1, 0); this.col.push(r, g, b); this.msk.push(o.mask || 0); }
      this.n += 2;
      if (prev !== null) { const a0 = prev, a1 = prev + 1, b0 = this.n - 2, b1 = this.n - 1; this.idx.push(a0, a1, b0, a1, b1, b0); }
      prev = this.n - 2;
    }
    return this;
  }
  // polygon [[x,z],...] draped on the ground (triangulated, subdivided to maxEdge metres); holes not supported
  poly(pts, hex, lift, ground, o = {}) {
    const maxEdge = o.maxEdge || 20, [r, g, b] = lin(hex), v2 = pts.map(p => new THREE.Vector2(p[0], p[1]));
    const tri = ShapeUtils.triangulateShape(v2, []);
    const emit = (a, b2, c, depth) => {
      const e = Math.max(Math.hypot(a[0] - b2[0], a[1] - b2[1]), Math.hypot(b2[0] - c[0], b2[1] - c[1]), Math.hypot(c[0] - a[0], c[1] - a[1]));
      if (e > maxEdge && depth < 7) { const ab = mid(a, b2), bc = mid(b2, c), ca = mid(c, a); emit(a, ab, ca, depth + 1); emit(ab, b2, bc, depth + 1); emit(ca, bc, c, depth + 1); emit(ab, bc, ca, depth + 1); return; }
      for (const q of [a, b2, c]) { const y = ground(q[0], q[1]) + lift; this.pos.push(q[0], y, q[1]); this.nor.push(0, 1, 0); const k = o.shade ? o.shade(q[0], q[1]) : 1; this.col.push(r * k, g * k, b * k); this.msk.push(0); }
      const i0 = this.n; this.n += 3; if (cross(a, b2, c) < 0) this.idx.push(i0, i0 + 1, i0 + 2); else this.idx.push(i0, i0 + 2, i0 + 1);
    };
    for (const t of tri) emit(pts[t[0]], pts[t[1]], pts[t[2]], 0);
    return this;
  }
  build({ shadow = true, decal = false, material = null } = {}) {
    const g = new THREE.BufferGeometry();
    g.setAttribute('position', new THREE.Float32BufferAttribute(this.pos, 3)); g.setAttribute('normal', new THREE.Float32BufferAttribute(this.nor, 3));
    g.setAttribute('color', new THREE.Float32BufferAttribute(this.col, 3)); g.setAttribute('aMask', new THREE.Float32BufferAttribute(this.msk, 1)); g.setIndex(this.n > 65535 ? new THREE.Uint32BufferAttribute(this.idx, 1) : new THREE.Uint16BufferAttribute(this.idx, 1));
    g.computeBoundingSphere(); g.computeBoundingBox();
    const m = new THREE.Mesh(g, material || (decal ? decalMat() : kitMat())); m.castShadow = shadow && !decal; m.receiveShadow = true; m.matrixAutoUpdate = false; return m;
  }
}
const mid = (a, b) => [(a[0] + b[0]) / 2, (a[1] + b[1]) / 2], cross = (a, b, c) => (b[0] - a[0]) * (c[1] - a[1]) - (b[1] - a[1]) * (c[0] - a[0]);

// unit shapes (cached): box 1x1x1 centred, cylinder / cone / sphere radius 1 height 1 centred, gable footprint 1x1 height 1 bottom y=0
const BOX = new THREE.BoxGeometry(1, 1, 1), _cyl = new Map(), _cone = new Map(), _sph = new Map();
function cylGeo(seg, rTopRatio) { const k = seg + '_' + rTopRatio.toFixed(3); if (!_cyl.has(k)) _cyl.set(k, new THREE.CylinderGeometry(rTopRatio, 1, 1, seg, 1)); return _cyl.get(k); }
function coneGeo(seg) { if (!_cone.has(seg)) _cone.set(seg, new THREE.ConeGeometry(1, 1, seg, 1)); return _cone.get(seg); }
function sphereGeo(seg) { if (!_sph.has(seg)) _sph.set(seg, new THREE.SphereGeometry(1, seg, Math.max(4, seg * 3 >> 2))); return _sph.get(seg); }
let GABLE = null, HIP = new Map();
function raw(tris) {   // tris: array of [ax,ay,az,bx,by,bz,cx,cy,cz]; flat normals
  const p = [], n = [];
  for (const t of tris) { const a = new THREE.Vector3(t[0], t[1], t[2]), b = new THREE.Vector3(t[3], t[4], t[5]), c = new THREE.Vector3(t[6], t[7], t[8]); const nn = b.clone().sub(a).cross(c.clone().sub(a)).normalize(); p.push(...t); for (let i = 0; i < 3; i++) n.push(nn.x, nn.y, nn.z); }
  const g = new THREE.BufferGeometry(); g.setAttribute('position', new THREE.Float32BufferAttribute(p, 3)); g.setAttribute('normal', new THREE.Float32BufferAttribute(n, 3)); return g;
}
function gableGeo() {
  if (GABLE) return GABLE; const a = 0.5, T = [];
  const q = (p0, p1, p2, p3) => { T.push([...p0, ...p1, ...p2], [...p0, ...p2, ...p3]); };
  q([-a, 0, -a], [-a, 0, a], [0, 1, a], [0, 1, -a]);       // west slope (normal up-left)
  q([a, 0, a], [a, 0, -a], [0, 1, -a], [0, 1, a]);         // east slope
  T.push([-a, 0, a, a, 0, a, 0, 1, a], [a, 0, -a, -a, 0, -a, 0, 1, -a]);   // gable ends
  q([-a, 0, a], [-a, 0, -a], [a, 0, -a], [a, 0, a]);       // underside
  return (GABLE = raw(T));
}
function hipGeo(top) {
  const k = top.toFixed(2); if (HIP.has(k)) return HIP.get(k); const a = 0.5, t = top * 0.5, T = [];
  const c = [[-a, 0, -a], [a, 0, -a], [a, 0, a], [-a, 0, a]], u = [[-t, 1, -t * 0.4], [t, 1, -t * 0.4], [t, 1, t * 0.4], [-t, 1, t * 0.4]];
  for (let i = 0; i < 4; i++) { const j = (i + 1) % 4; T.push([...c[i], ...c[j], ...u[j]], [...c[i], ...u[j], ...u[i]]); }
  T.push([...u[0], ...u[1], ...u[2]], [...u[0], ...u[2], ...u[3]]);
  T.push([...c[0], ...c[3], ...c[2]], [...c[0], ...c[2], ...c[1]]);
  const g = raw(T); HIP.set(k, g); return g;
}

// ---- small helpers shared by the area builders ----
export function rng(seed) { let s = seed >>> 0 || 1; return () => { s = Math.imul(s ^ (s >>> 15), 2246822507); s = Math.imul(s ^ (s >>> 13), 3266489909); s ^= s >>> 16; return (s >>> 0) / 4294967296; }; }
const _tex = new Map();
// a lettered sign board: returns a Mesh (a thin box with the text on both faces). w, h in metres.
export function signMesh(text, w, h, { bg = '#213e39', fg = '#f7e9c4', font = 'Fraunces, Georgia, serif', weight = 600, lines = null } = {}) {
  const key = [text, w, h, bg, fg, lines].join('|');
  let tex = _tex.get(key);
  if (!tex && typeof document !== 'undefined') {
    const cv = document.createElement('canvas'); const pw = 512, ph = Math.max(64, Math.round(512 * h / w)); cv.width = pw; cv.height = ph; const c = cv.getContext('2d');
    c.fillStyle = bg; c.fillRect(0, 0, pw, ph); c.strokeStyle = fg; c.globalAlpha = 0.5; c.lineWidth = 4; c.strokeRect(8, 8, pw - 16, ph - 16); c.globalAlpha = 1;
    c.fillStyle = fg; c.textAlign = 'center'; c.textBaseline = 'middle';
    const L = lines || [text]; const fs = Math.min(ph / (L.length + 0.7), pw / Math.max(6, Math.max(...L.map(s => s.length)) * 0.62));
    c.font = `${weight} ${fs}px ${font}`; L.forEach((s, i) => c.fillText(s, pw / 2, ph * (i + 1) / (L.length + 1) + 2));
    tex = new THREE.CanvasTexture(cv); tex.colorSpace = THREE.SRGBColorSpace; tex.anisotropy = 4; _tex.set(key, tex);
  }
  const face = new THREE.MeshLambertMaterial({ map: tex || null, color: tex ? 0xffffff : new THREE.Color(bg), emissive: 0x111111 });
  const back = new THREE.MeshLambertMaterial({ color: new THREE.Color(bg) });
  const g = new THREE.BoxGeometry(w, h, 0.12), m = new THREE.Mesh(g, [back, back, back, back, face, face]);   // +z and -z faces lettered
  m.castShadow = false; return m;
}

// One texture + one mesh for many lettered boards: atlas.add(text, w, h, x, y, z, yaw, opts) queues a board (thin bg-coloured slab is drawn by the caller's Batch; the atlas draws the
// two lettered faces); build() returns a single Mesh (or null when empty). Board faces look along local +z / -z of yaw (three.js rotation.y).
export class SignAtlas {
  constructor() { this.items = []; this.CW = 512; this.CH = 128; this.COLS = 4; }
  add(text, w, h, x, y, z, yaw = 0, o = {}) { this.items.push({ text, w, h, x, y, z, yaw, o }); return this; }
  build() {
    const n = this.items.length; if (!n || typeof document === 'undefined') return null;
    const { CW, CH, COLS } = this, rows = Math.ceil(n / COLS), cv = document.createElement('canvas'); cv.width = CW * COLS; cv.height = Math.min(4096, CH * rows); const c = cv.getContext('2d');
    const pos = [], uv = [], idx = [], nor = [], col = [];
    this.items.forEach((s, i) => {
      const cx = (i % COLS) * CW, cy = Math.floor(i / COLS) * CH, o = s.o, bg = o.bg || '#213e39', fg = o.fg || '#f7e9c4', L = o.lines || [s.text], a = s.w / s.h, k = Math.min(1, (CW / CH) / a);
      c.save(); c.beginPath(); c.rect(cx, cy, CW, CH); c.clip(); c.fillStyle = bg; c.fillRect(cx, cy, CW, CH); c.translate(cx + CW / 2, cy + CH / 2); c.scale(k, 1);
      c.strokeStyle = fg; c.globalAlpha = 0.5; c.lineWidth = 5; c.strokeRect(-CW / 2 / k + 10, -CH / 2 + 8, CW / k - 20, CH - 16); c.globalAlpha = 1; c.fillStyle = fg; c.textAlign = 'center'; c.textBaseline = 'middle';
      const fs = Math.min(CH / (L.length + 0.6), (CW / k - 40) / Math.max(5, Math.max(...L.map(t => t.length)) * 0.6)); c.font = `${o.weight || 600} ${fs}px ${o.font || 'Fraunces, Georgia, serif'}`;
      L.forEach((t, j) => c.fillText(t, 0, (j - (L.length - 1) / 2) * fs * 1.12 + 2)); c.restore();
      const u0 = cx / cv.width, u1 = (cx + CW) / cv.width, v1 = 1 - cy / cv.height, v0 = 1 - (cy + CH) / cv.height, sn = Math.sin(s.yaw), cs = Math.cos(s.yaw), hw = s.w / 2, hh = s.h / 2;
      const P = (lx, ly, lz) => [s.x + lx * cs + lz * sn, s.y + ly, s.z - lx * sn + lz * cs], base = pos.length / 3;
      for (const side of [1, -1]) {   // front (+z) and back (-z) faces; the back is mirrored in local x so the lettering reads correctly from behind
        const z = 0.065 * side, xs = side;
        for (const [lx, ly, u, v] of [[-hw * xs, -hh, u0, v0], [hw * xs, -hh, u1, v0], [hw * xs, hh, u1, v1], [-hw * xs, hh, u0, v1]]) { pos.push(...P(lx, ly, z)); uv.push(u, v); nor.push(sn * side, 0, cs * side); }
      }
      const b = base; idx.push(b, b + 1, b + 2, b, b + 2, b + 3, b + 4, b + 5, b + 6, b + 4, b + 6, b + 7);
    });
    const g = new THREE.BufferGeometry(); g.setAttribute('position', new THREE.Float32BufferAttribute(pos, 3)); g.setAttribute('uv', new THREE.Float32BufferAttribute(uv, 2)); g.setAttribute('normal', new THREE.Float32BufferAttribute(nor, 3)); g.setIndex(idx); g.computeBoundingSphere();
    const tex = new THREE.CanvasTexture(cv); tex.colorSpace = THREE.SRGBColorSpace; tex.anisotropy = 4; tex.generateMipmaps = true;
    const m = new THREE.Mesh(g, new THREE.MeshLambertMaterial({ map: tex, emissive: 0x151515, side: THREE.FrontSide })); m.userData.dispose = () => { tex.dispose(); m.material.dispose(); }; return m;
  }
}
