// Three Parks Loop (game/interact/loop.gd): Unity Park -> Falls Park -> Cleveland Park along the Swamp Rabbit Trail. The route is baked by tools/bake_loop.py
// (same A* over world.json trail lines as the game). R toggles a dashed route line on the ground and the HUD line (next park, distance, ETA by mode).
// Checkpoints (12 m) pay 50 Rabbit Bucks each, in order; after Cleveland Park the loop restarts. Trail signs at junctions name the next park and distance.
import * as THREE from 'three';
import { trailSignGeom } from '../kit.js';
import { kitMaterial } from '../materials.js';
import DATA from './data/loop_route.json' with { type: 'json' };

export const LOOP = { CP_R: 12, BUCKS: 50, MI: 1609.34, SIGN_GAP: 200, PARKS: ['Unity Park', 'Falls Park', 'Cleveland Park'], SPEEDS: { walk: 4.2, bike: 9.5, skates: 8, jetpack: 14 } };

export class Loop {
  constructor(ix) {
    this.ix = ix; this.route = []; this.cum = []; this.cp = DATA.cp; this.next = 0; this.paid = []; this.shown = false; this.line = null; this.signs = []; this.built = false;
    let s = 0; const r = DATA.route;
    for (let i = 0; i < r.length; i++) { if (i) s += Math.hypot(r[i][0] - r[i - 1][0], r[i][1] - r[i - 1][1]); this.cum.push(s); }
    this.total = s; this.hud = ''; this.t = 0; this.near = 0;
  }
  build(hf) {
    if (this.built) return; this.built = true;
    this.route = DATA.route.map(([x, z]) => new THREE.Vector3(x, hf.at(x, z) + 0.27, z));
    this.buildLine(hf); this.buildSigns(hf);
  }
  at(s) {
    const c = this.cum; if (s <= 0) return this.route[0]; if (s >= this.total) return this.route[this.route.length - 1];
    let lo = 0, hi = c.length - 1; while (hi - lo > 1) { const m = (lo + hi) >> 1; if (c[m] <= s) lo = m; else hi = m; }
    return this.route[lo].clone().lerp(this.route[hi], (s - c[lo]) / Math.max(c[hi] - c[lo], 0.01));
  }
  // dashes 3 m long every 7 m, 0.3 m wide, just above the trail ribbon
  buildLine(hf) {
    const pos = [];
    for (let s = 0; s < this.total; s += 7) {
      const a = this.at(s), b = this.at(Math.min(s + 3, this.total)), dx = b.x - a.x, dz = b.z - a.z, l = Math.hypot(dx, dz) || 1, sx = -dz / l * 0.15, sz = dx / l * 0.15;
      const A = [a.x - sx, hf.at(a.x - sx, a.z - sz) + 0.3, a.z - sz], Bq = [b.x - sx, hf.at(b.x - sx, b.z - sz) + 0.3, b.z - sz], C = [b.x + sx, hf.at(b.x + sx, b.z + sz) + 0.3, b.z + sz], D = [a.x + sx, hf.at(a.x + sx, a.z + sz) + 0.3, a.z + sz];
      pos.push(...A, ...Bq, ...C, ...A, ...C, ...D);
    }
    const g = new THREE.BufferGeometry(); g.setAttribute('position', new THREE.Float32BufferAttribute(pos, 3)); g.computeBoundingSphere();
    const m = new THREE.MeshBasicMaterial({ color: 0xfff2cc, transparent: true, opacity: 0.6, side: THREE.DoubleSide, depthWrite: false, polygonOffset: true, polygonOffsetFactor: -2, polygonOffsetUnits: -2 });
    this.line = new THREE.Mesh(g, m); this.line.visible = this.shown; this.line.frustumCulled = false; this.line.renderOrder = 3; this.ix.scene.add(this.line);
  }
  signText(i) {
    let k = 0; while (k < this.cp.length - 1 && this.cp[k] <= i) k++;
    if (this.cp[k] <= i) k = 0;
    return [`Three Parks Loop\n${LOOP.PARKS[k]}  ${(Math.abs(this.cum[this.cp[k]] - this.cum[i]) / LOOP.MI).toFixed(1)} mi ahead`, k];
  }
  buildSigns(hf) {
    let last = -1e9; const atCp = new Set(this.cp), J = new Set(DATA.junctions), geo = trailSignGeom(), mat = kitMaterial(), root = new THREE.Group(); this.signRoot = root;
    for (let i = 0; i < this.route.length; i++) {
      if (!(J.has(i) || atCp.has(i)) || (this.cum[i] - last < LOOP.SIGN_GAP && !atCp.has(i))) continue;
      last = this.cum[i];
      const a = this.route[Math.max(i - 1, 0)], b = this.route[Math.min(i + 1, this.route.length - 1)], dx = b.x - a.x, dz = b.z - a.z, l = Math.hypot(dx, dz) || 1, ux = dx / l, uz = dz / l;
      const x = this.route[i].x - ux * 4 - uz * 3, z = this.route[i].z - uz * 4 + ux * 3, [text] = this.signText(i);
      const sg = new THREE.Group(); sg.position.set(x, hf.at(x, z), z);
      sg.rotation.y = Math.atan2(ux, uz) + Math.PI;   // face plane toward the walker coming up the route
      sg.add(new THREE.Mesh(geo, mat));
      const face = new THREE.Mesh(new THREE.PlaneGeometry(0.86, 0.46), new THREE.MeshBasicMaterial({ map: textTexture(text), fog: true })); face.position.set(0, 1.65, 0.035); sg.add(face);
      const back = face.clone(); back.rotation.y = Math.PI; back.position.z = -0.035; sg.add(back);
      sg.userData.text = text; sg.userData.at = i; root.add(sg); this.signs.push(sg);
    }
    root.visible = false; this.ix.scene.add(root);
  }
  nearest(x, z) {
    let best = 0, bd = 1e18; for (let i = 0; i < this.route.length; i++) { const d = (this.route[i].x - x) ** 2 + (this.route[i].z - z) ** 2; if (d < bd) { bd = d; best = i; } }
    return best;
  }
  toggle() { this.shown = !this.shown; if (this.line) this.line.visible = this.shown; this.ix.ui.toast(`Three Parks Loop route ${this.shown ? 'on' : 'off'} (R)`, 2.2); }
  // per frame; p = player. Returns the HUD text ('' when hidden)
  update(dt, p, mode) {
    if (!this.built) return '';
    this.t += dt;
    const cp = this.route[this.cp[this.next]];
    if (Math.hypot(p.pos.x - cp.x, p.pos.z - cp.z) < LOOP.CP_R && Math.abs(p.pos.y - cp.y) < 15) {
      const done = this.next === LOOP.PARKS.length - 1, j = this.ix.journal;
      this.paid.push([this.next, LOOP.BUCKS]); this.ix.award(LOOP.BUCKS); j.mem.checkpoints++; if (done) j.mem.loops++; j.commit();
      this.ix.ui.toast(done ? `Three Parks Loop complete at ${LOOP.PARKS[this.next]}! +${LOOP.BUCKS} Rabbit Bucks` : `Three Parks Loop: ${LOOP.PARKS[this.next]} checkpoint +${LOOP.BUCKS} Rabbit Bucks`, 4);
      this.next = done ? 0 : this.next + 1;
    }
    if (this.t > 0.25 || this.hud === undefined) {
      this.t = 0; this.near = this.nearest(p.pos.x, p.pos.z);
      const rp = this.route[this.near], off = Math.hypot(rp.x - p.pos.x, rp.z - p.pos.z);
      if (this.signRoot) { this.signRoot.visible = this.shown || off < 400; for (const s of this.signs) s.visible = Math.hypot(s.position.x - p.pos.x, s.position.z - p.pos.z) < 220; }
      if (!this.shown && off > 30) this.hud = '';
      else {
        const d = Math.abs(this.cum[this.cp[this.next]] - this.cum[this.near]) + off, mins = m => Math.ceil(d / LOOP.SPEEDS[m] / 60);
        this.hud = `Three Parks Loop: ${LOOP.PARKS[this.next]} ${(d / LOOP.MI).toFixed(1)} mi  |  walk ${mins('walk')} min  bike ${mins('bike')} min  skates ${mins('skates')} min${this.shown ? '' : '  (R: route)'}`;
      }
    }
    return this.hud;
  }
}

function textTexture(text) {
  if (typeof document === 'undefined') return null;
  const c = document.createElement('canvas'); c.width = 512; c.height = 272; const g = c.getContext('2d');
  g.fillStyle = '#3f7f6a'; g.fillRect(0, 0, 512, 272); g.fillStyle = '#f7efdc'; g.textAlign = 'center';
  const [a, b] = text.split('\n'); g.font = '600 34px system-ui,sans-serif'; g.fillText(a.toUpperCase(), 256, 100); g.font = '600 46px Georgia,serif'; g.fillText(b, 256, 180, 480);
  const t = new THREE.CanvasTexture(c); t.colorSpace = THREE.SRGBColorSpace; t.anisotropy = 4; return t;
}
