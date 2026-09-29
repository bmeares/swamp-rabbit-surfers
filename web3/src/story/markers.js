// World markers for the story layer, all cheap: one InstancedMesh of restaurant poles (game/content/content.gd _markers), a pool of name labels for the nearest food spots,
// historic-marker plaques at the lore spots (one InstancedMesh, placed on clear ground when the tile is near), quest beacons (a pool of light columns over the current
// goals), the fly_through ring InstancedMesh, and the nine bronze mice of Mice on Main (one merged InstancedMesh).
import * as THREE from 'three';
import { mergeGeometries } from 'three/addons/utils/BufferGeometryUtils.js';
import { RING_R } from './quests.js';

const labelTex = new Map();
export function labelSprite(text, tone) {
  let t = labelTex.get(text + tone);
  if (!t) {
    const c = document.createElement('canvas'); c.width = 512; c.height = 72; const g = c.getContext('2d');
    g.font = '600 30px "Source Sans 3", system-ui, sans-serif'; const w = Math.min(496, g.measureText(text).width + 44);
    g.fillStyle = 'rgba(46,28,18,.86)'; g.beginPath(); g.roundRect(256 - w / 2, 8, w, 54, 27); g.fill();
    g.strokeStyle = tone === 'gold' ? 'rgba(255,222,163,.85)' : 'rgba(224,173,107,.55)'; g.lineWidth = 2; g.stroke();
    g.fillStyle = tone === 'gold' ? '#ffdea3' : '#f7ebd4'; g.textAlign = 'center'; g.textBaseline = 'middle'; g.fillText(text, 256, 36, 470);
    t = new THREE.CanvasTexture(c); t.colorSpace = THREE.SRGBColorSpace; if (labelTex.size > 90) { const k = labelTex.keys().next().value; labelTex.get(k).dispose(); labelTex.delete(k); } labelTex.set(text + tone, t);
  }
  return t;
}
export function makeSprite() {
  const s = new THREE.Sprite(new THREE.SpriteMaterial({ transparent: true, depthWrite: false, depthTest: false, fog: false, opacity: 0 }));
  s.scale.set(6.4, 0.9, 1); s.renderOrder = 20; s.visible = false; s.frustumCulled = false; return s;
}
const DRY = [[0, 0], [2.5, 0], [-2.5, 0], [0, 2.5], [0, -2.5], [1.8, 1.8], [-1.8, 1.8], [1.8, -1.8], [-1.8, -1.8], [4.5, 0], [-4.5, 0], [0, 4.5], [0, -4.5]];
const _yaw = new THREE.Vector3(0, 1, 0), _m = new THREE.Matrix4(), _q = new THREE.Quaternion(), _s = new THREE.Vector3(1, 1, 1), _p = new THREE.Vector3(), _up = new THREE.Vector3(0, 0, 1);

