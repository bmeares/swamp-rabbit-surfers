// Pedestrians and traffic on the tiles' path graph.
// Pedestrians: far LOD = one InstancedMesh per body with the walk cycle baked into a vertex-animation texture (VAT, shader-animated,
// no per-frame CPU skinning); near LOD (< 16 m) = a small pool of real skinned glbs driven by AnimationMixer.
// Traffic: instanced sedan / SUV / pickup / van glbs, plus Greenlink buses and the trolley.
import * as THREE from 'three';
import { loadGLB, cloneSkinned, flatParts } from './models.js';

const BODIES = ['average', 'slim', 'sturdy', 'athletic', 'casual', 'jogger'];
const FRAMES = 16;

function makeVat(gltf, clip) {
  const scene = cloneSkinned(gltf);
  let sm = null; scene.traverse(o => { if (o.isSkinnedMesh) sm = o; });
  const act = gltf.animations.find(a => a.name === clip) || gltf.animations[0];
  const mixer = new THREE.AnimationMixer(scene); mixer.clipAction(act).play();
  const g = sm.geometry, nV = g.attributes.position.count;
  const data = new Float32Array(nV * FRAMES * 4), v = new THREE.Vector3();
  scene.updateMatrixWorld(true);
  for (let f = 0; f < FRAMES; f++) {
    mixer.setTime(act.duration * f / FRAMES); scene.updateMatrixWorld(true); sm.skeleton.update();
    for (let i = 0; i < nV; i++) { sm.getVertexPosition(i, v); v.applyMatrix4(sm.matrixWorld); const o = (f * nV + i) * 4; data[o] = v.x; data[o + 1] = v.y; data[o + 2] = v.z; data[o + 3] = 1; }
  }
  const tex = new THREE.DataTexture(data, nV, FRAMES, THREE.RGBAFormat, THREE.FloatType);
  tex.minFilter = tex.magFilter = THREE.NearestFilter; tex.needsUpdate = true;
  const geo = new THREE.BufferGeometry();
  geo.setAttribute('position', new THREE.BufferAttribute(new Float32Array(data.subarray(0, nV * 4).filter((_, i) => i % 4 < 3)), 3));
  geo.setAttribute('normal', g.attributes.normal); geo.setAttribute('uv', g.attributes.uv);
  geo.setAttribute('aVid', new THREE.BufferAttribute(Float32Array.from({ length: nV }, (_, i) => i), 1));
  geo.setIndex(g.index); geo.boundingSphere = new THREE.Sphere(new THREE.Vector3(0, 1, 0), 2.5);
  return { geo, tex, dur: act.duration, map: sm.material.map };
}
const VAT_VERT = (sh, tex, U) => {
  sh.uniforms.uVat = { value: tex }; sh.uniforms.uTime = U.uTime; sh.uniforms.uFrames = { value: FRAMES };
  sh.vertexShader = sh.vertexShader
    .replace('#include <common>', 'uniform sampler2D uVat; uniform float uTime, uFrames; attribute float aVid; attribute vec2 aAnim;\n#include <common>')
    .replace('#include <begin_vertex>', `float ph = fract(uTime * aAnim.y + aAnim.x) * uFrames;
      float f0 = floor(ph); float f1 = mod(f0 + 1.0, uFrames);
      vec3 p0 = texelFetch(uVat, ivec2(int(aVid), int(f0)), 0).xyz;
      vec3 p1 = texelFetch(uVat, ivec2(int(aVid), int(f1)), 0).xyz;
      vec3 transformed = mix(p0, p1, ph - f0);`);
};

