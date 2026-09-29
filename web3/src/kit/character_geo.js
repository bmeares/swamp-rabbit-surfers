// Character kit, geometry helpers: smooth lofted shapes (limbs, torso, head, shoes), partial ellipsoid shells (hair, helmets), tubes (straps, ponytails), all as indexed,
// smooth-normal geometry with a vertical shade gradient in the vertex colour. Everything is built in code, cheap, and merged per (part, role) by the consumers.
import * as THREE from 'three';

export const PI2 = Math.PI * 2;
export const lerp = (a, b, t) => a + (b - a) * t;
export const clamp = (x, a = 0, b = 1) => Math.min(b, Math.max(a, x));
export const smooth = (a, b, x) => { const t = clamp((x - a) / (b - a)); return t * t * (3 - 2 * t); };
const _c = new THREE.Color();
export const lin = (hex) => { _c.set(hex); return [_c.r, _c.g, _c.b]; };

// grid of nu x nv vertices; fn(u, v) -> [x, y, z]. wrapU closes the ring (u in [0, 1)). Triangles wind outward when v increases upward and u increases counter-clockwise from +z.
export function grid(nu, nv, fn, wrapU = false, flip = false) {
  const pos = new Float32Array(nu * nv * 3), idx = [];
  for (let j = 0; j < nv; j++) for (let i = 0; i < nu; i++) {
    const p = fn(wrapU ? i / nu : i / Math.max(1, nu - 1), j / Math.max(1, nv - 1)), o = (j * nu + i) * 3;
    pos[o] = p[0]; pos[o + 1] = p[1]; pos[o + 2] = p[2];
  }
  const ni = wrapU ? nu : nu - 1;
  for (let j = 0; j < nv - 1; j++) for (let i = 0; i < ni; i++) {
    const a = j * nu + i, b = j * nu + (i + 1) % nu, c = (j + 1) * nu + i, d = (j + 1) * nu + (i + 1) % nu;
    if (flip) idx.push(a, c, b, b, c, d); else idx.push(a, b, c, b, d, c);
  }
  const g = new THREE.BufferGeometry(); g.setAttribute('position', new THREE.BufferAttribute(pos, 3)); g.setIndex(idx); g.computeVertexNormals();
  return g;
}

// Catmull-Rom style interpolation of a table of rows [key, a, b, c, ...] at key y (rows sorted ascending by key)
export function rows(tab, y) {
  const n = tab.length; if (y <= tab[0][0]) return tab[0].slice(1); if (y >= tab[n - 1][0]) return tab[n - 1].slice(1);
  let i = 0; while (i < n - 2 && y > tab[i + 1][0]) i++;
  const p0 = tab[Math.max(0, i - 1)], p1 = tab[i], p2 = tab[i + 1], p3 = tab[Math.min(n - 1, i + 2)], t = (y - p1[0]) / (p2[0] - p1[0]), t2 = t * t, t3 = t2 * t, out = [];
  for (let k = 1; k < p1.length; k++) out.push(0.5 * ((2 * p1[k]) + (-p0[k] + p2[k]) * t + (2 * p0[k] - 5 * p1[k] + 4 * p2[k] - p3[k]) * t2 + (-p0[k] + 3 * p1[k] - 3 * p2[k] + p3[k]) * t3));
  return out;
}

