// Procedural aircraft in the stylised kit, drawn into a Batch (one draw per plane / per merged apron). Local frame: nose towards -z, wheel contact at y = 0, +x right.
// Types: trainer (high-wing, the player's plane), lowwing, twin (twin-prop), jet (light business jet). addPlane(b, type, cols, {gear, prop}) -> {r: footprint radius, len, span}
const GLASS = '#5c7f96', TYRE = '#2b2d31', STEEL = '#4d545c';
export const PLANE_TYPES = {
  trainer: { len: 8.4, span: 10, r: 5.4 }, lowwing: { len: 8.2, span: 11, r: 5.6 }, twin: { len: 9.8, span: 12.5, r: 6.5 }, jet: { len: 13, span: 14.5, r: 7.6 },
};
function wheel(b, x, y, z, r, w = 0.16) { b.cyl(x, y - r, z, r, r, w, TYRE, { seg: 8, rz: Math.PI / 2 }); }
export function addPlane(b, type, cols = {}, o = {}) {
  const body = cols.body || '#f2efe8', stripe = cols.stripe || '#cf5548', accent = cols.accent || '#2e7f8c', gear = o.gear !== false;
  const info = PLANE_TYPES[type];
  if (type === 'trainer') {
    b.ell(0, 1.25, 0.2, 0.62, 0.6, 2.7, body); b.ell(0, 1.2, -2.45, 0.5, 0.5, 0.42, stripe);
    b.ell(0, 1.62, -0.05, 0.5, 0.4, 0.95, GLASS, { grad: 0.2 });
    b.box(0, 1.9, -0.4, 10, 0.12, 1.5, body); for (const s of [-1, 1]) { b.box(s * 3.9, 1.9, 0.02, 2.3, 0.14, 0.62, stripe); b.tube(s * 1.35, 1.2, -0.4, s * 2.3, 1.9, -0.4, 0.04, STEEL); }
    b.box(0, 1.42, 3.85, 3.4, 0.1, 0.95, body); b.box(0, 1.4, 3.9, 0.1, 1.35, 1.0, stripe); b.box(0, 1.3, 3.2, 0.1, 0.2, 1.6, stripe);
    if (gear) { for (const s of [-1, 1]) { b.tube(s * 0.85, 1.1, -0.55, s * 0.95, 0.3, -0.55, 0.04, STEEL); wheel(b, s * 0.95, 0.3, -0.55, 0.28); } b.tube(0, 1.0, 3.5, 0, 0.2, 3.5, 0.035, STEEL); wheel(b, 0, 0.2, 3.5, 0.2, 0.12); }
    prop(b, 1.2, -2.9, 2.0, o);
  } else if (type === 'lowwing') {
    b.ell(0, 1.3, 0.1, 0.6, 0.62, 2.7, body); b.ell(0, 1.28, -2.45, 0.48, 0.5, 0.45, accent); b.ell(0, 1.78, 0.1, 0.5, 0.36, 1.1, GLASS, { grad: 0.2 });
    b.box(0, 1.0, -0.2, 11, 0.13, 1.6, body); for (const s of [-1, 1]) { b.box(s * 4.5, 1.0, 0.05, 2.1, 0.15, 0.7, accent); b.box(s * 5.6, 1.0, 0.1, 0.1, 0.55, 0.5, accent); }
    b.box(0, 1.5, 3.6, 3.6, 0.1, 1.0, body); b.box(0, 1.5, 3.7, 0.1, 1.5, 1.1, accent);
    if (gear) { for (const s of [-1, 1]) { b.tube(s * 1.0, 1.0, -0.4, s * 1.05, 0.28, -0.5, 0.04, STEEL); wheel(b, s * 1.05, 0.28, -0.5, 0.26); } b.tube(0, 1.0, -1.7, 0, 0.2, -1.7, 0.035, STEEL); wheel(b, 0, 0.2, -1.7, 0.2, 0.12); }
    prop(b, 1.28, -2.95, 1.9, o);
  } else if (type === 'twin') {
    b.ell(0, 1.45, 0.2, 0.7, 0.72, 3.2, body); b.ell(0, 1.4, -3.0, 0.5, 0.5, 0.6, accent); b.ell(0, 1.95, -0.7, 0.55, 0.4, 1.1, GLASS, { grad: 0.2 });
    b.box(0, 1.15, -0.1, 12.5, 0.16, 1.9, body); b.box(0, 1.6, 4.3, 4.4, 0.12, 1.1, body); b.box(-1.6, 1.6, 4.4, 0.1, 1.8, 1.1, accent); b.box(1.6, 1.6, 4.4, 0.1, 1.8, 1.1, accent);
    for (const s of [-1, 1]) {
      b.ell(s * 2.9, 1.15, -0.55, 0.42, 0.42, 1.5, stripe); prop(b, 1.15, -2.2, 1.8, o, s * 2.9);
      if (gear) { b.tube(s * 2.9, 1.0, -0.2, s * 2.9, 0.3, -0.2, 0.05, STEEL); wheel(b, s * 2.9, 0.3, -0.2, 0.3, 0.18); }
    }
    if (gear) { b.tube(0, 1.1, -2.0, 0, 0.22, -2.0, 0.04, STEEL); wheel(b, 0, 0.22, -2.0, 0.22, 0.14); }
  } else {   // jet
    b.ell(0, 1.75, 0.3, 0.92, 0.9, 5.6, body); b.ell(0, 1.55, -5.2, 0.45, 0.45, 0.9, body); b.ell(0, 2.0, -3.6, 0.7, 0.4, 1.2, GLASS, { grad: 0.2 });
    b.box(0, 1.0 + 0.55, -0.4, 0.12, 0.12, 0.1, body);
    for (const s of [-1, 1]) { b.box(s * 3.5, 1.35, 0.2, 7, 0.16, 2.0, body, { ry: -s * 0.36 }); b.box(s * 7.1, 1.6, 0.9, 0.1, 0.9, 1.0, accent, { ry: -s * 0.36 }); b.ell(s * 1.5, 2.0, 4.0, 0.42, 0.42, 1.3, stripe); b.box(s * 1.5, 1.6, 3.9, 0.7, 0.16, 1.0, body); }
    b.box(0, 2.0, 5.6, 0.14, 2.9, 1.7, body); b.box(0, 4.85, 5.7, 0.14, 0.12, 0.1, accent); b.box(0, 4.7, 5.9, 4.0, 0.1, 1.0, body);
    b.box(0, 1.75, 0.3, 1.86, 0.08, 9.0, accent, { grad: 0 });   // cheat-line stripe
    if (gear) { for (const s of [-1, 1]) { b.tube(s * 1.1, 1.3, 0.6, s * 1.15, 0.3, 0.6, 0.06, STEEL); wheel(b, s * 1.15, 0.3, 0.6, 0.3, 0.2); } b.tube(0, 1.3, -3.6, 0, 0.25, -3.6, 0.05, STEEL); wheel(b, 0, 0.25, -3.6, 0.25, 0.14); }
  }
  return info;
}
function prop(b, y, z, d, o, x = 0) { if (o.prop === false) return; b.ell(x, y, z + 0.05, 0.15, 0.15, 0.2, '#e9e5da'); if (!o.propBlades) { b.box(x, y - d / 2, z - 0.02, 0.12, d, 0.05, TYRE); } }
// the moving pieces of an animated plane: prop blades (spin about z at the nose) as a small Batch the caller adds to a pivot at (x, y, z)
export function addBlades(b, d) { b.box(0, -d / 2, 0, 0.12, d, 0.05, TYRE); b.box(-d / 2, -0.06, 0, d, 0.12, 0.05, TYRE); }
export const NOSE_Z = { trainer: -2.9, lowwing: -2.95, twin: -2.2, jet: 0 }, NOSE_Y = { trainer: 1.2, lowwing: 1.28, twin: 1.15, jet: 0 };
