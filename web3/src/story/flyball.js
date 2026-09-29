// Fly Ball at Fluor Field (game/main.gd _fly_tick): step into the outfield, five balls are hit one after another (4 s in the air, 1.5 s apart); stand within 2 m of where each
// lands to catch it (+60 Rabbit Bucks). Leaving the outfield re-arms it. Home plate sits 43 m behind the stadium origin (local +Z); field-local -> world uses the landmark heading.
import * as THREE from 'three';
import { toast } from './util.js';

export const BALLS = 5, FLIGHT = 4.0, BALL_GAP = 1.5, CATCH_BUCKS = 60, HOME_Z = 43;
export const outfieldLocal = (lx, lz) => { const t = Math.atan2(lx, HOME_Z - lz), r = Math.hypot(lx, HOME_Z - lz); return Math.abs(t) <= Math.PI / 4 && r >= 45 && r <= 123 - 34 * Math.abs(t / (Math.PI / 4)); };

export class FlyBall {
  constructor(S, rng = Math.random) {
    this.S = S; this.rng = rng; const f = S.data.fluor; this.f = f; const th = -f.heading * Math.PI / 180; this.c = Math.cos(th); this.s = Math.sin(th);
    this.state = null; this.catches = 0; this.stats = { started: 0, caught: 0, missed: 0 };
    if (S.scene) {
      const m = new THREE.Mesh(new THREE.SphereGeometry(0.4, 12, 8), new THREE.MeshStandardMaterial({ color: 0xf6f1e3, roughness: 0.6 })); m.visible = false; m.frustumCulled = false;
      const ring = new THREE.Mesh(new THREE.RingGeometry(1.3, 2.0, 32).rotateX(-Math.PI / 2), new THREE.MeshBasicMaterial({ color: 0xffd27a, transparent: true, opacity: 0.85, depthWrite: false, side: THREE.DoubleSide })); ring.visible = false; ring.frustumCulled = false;
      S.scene.add(m, ring); this.ball = m; this.ringM = ring;
    }
  }
  toLocal(x, z) { const dx = x - this.f.x, dz = z - this.f.z; return [dx * this.c - dz * this.s, dx * this.s + dz * this.c]; }   // inverse of Basis(UP, -heading)
  toWorld(lx, lz) { return [this.f.x + lx * this.c + lz * this.s, this.f.z - lx * this.s + lz * this.c]; }
  outfield(x, z) { const l = this.toLocal(x, z); return outfieldLocal(l[0], l[1]); }
  landing() { const t = (this.rng() * 2 - 1) * Math.PI / 4, r = 45 + this.rng() * (123 - 34 * Math.abs(t / (Math.PI / 4)) - 45); return this.toWorld(r * Math.sin(t), HOME_Z - r * Math.cos(t)); }
  active() { return !!this.state && !this.state.done; }
  update(dt, p) {
    const x = p.pos.x, z = p.pos.z; if (Math.abs(x - this.f.x) > 400 || Math.abs(z - this.f.z) > 400) { if (this.state) this.reset(); return; }
    const inside = this.outfield(x, z), s = this.state;
    if (!s) { if (inside) { this.state = { n: 0, flying: false, at: 1.0, t: 0 }; this.stats.started++; toast(`Fly Ball! Catch ${BALLS} balls: be within 2 m where each lands.`); } return; }
    if (s.done) { if (!inside) this.reset(); return; }
    s.t += dt;
    if (!s.flying && s.t >= s.at) { s.flying = true; s.t0 = s.t; s.land = this.landing(); s.from = this.toWorld(0, HOME_Z); }
    else if (s.flying && s.t - s.t0 >= FLIGHT) {
      s.flying = false; s.n++; s.at = s.t + BALL_GAP;
      if (Math.hypot(x - s.land[0], z - s.land[1]) <= 2.0) { this.stats.caught++; this.S.save.addBucks(CATCH_BUCKS); toast(`Caught ${s.n}/${BALLS}! +${CATCH_BUCKS} Rabbit Bucks`); this.S.minigames.notifyFlyCatch(); }
      else { this.stats.missed++; toast(`Missed ${s.n}/${BALLS}`); }
      s.done = s.n >= BALLS;
    }
    if (this.ball) this.pose(s);
  }
  pose(s) {
    if (!s.flying) { this.ball.visible = false; this.ringM.visible = false; return; }
    const u = Math.min(1, (s.t - s.t0) / FLIGHT), S = this.S, gy0 = S.hf.at(s.from[0], s.from[1]) + 1, gy1 = S.hf.at(s.land[0], s.land[1]);
    this.ball.position.set(s.from[0] + (s.land[0] - s.from[0]) * u, gy0 + (gy1 - gy0) * u + 4 * 28 * u * (1 - u), s.from[1] + (s.land[1] - s.from[1]) * u); this.ball.visible = true;
    this.ringM.position.set(s.land[0], gy1 + 0.15, s.land[1]); this.ringM.scale.setScalar(1 + 0.15 * Math.sin(u * 20)); this.ringM.visible = true;
  }
  reset() { this.state = null; if (this.ball) { this.ball.visible = false; this.ringM.visible = false; } }
}
