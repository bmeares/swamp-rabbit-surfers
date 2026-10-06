// Third-person follow camera, ported from player.gd _follow_cam: pivot at hip + 1.4 m with a slight lead in the move direction, orbit
// distance by mode, pitch -25..+55 deg (default +12), FOV 65, look offset that recentres behind the rider after 1.5 s of moving,
// spring arm against terrain and buildings (never under the ground). Pure maths: works headless (tools/check_modes.mjs).
export const CAM = {
  DIST: { walk: 4.5, jetpack: 4.5, skates: 4.5, bike: 6.0, ebike: 6.0, trishaw: 6.0, plane: 9.0 },
  HIP: 0.95, LIFT: 1.4, PITCH_MIN: -25, PITCH_MAX: 55, PITCH0: 12, FOV: 65,
};
const RAD = Math.PI / 180;
const wrapPi = (a) => { while (a > Math.PI) a -= 2 * Math.PI; while (a < -Math.PI) a += 2 * Math.PI; return a; };
const lerpAngle = (a, b, t) => a + wrapPi(b - a) * t;
const clamp = (v, a, b) => v < a ? a : v > b ? b : v;

export class FollowCam {
  constructor() {
    this.yaw = 0;                       // look offset from the rider heading (web sign: drag right = +)
    this.pitch = CAM.PITCH0 * RAD;
    this.fov = CAM.FOV;
    this.pivot = [0, 0, 0]; this.heading = 0; this.dist = 4.5; this.arm = 4.5; this.fresh = true; this.idle = 0;
    this.pos = [0, 0, 0]; this.dir = [0, 0, 1];
  }
  snap() { this.fresh = true; }
  // look: [dx, dy] pixel-ish deltas already scaled (+dx = turn view right, +dy = pitch up), keysLook = held look keys (Q/E orbit)
  // env: {ground(x,z), blocked(x,y,z)}
  update(dt, s, look, env, orbit = 0) {
    const dist = CAM.DIST[s.mode] || 4.5;
    let dyaw = look[0] + orbit * 1.8 * dt, dpit = look[1];
    if (dyaw !== 0 || dpit !== 0) {
      this.idle = 0; this.yaw = wrapPi(this.yaw + dyaw);
      this.pitch = clamp(this.pitch + dpit, CAM.PITCH_MIN * RAD, CAM.PITCH_MAX * RAD);
    } else {
      this.idle += dt;
      if (this.idle > 1.5 && Math.abs(s.speed) > 1) { const r = clamp(dt * 1.6, 0, 1); this.yaw = lerpAngle(this.yaw, 0, r); this.pitch += (CAM.PITCH0 * RAD - this.pitch) * r; }
    }
    let lx = s.vx || 0, lz = s.vz || 0; const hv = Math.hypot(lx, lz);
    if (hv > 12) { lx *= 12 / hv; lz *= 12 / hv; }
    const up = s.mode === 'plane' ? 2.2 : CAM.HIP + CAM.LIFT;
    const wx = s.x + (s.mode === 'plane' ? 0 : lx * 0.1), wy = s.y + up + (s.stepSmooth || 0) * 0, wz = s.z + (s.mode === 'plane' ? 0 : lz * 0.1);
    const k = clamp(dt * 10, 0, 1), P = this.pivot;
    if (this.fresh) { P[0] = wx; P[1] = wy; P[2] = wz; this.heading = s.heading + this.yaw; this.dist = this.arm = dist; this.fresh = false; }
    P[0] += (wx - P[0]) * k; P[1] += (wy - P[1]) * k; P[2] += (wz - P[2]) * k;
    this.heading = lerpAngle(this.heading, s.heading + this.yaw, clamp(dt * 6, 0, 1));
    this.dist += (dist - this.dist) * clamp(dt * 3, 0, 1);
    const cp = Math.cos(this.pitch), sp = Math.sin(this.pitch);
    const dx = -Math.sin(this.heading) * cp, dy = sp, dz = Math.cos(this.heading) * cp;
    this.dir[0] = dx; this.dir[1] = dy; this.dir[2] = dz;
    // spring arm: march from the pivot towards the wanted camera position, stop before terrain / buildings
    const want = this.dist + 0.3; let arm = this.dist;
    for (let i = 1; i <= 12; i++) {
      const f = i / 12 * want, x = P[0] + dx * f, y = P[1] + dy * f, z = P[2] + dz * f;
      if (env.ground(x, z, y) + 0.3 > y || env.blocked(x, y, z)) { let lo=(i-1)/12*want,hi=f;
        for(let j=0;j<6;j++) {const mid=(lo+hi)/2,xx=P[0]+dx*mid,yy=P[1]+dy*mid,zz=P[2]+dz*mid;
          if(env.ground(xx,zz,yy)+.3>yy||env.blocked(xx,yy,zz))hi=mid;else lo=mid;}
        arm=Math.max(.5,lo-.3);break; }
    }
    this.arm = arm < this.arm ? arm : this.arm + (arm - this.arm) * clamp(dt * 4, 0, 1);
    const p = this.pos; p[0] = P[0] + dx * this.arm; p[1] = P[1] + dy * this.arm; p[2] = P[2] + dz * this.arm;
    p[1] = Math.max(p[1], env.ground(p[0], p[2], p[1]) + 0.35);
  }
}
