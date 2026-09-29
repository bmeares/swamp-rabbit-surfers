// Night lighting: the nearest street lamps to the player get real warm point lights (a fixed pool, so the shader variants stay the same), the rest
// are emissive lamp heads + lit windows (materials.js, driven by U.uNight). Lamp positions come from the instance field's 'lamp' items.
import * as THREE from 'three';

export class LampLights {
  constructor(scene, field, n = 6) {
    this.scene = scene; this.field = field; this.n = n; this.on = false; this.t = 0; this.lights = []; this.inScene = 0;
    for (let i = 0; i < n; i++) { const l = new THREE.PointLight(0xffb066, 0, 20, 2); l.position.set(0, -500, 0); this.lights.push(l); }
    this.pos = this.lights.map(() => new THREE.Vector3(0, -500, 0));
  }
  // compile the point-light shader variants once while the world is still day, so dusk does not hitch
  prewarm(renderer, scene, camera) {
    if (this.on) return; for (let i = 0; i < this.n; i++) scene.add(this.lights[i]);
    try { renderer.compileAsync(scene, camera); } catch { /* older three */ }
    for (const l of this.lights) scene.remove(l);
  }
  setCount(n) { this.n = Math.max(0, Math.min(this.lights.length, n)); }
  _pick(px, pz) {
    const kd = this.field.kinds.get('lamp'); const best = []; // [d2, x, y, z, ang]
    if (!kd) return best;
    for (const [key, it] of kd.items) {
      const [tx, tz] = key.split('_'); const cx = (+tx + 0.5) * 256 - px, cz = (+tz + 0.5) * 256 - pz;
      if (Math.abs(cx) > 256 * 0.75 + 110 || Math.abs(cz) > 256 * 0.75 + 110) continue;
      const m = it.mat;
      for (let i = 0; i < it.n; i++) {
        const o = i * 16, dx = m[o + 12] - px, dz = m[o + 14] - pz, d2 = dx * dx + dz * dz;
        if (d2 > 110 * 110) continue;
        if (best.length < this.n || d2 < best[best.length - 1][0]) {
          // the lamp head sits 1.0 m out along the arm, 4.3 m up (kit.js lampGeom)
          const x = m[o + 12] + m[o] * 1.0 + m[o + 4] * 4.3, y = m[o + 13] + m[o + 1] * 1.0 + m[o + 5] * 4.3, z = m[o + 14] + m[o + 2] * 1.0 + m[o + 6] * 4.3;
          let k = best.length; best.push([d2, x, y, z]);
          while (k > 0 && best[k - 1][0] > d2) { best[k] = best[k - 1]; k--; } best[k] = [d2, x, y, z];
          if (best.length > this.n) best.pop();
        }
      }
    }
    return best;
  }
  // night: 0..1
  update(dt, px, pz, night) {
    const want = night > 0.02 && this.n > 0;
    if (want !== this.on || (want && this.inScene !== this.n)) {   // the pool is only in the scene at night (a fixed count, so the shader variants stay the same)
      for (const l of this.lights) this.scene.remove(l);
      if (want) for (let i = 0; i < this.n; i++) this.scene.add(this.lights[i]);
      this.on = want; this.inScene = want ? this.n : 0;
    }
    if (!this.on) return;
    this.t -= dt;
    if (this.t <= 0) {
      this.t = 0.25; const best = this._pick(px, pz), taken = new Array(best.length).fill(false), free = [];
      // a light already on one of the nearest lamps stays there; the rest are handed to the lamps that are still unlit
      for (let i = 0; i < this.lights.length; i++) {
        const p = this.pos[i]; let hit = -1;
        for (let b = 0; b < best.length; b++) if (!taken[b] && Math.abs(best[b][1] - p.x) + Math.abs(best[b][3] - p.z) < 0.05) { hit = b; break; }
        if (hit >= 0) taken[hit] = true; else free.push(i);
      }
      let b = 0;
      for (const i of free) {
        while (b < best.length && taken[b]) b++;
        if (b < best.length) { taken[b] = true; this.pos[i].set(best[b][1], best[b][2], best[b][3]); this.lights[i].position.copy(this.pos[i]); this.lights[i].userData.live = true; }
        else { this.lights[i].userData.live = false; this.pos[i].set(0, -500, 0); this.lights[i].position.copy(this.pos[i]); }
      }
    }
    for (let i = 0; i < this.lights.length; i++) { const l = this.lights[i], tgt = i < this.n && l.userData.live !== false ? night * 34 : 0; l.intensity += (tgt - l.intensity) * Math.min(1, dt * 6); }
  }
}
