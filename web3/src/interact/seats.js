// Sitting (game/interact/sit.gd + content.gd seats / hammock): F on any bench sits; H hangs a hammock between a tree pair 3-6 m apart (or two posts on flat ground).
// The H prompt / touch button shows ONLY next to a valid tree pair (or with a hammock already up to pack it). Seated, after 3 s without input the day runs at 60x
// (caption "SITTING AT FALLS PARK, 6:42 PM"); any key, tap or stick push stands up. A hammock passes one hour immediately.
import * as THREE from 'three';
import { poseSit, poseLie, resetPose } from './rigpose.js';
import { put, settle } from './pl.js';
import HAMMOCK_DATA from './data/hammock_spots.json' with { type: 'json' };

export const SEAT = { R: 1.6, SEAT_Y: 0.5, IDLE_S: 3, RATE: 60, GRACE_S: 0.6, BLEND_S: 1.6, FOV: 64, BACK: 0.05 };
export const HAMMOCK = { R: 15, SHOW_R: 6, MIN: 3, MAX: 6, SPOT_R: 10, DROP_MAX: 1.2 };
const smooth = u => u * u * (3 - 2 * u);
const _v = new THREE.Vector3(), _q = new THREE.Quaternion(), _o = new THREE.Camera();   // a camera object: lookAt() aims -Z at the target (a plain Object3D would aim +Z)

// ---- hammock model: sagging striped cloth, ropes to the trunks (or posts). Local X runs a -> b; origin = lowest cloth point at the middle. ----
export function makeHammock(len, yA = 1.75 - 0.65, yB = 1.75 - 0.65, posts = false) {
  const g = new THREE.Group(), L = len - 0.5, nx = 18, nz = 3, pos = [], col = [], idx = [];
  const cream = new THREE.Color('#ecdcb8'), teal = new THREE.Color('#3f9aa5'), rust = new THREE.Color('#c9503f'), c = new THREE.Color();
  for (let j = 0; j <= nz; j++) for (let i = 0; i <= nx; i++) {
    const u = i / nx * 2 - 1, w = j / nz * 2 - 1, x = u * L / 2, y = 0.75 * u * u + 0.14 * w * w, z = w * 0.48;
    pos.push(x, y + 0.02, z); const stripe = Math.abs(w) > 0.78 ? teal : (Math.abs(u) > 0.9 ? rust : cream); c.copy(stripe); col.push(c.r, c.g, c.b);
  }
  for (let j = 0; j < nz; j++) for (let i = 0; i < nx; i++) { const a = j * (nx + 1) + i, b = a + 1, d = a + nx + 1, e = d + 1; idx.push(a, d, b, b, d, e); }
  const geo = new THREE.BufferGeometry(); geo.setAttribute('position', new THREE.Float32BufferAttribute(pos, 3)); geo.setAttribute('color', new THREE.Float32BufferAttribute(col, 3)); geo.setIndex(idx); geo.computeVertexNormals();
  const cloth = new THREE.Mesh(geo, new THREE.MeshLambertMaterial({ vertexColors: true, side: THREE.DoubleSide })); cloth.castShadow = true; g.add(cloth);
  const rp = [], endY = 0.77;
  for (const s of [-1, 1]) for (const z of [-0.4, 0.4]) rp.push(s * L / 2, endY, z, s * len / 2, s < 0 ? yA : yB, z * 0.2);
  const lg = new THREE.BufferGeometry(); lg.setAttribute('position', new THREE.Float32BufferAttribute(rp, 3));
  g.add(new THREE.LineSegments(lg, new THREE.LineBasicMaterial({ color: 0x5a4632 })));
  if (posts) {
    const pm = new THREE.MeshLambertMaterial({ color: 0x6b4b2e }), pg = new THREE.CylinderGeometry(0.06, 0.08, 1.9, 7);
    for (const s of [-1, 1]) { const m = new THREE.Mesh(pg, pm); m.position.set(s * len / 2, 0.3, 0); m.castShadow = true; g.add(m); }
  }
  g.traverse(o => { o.frustumCulled = false; });
  return g;
}