export class Markers {
  constructor(S) {
    this.S = S; const scene = S.scene, D = S.data; this.t = 0; this.labelT = 0; this.lore = []; this.loreN = 0; this.beacons = []; this.ringsN = 0; this._ringsDirty = true;
    this.group = new THREE.Group(); this.group.name = 'story'; scene.add(this.group);
    // restaurant poles: red post with a ball on top, one instanced draw
    const pole = new THREE.CylinderGeometry(0.07, 0.07, 3.2, 6); pole.translate(0, 1.6, 0); const ball = new THREE.SphereGeometry(0.2, 8, 6); ball.translate(0, 3.35, 0);
    const pg = mergeGeometries([pole, ball]);
    this.poles = new THREE.InstancedMesh(pg, new THREE.MeshLambertMaterial({ color: 0xc8553d }), Math.max(1, D.restaurants.length)); this.poles.frustumCulled = false;
    D.restaurants.forEach((r, i) => { _m.makeTranslation(r.x, S.hf.at(r.x, r.z), r.z); this.poles.setMatrixAt(i, _m); }); this.poles.count = D.restaurants.length; this.poles.instanceMatrix.needsUpdate = true; this.group.add(this.poles);
    // labels: nearest food spots within 24 m
    this.labels = []; for (let i = 0; i < 6; i++) { const s = makeSprite(); this.group.add(s); this.labels.push(s); }
    // lore plaques
    const post = new THREE.CylinderGeometry(0.06, 0.07, 1.25, 6); post.translate(0, 0.62, 0);
    const board = new THREE.BoxGeometry(0.62, 0.42, 0.05); board.rotateX(-0.5); board.translate(0, 1.32, 0.04);
    const cap = new THREE.BoxGeometry(0.66, 0.05, 0.08); cap.translate(0, 1.54, 0.0);
    this.plaqueMat = new THREE.MeshStandardMaterial({ color: 0x9a7440, metalness: 0.55, roughness: 0.42 });
    this.plaques = new THREE.InstancedMesh(mergeGeometries([post, board, cap]), this.plaqueMat, Math.max(1, S.lore.spots.length)); this.plaques.count = 0; this.plaques.frustumCulled = false; this.group.add(this.plaques);
    this.loreState = S.lore.spots.map(() => ({ done: false }));
    // quest beacons
    const colG = new THREE.CylinderGeometry(0.7, 0.7, 260, 14, 1, true); colG.translate(0, 130, 0);
    const mat = new THREE.MeshBasicMaterial({ color: 0xffd27a, transparent: true, opacity: 0.3, depthWrite: false, depthTest: false, side: THREE.DoubleSide, blending: THREE.AdditiveBlending, fog: false });
    const discG = new THREE.RingGeometry(1.4, 2.1, 28); discG.rotateX(-Math.PI / 2); const dmat = new THREE.MeshBasicMaterial({ color: 0xffd27a, transparent: true, opacity: 0.7, depthWrite: false, depthTest: false, side: THREE.DoubleSide, fog: false });
    for (let i = 0; i < 4; i++) { const g = new THREE.Group(); const c1 = new THREE.Mesh(colG, mat), c2 = new THREE.Mesh(discG, dmat); c1.renderOrder = c2.renderOrder = 14; c1.frustumCulled = c2.frustumCulled = false; g.add(c1, c2); g.visible = false; this.group.add(g); this.beacons.push({ g, s: makeSprite() }); this.group.add(this.beacons[i].s); }
    // quest rings
    const tg = new THREE.TorusGeometry(RING_R - 0.3, 0.32, 8, 32);
    this.rings = new THREE.InstancedMesh(tg, new THREE.MeshStandardMaterial({ color: 0xdfa63d, emissive: 0xdfa63d, emissiveIntensity: 0.9 }), 40); this.rings.count = 0; this.rings.frustumCulled = false; this.group.add(this.rings);
    this.buildMice();
  }
  ringsDirty() { this._ringsDirty = true; }
  // photo mode / the wardrobe: the labels, beacons and rings are HUD, not scenery, so they stay out of a postcard
  hideUI(on) {
    const list = [...this.labels, ...this.beacons.flatMap(b => [b.g, b.s]), this.rings]; if (on === !!this._hid) return; this._hid = on;
    if (on) { this._vis = list.map(o => o.visible); for (const o of list) o.visible = false; } else list.forEach((o, i) => { o.visible = this._vis ? this._vis[i] : o.visible; });
  }
  // ---- mice on main
  buildMice() {
    const mg = this.S.minigames; this.mice = null; if (!mg || !mg.mice.length) return;
    const body = new THREE.SphereGeometry(0.17, 8, 6); body.scale(1, 0.7, 1.3);
    const head = new THREE.SphereGeometry(0.1, 8, 6); head.translate(0, 0.08, -0.16);
    const e1 = new THREE.SphereGeometry(0.05, 6, 4); e1.scale(1, 1, 0.4); e1.translate(-0.07, 0.19, -0.13); const e2 = e1.clone(); e2.translate(0.14, 0, 0);
    const tail = new THREE.CylinderGeometry(0.01, 0.015, 0.36, 4); tail.rotateX(Math.PI / 2 + 0.4); tail.translate(0, 0, 0.28);
    const geo = mergeGeometries([body, head, e1, e2, tail]); geo.scale(1.5, 1.5, 1.5);
    this.mice = new THREE.InstancedMesh(geo, new THREE.MeshStandardMaterial({ color: 0x8b6540, metalness: 0.72, roughness: 0.34 }), mg.mice.length); this.mice.frustumCulled = false;
    mg.mice.forEach((m, i) => { const y = this.S.hf.at(m.x, m.z); _q.setFromAxisAngle(_yaw, i * 1.18); _p.set(m.x, y + 0.28, m.z); _m.compose(_p, _q, _s); this.mice.setMatrixAt(i, _m); });
    this.mice.instanceMatrix.needsUpdate = true; this.group.add(this.mice);
  }
  // the mice sit on the drawn surface (sidewalk slabs are a hair above the terrain): re-seat the ones near the rider once their tile exists
  liftMice(px, pz) {
    const mg = this.S.minigames; if (!this.mice || !mg.mice.length) return; let dirty = false;
    mg.mice.forEach((m, i) => {
      if (m.seated || Math.hypot(m.x - px, m.z - pz) > 220 || !this.S.world.tiles.has(Math.floor(m.x / 256) + '_' + Math.floor(m.z / 256))) return;
      const t = this.S.hf.at(m.x, m.z), y = this.S.world.groundAt(m.x, m.z, t + 3); m.seated = true; _q.setFromAxisAngle(_yaw, i * 1.18); _p.set(m.x, y + 0.28, m.z); _m.compose(_p, _q, _s); this.mice.setMatrixAt(i, _m); dirty = true;
    });
    if (dirty) this.mice.instanceMatrix.needsUpdate = true;
  }
  // ---- per frame (cheap: everything throttled)
  update(dt, px, pz, py) {
    this.t += dt; this.labelT -= dt;
    if (this.labelT <= 0) { this.labelT = 0.2; this.updateLabels(px, pz, py); this.updateBeacons(px, pz); this.placeLore(px, pz); this.liftMice(px, pz); }
    if (this._ringsDirty) this.syncRings();
    const time = performance.now() / 1000;
    for (const b of this.beacons) if (b.g.visible) { b.g.children[1].scale.setScalar(1 + Math.sin(time * 3) * 0.08); b.g.children[0].material.opacity = 0.26 + Math.sin(time * 2.4) * 0.06; }
  }
  updateLabels(px, pz, py) {
    const S = this.S, near = [];
    for (const r of S.data.restaurants) { const dx = r.x - px; if (dx > 26 || dx < -26) continue; const d = Math.hypot(dx, r.z - pz); if (d < 24) near.push([d, r]); }
    near.sort((a, b) => a[0] - b[0]);
    this.labels.forEach((s, i) => {
      const n = near[i]; if (!n) { s.visible = false; return; }
      const [d, r] = n, text = r.name + (d < 6 ? '  (F: menu)' : ''), tone = d < 6 ? 'gold' : 'cream';
      if (s.userData.k !== text + tone) { s.userData.k = text + tone; s.material.map = labelSprite(text, tone); s.material.needsUpdate = true; }
      s.position.set(r.x, S.world.groundAt(r.x, r.z, py + 1.5) + 3.9, r.z); s.material.opacity = Math.max(0, Math.min(1, (24 - d) / 8)); s.visible = true;
    });
  }
  updateBeacons(px, pz) {
    const S = this.S, goals = S.goals(); let i = 0;
    for (const g of goals) {
      if (i >= this.beacons.length) break; const b = this.beacons[i++]; if (g.ring) continue;
      const y = S.hf.at(g.x, g.z); b.g.position.set(g.x, y, g.z); b.g.visible = true; const dd = Math.hypot(g.x - px, g.z - pz); b.g.scale.set(Math.max(1, Math.min(9, dd / 45)), 1, Math.max(1, Math.min(9, dd / 45)));   // a fat column from afar
      const text = g.label; if (b.s.userData.k !== text) { b.s.userData.k = text; b.s.material.map = labelSprite(text, 'gold'); b.s.material.needsUpdate = true; }
      const d = Math.hypot(g.x - px, g.z - pz); const w = Math.max(6.4, Math.min(120, d * 0.2)); b.s.position.set(g.x, y + 8 + w * 0.6, g.z); b.s.scale.set(w, w * 72 / 512, 1); b.s.material.opacity = d < 25 ? 0.0 : 0.95; b.s.visible = d >= 25;
    }
    for (; i < this.beacons.length; i++) { this.beacons[i].g.visible = false; this.beacons[i].s.visible = false; }
  }
  // no water mesh under the point or within 4.5 m of it (the pool below the falls has ragged edges)
  dry(x, z) { const w = this.S.ix.water; for (const [dx, dz] of DRY) if (w.surfaceAt(x + dx, z + dz)) return false; return true; }
  // lore plaque posts: one beside each spot on clear, dry, flat ground level with the spot itself (a bridge deck stays a bridge deck), once its tile is streamed in
  placeLore(px, pz) {
    const S = this.S, sp = S.lore.spots; let placed = false;
    for (let i = 0; i < sp.length; i++) {
      const st = this.loreState[i]; if (st.done) continue; const s = sp[i]; if (Math.hypot(s.x - px, s.z - pz) > 260) continue;
      const tile = Math.floor(s.x / 256) + '_' + Math.floor(s.z / 256); if (!S.world.tiles.has(tile)) continue;
      const refY = S.world.groundAt(s.x, s.z, 1e3); let best = null;
      for (let ring = 1; ring <= 6 && !best; ring++) for (let k = 0; k < 16 && !best; k++) {
        const rad = 2.5 + ring * 3.5, a = k / 16 * 6.283 + ring * 0.7, x = s.x + Math.cos(a) * rad, z = s.z + Math.sin(a) * rad;
        const g = S.world.groundAt(x, z, refY + 2); if (Math.abs(g - refY) > 1.2) continue;                          // same level as the spot (not the river bed, not a roof)
        if (!this.dry(x, z) || S.world.inside(x, z, g + 1)) continue;
        if (Math.abs(S.world.groundAt(x + 1.2, z, g + 1) - g) > 0.35 || Math.abs(S.world.groundAt(x, z + 1.2, g + 1) - g) > 0.35) continue;
        best = [x, g, z, a];
      }
      st.done = true; if (!best) continue;
      _q.setFromAxisAngle(_yaw, Math.atan2(s.x - best[0], s.z - best[2])); _p.set(best[0], best[1], best[2]); _m.compose(_p, _q, _s);
      this.plaques.setMatrixAt(this.loreN++, _m); st.at = best; placed = true;
    }
    if (placed) { this.plaques.count = this.loreN; this.plaques.instanceMatrix.needsUpdate = true; }
  }
  syncRings() {
    this._ringsDirty = false; const R = this.S.quests.rings; this.rings.count = Math.min(R.length, 40);
    for (let i = 0; i < this.rings.count; i++) {
      const r = R[i], tx = -Math.sin(r.a), tz = Math.cos(r.a); _q.setFromUnitVectors(_up, _p.set(tx, 0, tz)); _p.set(r.x, r.y, r.z); _m.compose(_p, _q, _s); this.rings.setMatrixAt(i, _m);
    }
    this.rings.instanceMatrix.needsUpdate = true;
  }
}