// Loft along +y through sections {y, rx, rz, cx, cz}; optional hemispherical end caps (height capTop / capBot).
export function loft(secs, o = {}) {
  let S = secs.map(s => ({ cx: 0, cz: 0, ...s })); if (S.length > 1 && S[0].y > S[S.length - 1].y) S.reverse();
  const seg = o.seg || 10, K = o.caps === 2 ? [0.8, 1.0] : [0.55, 0.88, 1.0];
  const cap = (s, d, dir) => K.map((k, i) => { const th = (i + 1) / K.length * Math.PI / 2, r = i === K.length - 1 ? 0 : Math.cos(th); return { ...s, y: s.y + dir * d * Math.sin(th), rx: s.rx * r, rz: s.rz * r }; });
  if (o.capTop) S = S.concat(cap(S[S.length - 1], o.capTop, 1));
  if (o.capBot) S = cap(S[0], o.capBot, -1).reverse().concat(S);
  const n = S.length;
  if (o.arc) return grid(seg + 1, n, (u, v) => { const s = S[Math.round(v * (n - 1))], a = o.arc[0] + (o.arc[1] - o.arc[0]) * u; return [s.cx + s.rx * Math.sin(a), s.y, s.cz + s.rz * Math.cos(a)]; }, false, !!o.flip);   // open half shell (skirt halves that follow the legs)
  return grid(seg, n, (u, v) => { const s = S[Math.round(v * (n - 1))], a = u * PI2 + (o.rot || 0); return [s.cx + s.rx * Math.sin(a), s.y, s.cz + s.rz * Math.cos(a)]; }, true, !!o.flip);
}
// Loft along +z through sections {z, rx (half width), ry (half height), cy}: shoes, visors.
export function loftZ(secs0, o = {}) {
  const seg = o.seg || 8, K = o.caps === 2 ? [0.8, 1.0] : [0.62, 0.9, 1.0], n0 = secs0.length, f = secs0[0], l = secs0[n0 - 1];
  const capF = K.map((k, i) => { const th = (i + 1) / K.length * Math.PI / 2, e = i === K.length - 1; return { ...f, z: f.z - f.rx * 0.9 * Math.sin(th), rx: e ? 0 : f.rx * Math.cos(th), ry: e ? 0 : f.ry * Math.cos(th) }; }).reverse();
  const capL = K.map((k, i) => { const th = (i + 1) / K.length * Math.PI / 2, e = i === K.length - 1; return { ...l, z: l.z + l.rx * 1.0 * Math.sin(th), rx: e ? 0 : l.rx * Math.cos(th), ry: e ? 0 : l.ry * Math.cos(th) }; });
  const secs = capF.concat(secs0, capL), n = secs.length;
  return grid(seg, n, (u, v) => { const s = secs[Math.round(v * (n - 1))], a = u * PI2; return [s.rx * Math.sin(a), s.cy + s.ry * Math.cos(a), s.z]; }, true, true);
}
export function ellipsoid(rx, ry, rz, o = {}) {
  const R = o.rings || 5, seg = o.seg || 8, secs = [];
  for (let k = 0; k <= R; k++) { const th = Math.PI * k / R; secs.push({ y: -Math.cos(th) * ry, rx: Math.sin(th) * rx, rz: Math.sin(th) * rz }); }
  return loft(secs, { seg });
}
// tube along a polyline; radii number or array; flat squashes the ring (rx = r, rz = r * flat) across the local normal
export function tube(path, radii, o = {}) {
  const P = path.map(p => new THREE.Vector3(...p)), n = P.length, seg = o.seg || 5, ref = new THREE.Vector3(...(o.ref || [1, 0, 0])), flat = o.flat || 1;
  const T = P.map((p, i) => P[Math.min(n - 1, i + 1)].clone().sub(P[Math.max(0, i - 1)]).normalize());
  const rr = i => Array.isArray(radii) ? radii[i] : radii;
  return grid(seg, n, (u, v) => {
    const i = Math.round(v * (n - 1)), t = T[i], b = new THREE.Vector3().crossVectors(t, ref); if (b.lengthSq() < 1e-6) b.set(0, 0, 1); b.normalize();
    const nn = new THREE.Vector3().crossVectors(b, t), a = u * PI2, r = rr(i);
    const p = P[i].clone().addScaledVector(b, Math.sin(a) * r).addScaledVector(nn, Math.cos(a) * r * flat); return [p.x, p.y, p.z];
  }, true, !!o.flip);
}
const M4 = new THREE.Matrix4(), Q = new THREE.Quaternion(), E = new THREE.Euler(), V = new THREE.Vector3(), S = new THREE.Vector3();
export function place(g, o = {}) {
  E.set(o.rx || 0, o.ry || 0, o.rz || 0, 'YXZ'); Q.setFromEuler(E);
  M4.compose(V.set(o.x || 0, o.y || 0, o.z || 0), Q, S.set(o.sx ?? o.s ?? 1, o.sy ?? o.s ?? 1, o.sz ?? o.s ?? 1)); g.applyMatrix4(M4); return g;
}
// orient a local +z-out feature at surface point p with outward normal n
export function onSurface(g, p, n, spin = 0) {
  const q = new THREE.Quaternion().setFromUnitVectors(new THREE.Vector3(0, 0, 1), n.clone().normalize());
  if (spin) q.multiply(new THREE.Quaternion().setFromAxisAngle(new THREE.Vector3(0, 0, 1), spin));
  M4.compose(p, q, S.set(1, 1, 1)); g.applyMatrix4(M4); return g;
}
// A tagged part: geometry + semantic role + skeleton part id. `tone` = [bottom, top] shade in the vertex colour (roles > fixed multiply the material colour by it); hex = the fixed colour.
export function mk(geo, role, part, o = {}) {
  const p = geo.attributes.position, n = p.count, c = new Float32Array(n * 3);
  let y0 = 1e9, y1 = -1e9; for (let i = 0; i < n; i++) { y0 = Math.min(y0, p.getY(i)); y1 = Math.max(y1, p.getY(i)); }
  const [t0, t1] = o.tone || [0.84, 1.03], base = role === 'fixed' ? lin(o.hex || '#ffffff') : [1, 1, 1], span = Math.max(1e-4, y1 - y0);
  for (let i = 0; i < n; i++) { const k = lerp(t0, t1, (p.getY(i) - y0) / span) * (o.k || 1); c[i * 3] = base[0] * k; c[i * 3 + 1] = base[1] * k; c[i * 3 + 2] = base[2] * k; }
  geo.setAttribute('color', new THREE.BufferAttribute(c, 3));
  return { geo, role, part, feat: o.feat || 0, tag: o.tag };
}