// bench (or any seat) index: benches come from the tiles' prop0 instances
export class SeatIndex {
  constructor() { this.tiles = new Map(); }
  addTile(key, mat) {
    const n = mat.length / 16, a = new Float32Array(n * 4);
    for (let i = 0; i < n; i++) { const o = i * 16; a[i * 4] = mat[o + 12]; a[i * 4 + 1] = mat[o + 13]; a[i * 4 + 2] = mat[o + 14]; a[i * 4 + 3] = Math.atan2(-mat[o + 2], mat[o]); }   // yaw: local +Z faces (sin a, cos a)
    this.tiles.set(key, a);
  }
  delTile(key) { this.tiles.delete(key); }
  // nearest seat within r: {x,y,z,yaw} | null
  nearest(x, z, r, y = null) {
    let best = null, bd = r * r;
    for (const a of this.tiles.values()) for (let i = 0; i < a.length; i += 4) {
      const dx = a[i] - x, dz = a[i + 2] - z, d = dx * dx + dz * dz;
      if (d < bd && (y === null || Math.abs(a[i + 1] - y) < 2.5)) { bd = d; best = { x: a[i], y: a[i + 1], z: a[i + 2], yaw: a[i + 3] }; }
    }
    return best;
  }
}

export class TreeIndex {
  constructor(minH = 5) { this.tiles = new Map(); this.minH = minH; }
  // kinds: [{mat, h}] per species (instance matrices [cs 0 -sn 0 | 0 scale 0 0 | sn 0 cs 0 | x y z 1])
  addTile(key, kinds) {
    const out = [];
    for (const { mat, h } of kinds) for (let o = 0; o + 15 < mat.length; o += 16) if (h * mat[o + 5] >= this.minH) out.push(mat[o + 12], mat[o + 14], mat[o + 13]);
    this.tiles.set(key, new Float32Array(out));
  }
  delTile(key) { this.tiles.delete(key); }
  near(x, z, r, T = 256) {
    const res = [], r2 = r * r;
    for (let tx = Math.floor((x - r) / T); tx <= Math.floor((x + r) / T); tx++) for (let tz = Math.floor((z - r) / T); tz <= Math.floor((z + r) / T); tz++) {
      const a = this.tiles.get(tx + '_' + tz); if (!a) continue;
      for (let i = 0; i < a.length; i += 3) { const dx = a[i] - x, dz = a[i + 1] - z; if (dx * dx + dz * dz < r2) res.push([a[i], a[i + 1], a[i + 2]]); }
    }
    return res;
  }
}

// best pair of trees 3-6 m apart within reach of (x,z): the one closest (by midpoint) to the player, ground within 1.2 m -> [[ax,az],[bx,bz]] | null
export function bestTreePair(trees, x, z, groundAt, reach = HAMMOCK.R) {
  const ts = trees.near(x, z, reach); let best = null, bd = 1e9;
  for (let i = 0; i < ts.length; i++) for (let j = i + 1; j < ts.length; j++) {
    const d = Math.hypot(ts[i][0] - ts[j][0], ts[i][1] - ts[j][1]); if (d < HAMMOCK.MIN || d > HAMMOCK.MAX) continue;
    const md = Math.hypot((ts[i][0] + ts[j][0]) / 2 - x, (ts[i][1] + ts[j][1]) / 2 - z);
    if (md < bd && Math.abs(groundAt(ts[i][0], ts[i][1]) - groundAt(ts[j][0], ts[j][1])) < HAMMOCK.DROP_MAX) { bd = md; best = [[ts[i][0], ts[i][1]], [ts[j][0], ts[j][1]]]; }
  }
  return best;
}