export class Crowd {
  constructor(scene, world, U, nPed = 320, nCar = 110) {
    this.scene = scene; this.world = world; this.U = U; this.nPed = nPed; this.nCar = nCar;
    this.segs = new Map(); this.nodes = new Map(); this.agents = [];
    this.tmpM = new THREE.Matrix4(); this.q = new THREE.Quaternion(); this.s = new THREE.Vector3(1, 1, 1); this.p = new THREE.Vector3(); this.up = new THREE.Vector3(0, 1, 0);
    this.rng = 12345; this.ready = false;
    this.ped = []; this.cars = []; this.pool = []; this.stats = { pedFar: 0, pedNear: 0, cars: 0 };
    this.time = 0;
  }
  rand() { this.rng = (this.rng * 1664525 + 1013904223) >>> 0; return this.rng / 4294967296; }
  // models load after first frame (progressive); the agent sim starts once they are in
  async loadModels() {
    const [bodies, near, cars, bus, trolley] = await Promise.all([
      Promise.all(BODIES.map(b => loadGLB('npc_' + b + '_far'))),
      Promise.all(BODIES.slice(0, 4).map(b => loadGLB('npc_' + b + '_near'))),
      Promise.all(['sedan', 'small_suv', 'pickup', 'delivery_van'].map(n => loadGLB('car_' + n))),
      loadGLB('bus'), loadGLB('trolley').catch(() => null),
    ]);
    BODIES.forEach((b, i) => {
      const v = makeVat(bodies[i], b === 'jogger' ? 'run' : 'walk');
      const mat = new THREE.MeshLambertMaterial({ map: v.map });
      mat.onBeforeCompile = (sh) => VAT_VERT(sh, v.tex, this.U);
      const depth = new THREE.MeshDepthMaterial({ depthPacking: THREE.RGBADepthPacking });
      depth.onBeforeCompile = (sh) => VAT_VERT(sh, v.tex, this.U);
      const cap = 200;
      const im = new THREE.InstancedMesh(v.geo, mat, cap);
      im.instanceColor = new THREE.InstancedBufferAttribute(new Float32Array(cap * 3), 3);
      const anim = new THREE.InstancedBufferAttribute(new Float32Array(cap * 2), 2); anim.setUsage(THREE.DynamicDrawUsage);
      v.geo.setAttribute('aAnim', anim);
      im.customDepthMaterial = depth; im.castShadow = true; im.frustumCulled = false; im.count = 0; im.instanceMatrix.setUsage(THREE.DynamicDrawUsage);
      this.scene.add(im); this.ped.push({ im, anim, dur: v.dur, n: 0 });
    });
    // near pool: real skinned characters
    for (let i = 0; i < 10; i++) {
      const g = near[i % near.length], obj = cloneSkinned(g);
      obj.traverse(o => { if (o.isMesh) { o.castShadow = true; o.frustumCulled = false; o.material = o.material.clone(); } });
      const mixer = new THREE.AnimationMixer(obj);
      const acts = {}; for (const c of g.animations) acts[c.name] = mixer.clipAction(c);
      acts.walk.play(); obj.visible = false; this.scene.add(obj);
      this.pool.push({ obj, mixer, acts, used: false, body: i % near.length });
    }
    // traffic
    const mk = (parts, cap, cast = true) => parts.map(p => { const im = new THREE.InstancedMesh(p.geometry, p.material, cap); im.instanceColor = new THREE.InstancedBufferAttribute(new Float32Array(cap * 3), 3); im.frustumCulled = false; im.castShadow = cast; im.count = 0; this.scene.add(im); return im; });
    cars.forEach(g => this.cars.push({ ims: mk(flatParts(g, true), 80), n: 0 }));
    this.cars.push({ ims: mk(flatParts(bus, true), 12), n: 0 });
    if (trolley) this.cars.push({ ims: mk(flatParts(trolley, true), 4), n: 0 });
    this.ready = true;
  }
  nk(x, z) { return Math.round(x * 2) + ',' + Math.round(z * 2); }
  onTile(t, added) {
    const k = t.tx + '_' + t.tz;
    if (added) {
      const a = t.paths, rec = { a, ped: [], car: [], keys: [] };
      for (let i = 0, s = 0; i < a.length; i += 8, s++) {
        (a[i + 6] === 0 ? rec.car : rec.ped).push(s);
        for (let e = 0; e < 2; e++) {
          const nk = this.nk(a[i + e * 3], a[i + e * 3 + 2]);
          let l = this.nodes.get(nk); if (!l) this.nodes.set(nk, l = []);
          l.push([k, s, e]); rec.keys.push(nk);
        }
      }
      this.segs.set(k, rec);
    } else {
      const rec = this.segs.get(k); if (!rec) return;
      for (const nk of new Set(rec.keys)) {
        const l = this.nodes.get(nk); if (!l) continue;
        const f = l.filter(e => e[0] !== k); if (f.length) this.nodes.set(nk, f); else this.nodes.delete(nk);
      }
      this.segs.delete(k);
    }
  }
  spawn(ag, kind, px, pz, minD, maxD) {
    const keys = [...this.segs.keys()];
    for (let tries = 0; tries < 12; tries++) {
      const k = keys[(this.rand() * keys.length) | 0]; if (!k) return false;
      const rec = this.segs.get(k), list = kind === 0 ? rec.car : rec.ped; if (!list.length) continue;
      const s = list[(this.rand() * list.length) | 0], a = rec.a, i = s * 8;
      const x = (a[i] + a[i + 3]) / 2, z = (a[i + 2] + a[i + 5]) / 2, d = Math.hypot(x - px, z - pz);
      if (d < minD || d > maxD) continue;
      ag.k = k; ag.s = s; ag.t = this.rand(); ag.dir = this.rand() < 0.5 ? 1 : -1; ag.kind = kind;
      const r = this.rand(); ag.hue = this.rand(); ag.ph = this.rand();
      if (kind === 0) {
        ag.type = r < 0.42 ? 0 : r < 0.68 ? 1 : r < 0.86 ? 2 : r < 0.96 ? 3 : (r < 0.985 ? 4 : this.cars.length > 5 ? 5 : 4);
        ag.spd = ag.type >= 4 ? 5.5 + this.rand() * 2 : 7 + this.rand() * 5; ag.off = 1.7;
        const c = ['#e04a3a', '#3a6fe0', '#f2c744', '#f4f4f0', '#3a3d44', '#44a36a', '#b8bcc4', '#e08a3a'][(ag.hue * 8) | 0];
        ag.col = ag.type >= 4 ? new THREE.Color(1, 1, 1) : new THREE.Color(c).lerp(new THREE.Color(1, 1, 1), 0.35);
      } else {
        const trail = a[i + 6] === 1 && a[i + 7] > 1.5;
        ag.body = r < 0.16 && trail ? 5 : (r * 5 | 0) % 5;
        ag.spd = ag.body === 5 ? 2.8 + this.rand() * 1.0 : 1.1 + this.rand() * 0.9; ag.off = (this.rand() - 0.5) * 0.5;
        ag.col = new THREE.Color().setHSL(this.rand(), 0.25, 0.5).multiplyScalar(0.9).lerp(new THREE.Color(1, 1, 1), 0.55);
      }
      return true;
    }
    return false;
  }
  update(dt, px, pz, time) {
    if (!this.ready) return;
    this.time = time;
    if (!this.segs.size) return;
    if (this.agents.length < this.nPed + this.nCar) {
      for (let n = 0; n < 8 && this.agents.length < this.nPed + this.nCar; n++) {
        const nc = this.agents.reduce((a, b) => a + (b.kind === 0 ? 1 : 0), 0);
        this.agents.push({ active: false, kind: nc < this.nCar && this.agents.length % 4 === 0 ? 0 : 1 });
      }
    }
    for (const p of this.ped) p.n = 0;
    for (const c of this.cars) c.n = 0;
    for (const pl of this.pool) pl.used = false;
    let nearFree = this.pool.length, farN = 0, nearN = 0;
    const cand = [];
    for (const ag of this.agents) {
      if (!ag.active) { if (this.spawn(ag, ag.kind, px, pz, 15, 380)) ag.active = true; else continue; }
      const rec = this.segs.get(ag.k);
      if (!rec) { ag.active = false; continue; }
      const a = rec.a, i = ag.s * 8;
      const dx = a[i + 3] - a[i], dz = a[i + 5] - a[i + 2], L = Math.hypot(dx, dz) || 0.01;
      ag.t += ag.dir * ag.spd * dt / L;
      if (ag.t > 1 || ag.t < 0) {
        const atEnd = ag.t > 1 ? 1 : 0;
        const nk = this.nk(a[i + atEnd * 3], a[i + atEnd * 3 + 2]);
        const opts = (this.nodes.get(nk) || []).filter(e => !(e[0] === ag.k && e[1] === ag.s)).filter(e => { const r = this.segs.get(e[0]); return r && (ag.kind === 0 ? r.a[e[1] * 8 + 6] === 0 : r.a[e[1] * 8 + 6] !== 0); });
        if (opts.length) { const e = opts[(this.rand() * opts.length) | 0]; ag.k = e[0]; ag.s = e[1]; ag.dir = e[2] === 0 ? 1 : -1; ag.t = e[2] === 0 ? 0.001 : 0.999; }
        else { ag.dir = -ag.dir; ag.t = Math.min(1, Math.max(0, ag.t)); }
        continue;
      }
      const t = ag.t, fx = dx / L * ag.dir, fz = dz / L * ag.dir;
      const x = a[i] + dx * t + -fz * ag.off, z = a[i + 2] + dz * t + fx * ag.off;
      const y = a[i + 1] + (a[i + 4] - a[i + 1]) * t;
      const ddx = x - px, ddz = z - pz, d2 = ddx * ddx + ddz * ddz;
      if (Math.abs(ddx) > 420 || Math.abs(ddz) > 420) { ag.active = false; continue; }
      const phi = Math.atan2(-fx, -fz);
      if (ag.kind === 0) {
        if (d2 > 330 * 330) continue;
        this.q.setFromAxisAngle(this.up, phi); this.p.set(x, y, z); this.tmpM.compose(this.p, this.q, this.s);
        const c = this.cars[Math.min(ag.type, this.cars.length - 1)]; if (c.n >= c.ims[0].instanceMatrix.count) continue;
        for (const im of c.ims) { im.setMatrixAt(c.n, this.tmpM); im.setColorAt(c.n, ag.col); }
        c.n++;
      } else {
        if (d2 > 150 * 150) continue;
        ag.x = x; ag.y = y; ag.z = z; ag.phi = phi; ag.d2 = d2; cand.push(ag);
      }
    }
    // peds: nearest few use real skinned characters, the rest the VAT instances
    cand.sort((a, b) => a.d2 - b.d2);
    for (const ag of cand) {
      let done = false;
      if (ag.d2 < 15 * 15 && nearFree > 0 && ag.body < 4) {
        const pl = this.pool.find(p => !p.used && p.body === ag.body) || this.pool.find(p => !p.used);
        if (pl) {
          pl.used = true; nearFree--; nearN++; pl.obj.visible = true; pl.obj.position.set(ag.x, ag.y, ag.z); pl.obj.rotation.y = ag.phi;
          const act = pl.acts.walk; act.timeScale = ag.spd / 1.4; pl.mixer.update(dt);
          done = true;
        }
      }
      if (!done) {
        const P = this.ped[ag.body]; if (P.n >= P.im.instanceMatrix.count) continue;
        this.q.setFromAxisAngle(this.up, ag.phi); this.p.set(ag.x, ag.y, ag.z); this.tmpM.compose(this.p, this.q, this.s);
        P.im.setMatrixAt(P.n, this.tmpM); P.im.setColorAt(P.n, ag.col);
        const cyc = ag.body === 5 ? ag.spd / 3.4 : ag.spd / 1.45;
        P.anim.array[P.n * 2] = ag.ph; P.anim.array[P.n * 2 + 1] = cyc / P.dur; P.n++; farN++;
      }
    }
    for (const pl of this.pool) if (!pl.used) pl.obj.visible = false;
    for (const P of this.ped) { P.im.count = P.n; P.im.visible = P.n > 0; P.im.instanceMatrix.needsUpdate = true; if (P.im.instanceColor) P.im.instanceColor.needsUpdate = true; P.anim.needsUpdate = true; }
    for (const c of this.cars) for (const im of c.ims) { im.count = c.n; im.visible = c.n > 0; im.instanceMatrix.needsUpdate = true; if (im.instanceColor) im.instanceColor.needsUpdate = true; }
    this.stats.pedFar = farN; this.stats.pedNear = nearN; this.stats.cars = this.cars.reduce((a, c) => a + c.n, 0);
  }
}
