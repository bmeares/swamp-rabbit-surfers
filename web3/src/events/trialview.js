// The Unity Park time-trial rings (main.gd checkpoints, 8 m): a glowing ground ring + a soft light column per checkpoint, the next one pulses.
import * as THREE from 'three';

export class TrialView {
  constructor(scene, pts, hf, world) {
    this.scene = scene; this.pts = pts; this.hf = hf; this.world = world; this.next = 0; this.running = false; this.t = 0; this.g = new THREE.Group(); this.rings = [];
    const ringG = new THREE.RingGeometry(6.9, 8, 48), colG = new THREE.CylinderGeometry(7.6, 7.6, 14, 32, 1, true);
    pts.forEach((p, i) => {
      const y = hf.at(p[0], p[1]);
      const m = new THREE.MeshBasicMaterial({ color: i === 2 ? 0xffd166 : 0x7fe3c4, transparent: true, opacity: 0.7, side: THREE.DoubleSide, depthWrite: false, blending: THREE.AdditiveBlending, fog: true });
      const ring = new THREE.Mesh(ringG, m); ring.rotation.x = -Math.PI / 2; ring.position.set(p[0], y + 0.25, p[1]); ring.renderOrder = 4;
      const cm = new THREE.MeshBasicMaterial({ color: m.color, transparent: true, opacity: 0.16, side: THREE.DoubleSide, depthWrite: false, blending: THREE.AdditiveBlending, fog: true });
      const col = new THREE.Mesh(colG, cm); col.position.set(p[0], y + 7, p[1]); col.renderOrder = 4;
      this.g.add(ring, col); this.rings.push({ ring, col, m, cm, y, p });
    });
    scene.add(this.g); this.set(0); this.snapped = false;
  }
  set(n, running = false) { this.next = n; this.running = running; }
  near(px, pz) { const p = this.pts[0]; return Math.hypot(px - p[0], pz - p[1]) < 220; }
  update(dt, px, pz, night) {
    this.t += dt;
    if (!this.snapped && this.world.tileAt(this.pts[0][0], this.pts[0][1])) { this.snapped = true; for (const r of this.rings) { r.y = this.world.groundAt(r.p[0], r.p[1], this.hf.at(r.p[0], r.p[1]) + 2); r.ring.position.y = r.y + 0.25; r.col.position.y = r.y + 7; } }
    for (let i = 0; i < this.rings.length; i++) {
      const r = this.rings[i], d = Math.hypot(px - r.p[0], pz - r.p[1]), vis = d < 380, isNext = i === this.next;
      r.ring.visible = vis; r.col.visible = d < 200 || (isNext && this.running); if (!vis) continue;
      const pulse = isNext ? 0.75 + 0.25 * Math.sin(this.t * 4) : 0.35;
      r.m.opacity = pulse * (0.75 + 0.25 * night); r.cm.opacity = (isNext ? 0.2 : 0.07) * (0.7 + 0.3 * night);
    }
  }
}