export class Seats {
  constructor(ix) {
    this.ix = ix; this.seatIdx = new SeatIndex(); this.trees = new TreeIndex();
    this.kind = ''; this.seat = null; this.hammock = null; this.hammockMesh = null;     // kind: '' | 'bench' | 'hammock'
    this.idle = 0; this.watching = false; this.grace = 0; this.blend = 0; this.watchedH = 0; this.stands = 0; this.sits = 0; this.hangs = 0;
    this.from = { pos: new THREE.Vector3(), quat: new THREE.Quaternion() }; this.last = { pos: new THREE.Vector3(), quat: new THREE.Quaternion() };
    this.apos = new THREE.Vector3(); this.rp = new THREE.Vector3(); this.aheading = 0; this.rh = 0; this.fov0 = 60;
    this.ret = 0; this.retFrom = { pos: new THREE.Vector3(), quat: new THREE.Quaternion() };
    this.approach = null; this._hn = { t: -9, v: null }; this.t = 0; this.tipI = 0; this.spotGroup = null; this.gotUpAt = -9;
  }
  get seated() { return this.kind !== ''; }
  // ---- prompts ----
  nearestSeat(p) { return this.seatIdx.nearest(p.pos.x, p.pos.z, SEAT.R, p.pos.y); }
  nearSpot(p) {
    let best = null, bd = HAMMOCK.SPOT_R;
    for (const s of HAMMOCK_DATA.hammock_spots) { if (!s.inBounds) continue; const d = Math.hypot(s.x - p.pos.x, s.z - p.pos.z); if (d < bd) { bd = d; best = s; } }
    return best;
  }
  pair(p, reach) { return bestTreePair(this.trees, p.pos.x, p.pos.z, (x, z) => this.ix.world.hf.at(x, z), reach); }
  // playtest note: shows only next to a valid tree pair (cached 0.3 s so the touch layer can poll each frame) or when a hammock is already up
  hammockNear(p, now) {
    if (this.hammock) return true;
    if (!p || p.mode !== 'walk' || this.ix.busyOther || this.seated) return false;
    if (now - this._hn.t > 0.3) { this._hn.t = now; this._hn.v = !!this.pair(p, HAMMOCK.SHOW_R); }
    return this._hn.v;
  }
  // ---- actions ----
  sit(seatObj, kind = 'bench') {
    const { player: p, camera } = this.ix;
    this.kind = kind; this.seat = seatObj; this.sits++; this.idle = 0; this.watching = false; this.grace = SEAT.GRACE_S; this.blend = 0; this.watchedH = 0;
    this.from.pos.copy(camera.position); this.from.quat.copy(camera.quaternion); this.fov0 = camera.fov; this.rp.set(0, 0, 0);
    const H = Math.PI - seatObj.yaw, fx = Math.sin(seatObj.yaw), fz = Math.cos(seatObj.yaw);
    this.approach = { t: 0, from: p.pos.clone(), to: new THREE.Vector3(seatObj.x - fx * SEAT.BACK, seatObj.y, seatObj.z - fz * SEAT.BACK), h0: p.heading, h1: H };
    settle(p);
    if (p.mode !== 'walk') p.setMode('walk');
    this.ix.ui.toast('Sitting. Stay a while; any key to get up.', 3);
  }
  hang(a, b, text, posts = false) {
    const { player: p, world, camera } = this.ix, hf = world.hf;
    const mid = [(a[0] + b[0]) / 2, (a[1] + b[1]) / 2], gy = hf.at(mid[0], mid[1]), d = Math.hypot(b[0] - a[0], b[1] - a[1]);
    const yA = hf.at(a[0], a[1]) + 1.75 - (gy + 0.65), yB = hf.at(b[0], b[1]) + 1.75 - (gy + 0.65);
    const mesh = makeHammock(d, yA, yB, posts); mesh.position.set(mid[0], gy + 0.65, mid[1]); mesh.rotation.y = -Math.atan2(b[1] - a[1], b[0] - a[0]);
    this.ix.scene.add(mesh); this.hammockMesh = mesh; this.hammock = { a, b, mid, gy };
    this.kind = 'hammock'; this.hangs++; this.idle = 0; this.watching = false; this.grace = SEAT.GRACE_S; this.blend = 0; this.watchedH = 0;
    this.from.pos.copy(camera.position); this.from.quat.copy(camera.quaternion); this.fov0 = camera.fov; this.rp.set(0, 0, 0);
    const dx = (b[0] - a[0]) / d, dz = (b[1] - a[1]) / d;
    this.approach = { t: 0, from: p.pos.clone(), to: new THREE.Vector3(mid[0], gy + 0.65, mid[1]), h0: p.heading, h1: Math.atan2(-dx, dz), lie: true };
    settle(p);
    if (p.mode !== 'walk') p.setMode('walk');
    // No time skip while resting.                                             // content.gd hang(): one hour passes
    const tips = HAMMOCK_DATA.tips, tip = tips[(this.tipI++ * 7 + Math.floor(mid[0] + mid[1])) % tips.length];
    this.ix.ui.toast(`${text ? text + '\n' : ''}Resting. Tip: ${tip}\n(any key to get up)`, 6);
    this.ix.event?.('hang_hammock');
  }
  // H: pack up / hang between the best tree pair / free-standing on flat ground
  hammockKey() {
    const { player: p, world } = this.ix;
    if (this.hammock) { this.standUp(); return true; }
    if (this.ix.time - this.gotUpAt < 0.2) return true;   // the same press that stood the rider up must not pitch a fresh one
    if (p.mode !== 'walk') { this.ix.ui.toast('Hammocks are for walking: press 1 for walk mode.', 2.5); return false; }
    const pr = this.pair(p, HAMMOCK.R);
    if (pr) { this.hang(pr[0], pr[1], ''); return true; }
    const fx = Math.sin(p.heading), fz = -Math.cos(p.heading), sx = -fz, sz = fx, cx = p.pos.x + fx * 2.5, cz = p.pos.z + fz * 2.5;
    const a = [cx - sx * 2, cz - sz * 2], b = [cx + sx * 2, cz + sz * 2], hf = world.hf;
    const ya = hf.at(a[0], a[1]), yb = hf.at(b[0], b[1]), yc = hf.at(cx, cz);
    if (Math.abs(ya - yb) > 0.6 || Math.abs(ya - yc) > 0.6 || world.inside(cx, cz, yc + 1) || this.ix.water.surfaceAt(cx, cz)) { this.ix.ui.toast('No flat spot for a hammock here.', 2.5); return true; }
    this.hang(a, b, '', true); return true;
  }
  standUp() {
    const { player: p, camera } = this.ix;
    if (!this.seated) return;
    const wasHammock = this.kind === 'hammock', hm = this.hammock;
    this.setWatch(false);
    if (wasHammock && hm) {
      const dx = hm.b[0] - hm.a[0], dz = hm.b[1] - hm.a[1], l = Math.hypot(dx, dz) || 1;   // step out beside it
      const ox = hm.mid[0] - dz / l * 1.5, oz = hm.mid[1] + dx / l * 1.5; put(p, ox, this.ix.world.groundAt(ox, oz, hm.gy + 2), oz);
      this.ix.scene.remove(this.hammockMesh); this.hammockMesh.traverse(o => { if (o.geometry) o.geometry.dispose(); }); this.hammockMesh = null; this.hammock = null; this.gotUpAt = this.ix.time;
    } else if (this.seat) {
      const fx = Math.sin(this.seat.yaw), fz = Math.cos(this.seat.yaw), x = this.seat.x + fx * 0.85, z = this.seat.z + fz * 0.85;
      put(p, x, this.ix.world.groundAt(x, z, this.seat.y + 1), z);
    }
    settle(p); resetPose(p);
    p.group.position.copy(p.pos); p.group.rotation.y = -p.heading;
    this.retFrom.pos.copy(this.last.pos); this.retFrom.quat.copy(this.last.quat); this.ret = 0.9;
    this.kind = ''; this.seat = null; this.approach = null; this.rp.set(0, 0, 0); this.stands++; this.ix.ui.setCaption('');
  }
  setWatch(on) {
    if (on === this.watching) return; this.watching = on;
    if (!on) { this.ix.timeRate = 1; }
  }
  // per-frame while seated. returns nothing; time is pushed through ix.advanceHours / ix.timeRate
  update(dt, anyInput) {
    this.t += dt;
    if (!this.seated) return;
    const { player: p } = this.ix;
    this.grace -= dt;
    if (this.approach) {           // ease onto the seat
      const a = this.approach; a.t += dt; const u = smooth(Math.min(1, a.t / 0.5));
      this.rp.lerpVectors(a.from, a.to, u); let dh = a.h1 - a.h0; while (dh > Math.PI) dh -= 2 * Math.PI; while (dh < -Math.PI) dh += 2 * Math.PI; this.rh = a.h0 + dh * u;
      if (a.t >= 0.5) this.approach = null;
    }
    if (this.rp.lengthSq() === 0) { this.rp.copy(p.pos); this.rh = p.heading; }
    p.setPose(this.rp.x, this.rp.y, this.rp.z, this.rh, 0, dt);
    if (this.kind === 'hammock') poseLie(p, this.t); else poseSit(p, SEAT.SEAT_Y);
    if (this.hammockMesh) this.hammockMesh.rotation.z = Math.sin(this.t * 0.9) * 0.012;
    if (this.grace <= 0 && anyInput) { this.standUp(); return; }
    this.idle += dt; if (!this.watching && this.idle >= SEAT.IDLE_S && this.kind !== 'hammock') { this.setWatch(true); }
    if (this.watching) { const dh = dt * SEAT.RATE / 60; this.ix.addWatchHours(dh); this.watchedH += dh; }
    this.blend = Math.min(1, this.blend + dt / SEAT.BLEND_S);
    this.ix.ui.setCaption(`${this.kind === 'hammock' ? 'Resting' : 'Sitting'} at ${this.ix.placeName(p.pos.x, p.pos.z)}, ${this.ix.clockText(this.ix.hour)}`);
  }
  // camera: low and wide over the shoulder (bench), or beside the hammock looking up past the canopy
  view(out) {
    const p = this.ix.player, fx = Math.sin(p.heading), fz = -Math.cos(p.heading), sx = -fz, sz = fx;
    let ax, ay, az, lx, ly, lz;
    if (this.kind === 'hammock') { ax = p.pos.x + sx * 5.0; ay = p.pos.y + 1.4; az = p.pos.z + sz * 5.0; lx = p.pos.x - sx * 1.0; ly = p.pos.y + 3.0; lz = p.pos.z - sz * 1.0; }   // beside the cloth (across its axis), looking up past the canopy
    else { ax = p.pos.x - fx * 2.6 + sx * 1.1; ay = p.pos.y + 1.0; az = p.pos.z - fz * 2.6 + sz * 1.1; lx = p.pos.x + fx * 30; ly = p.pos.y + 4; lz = p.pos.z + fz * 30; }
    ay = Math.max(ay, this.ix.world.hf.at(ax, az) + 0.5);
    out.pos.set(ax, ay, az); _o.position.copy(out.pos); _o.up.set(0, 1, 0); _o.lookAt(lx, ly, lz); out.quat.copy(_o.quaternion); return out;
  }
  // applied after main's follow camera; blends in on sit and out on stand
  postCamera(camera, dt) {
    if (this.seated) {
      const want = this.view(this.last), u = smooth(this.blend);
      camera.position.lerpVectors(this.from.pos, want.pos, u); camera.quaternion.slerpQuaternions(this.from.quat, want.quat, u);
      if (camera.fov !== SEAT.FOV) { camera.fov += (SEAT.FOV - camera.fov) * Math.min(1, dt * 3); camera.updateProjectionMatrix(); }
      return true;
    }
    if (this.ret > 0) {
      this.ret = Math.max(0, this.ret - dt); const u = smooth(1 - this.ret / 0.9);
      camera.position.lerpVectors(this.retFrom.pos, camera.position, u); camera.quaternion.slerpQuaternions(this.retFrom.quat, camera.quaternion, u);
    }
    if (Math.abs(camera.fov - this.fov0) > 0.05) { camera.fov += (this.fov0 - camera.fov) * Math.min(1, dt * 4); if (Math.abs(camera.fov - this.fov0) < 0.06) camera.fov = this.fov0; camera.updateProjectionMatrix(); }
    return this.ret > 0;
  }
  // small markers (post + label) at the named hammock spots in the map
  buildSpotMarkers(scene, hf, labelTex) {
    const g = new THREE.Group();
    for (const s of HAMMOCK_DATA.hammock_spots) {
      if (!s.inBounds) continue;
      const y = hf.at(s.x, s.z), post = new THREE.Mesh(new THREE.CylinderGeometry(0.07, 0.07, 2.2, 6), new THREE.MeshLambertMaterial({ color: 0x7daa4d }));
      post.position.set(s.x, y + 1.1, s.z); g.add(post);
      const sp = labelTex(s.name + '  (F: hammock)'); sp.position.set(s.x, y + 2.7, s.z); g.add(sp);
    }
    scene.add(g); this.spotGroup = g; return g;
  }
}
