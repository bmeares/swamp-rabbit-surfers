// Tiny CPU effects: water splash (spray points + expanding ring) and wake ripples. One Points object and a small ring pool, no per-frame allocation.
import * as THREE from 'three';

export class Fx {
  constructor(scene) {
    this.scene = scene; this.t = 0;
    const N = 96; this.N = N;
    this.pos = new Float32Array(N * 3); this.vel = new Float32Array(N * 3); this.life = new Float32Array(N);
    const g = new THREE.BufferGeometry(); g.setAttribute('position', new THREE.BufferAttribute(this.pos, 3));
    this.pts = new THREE.Points(g, new THREE.PointsMaterial({ color: 0xeaf6ff, size: 0.16, transparent: true, opacity: 0.85, depthWrite: false, fog: true }));
    this.pts.frustumCulled = false; this.pts.visible = false; scene.add(this.pts);
    const rg = new THREE.RingGeometry(0.82, 1, 28); rg.rotateX(-Math.PI / 2);
    this.rings = [];
    for (let i = 0; i < 6; i++) {
      const m = new THREE.Mesh(rg, new THREE.MeshBasicMaterial({ color: 0xffffff, transparent: true, opacity: 0, depthWrite: false, side: THREE.DoubleSide, fog: true }));
      m.visible = false; m.frustumCulled = false; m.userData = { age: 99, secs: 1, size: 1, op: 0 }; scene.add(m); this.rings.push(m);
    }
    this.ri = 0; this.live = 0; this.stat = { splashes: 0, rings: 0 };
  }
  ring(x, y, z, size = 4, secs = 1.6, op = 0.8) {
    const m = this.rings[this.ri++ % this.rings.length]; m.position.set(x, y + 0.03, z); m.userData = { age: 0, secs, size, op }; m.visible = true; m.scale.setScalar(0.3); this.stat.rings++;
  }
  splash(x, y, z, power = 1) {
    this.stat.splashes++;
    for (let i = 0; i < this.N; i++) {
      const a = Math.random() * 6.283, r = Math.random() * 0.35, s = (1.2 + Math.random() * 2.6) * power, o = i * 3;
      this.pos[o] = x + Math.cos(a) * r; this.pos[o + 1] = y + 0.05; this.pos[o + 2] = z + Math.sin(a) * r;
      this.vel[o] = Math.cos(a) * s * 0.5; this.vel[o + 1] = 2 + Math.random() * 3.4 * power; this.vel[o + 2] = Math.sin(a) * s * 0.5; this.life[i] = 0.5 + Math.random() * 0.5;
    }
    this.live = 1; this.pts.visible = true; this.ring(x, y, z, 5 * power, 1.7);
  }
  update(dt) {
    if (this.live) {
      let any = 0;
      for (let i = 0; i < this.N; i++) {
        if (this.life[i] <= 0) { this.pos[i * 3 + 1] = -1000; continue; }
        const o = i * 3; this.life[i] -= dt; any = 1;
        this.vel[o + 1] -= 9.8 * dt; this.pos[o] += this.vel[o] * dt; this.pos[o + 1] += this.vel[o + 1] * dt; this.pos[o + 2] += this.vel[o + 2] * dt;
      }
      this.pts.geometry.attributes.position.needsUpdate = true;
      if (!any) { this.live = 0; this.pts.visible = false; }
    }
    for (const m of this.rings) {
      const u = m.userData; if (u.age > u.secs) { if (m.visible) m.visible = false; continue; }
      u.age += dt; const k = Math.min(1, u.age / u.secs);
      m.scale.setScalar(0.3 + k * u.size); m.material.opacity = u.op * (1 - k) * (1 - k);
    }
  }
}
