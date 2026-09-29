// Near-player obstacle boxes (people, cars, buses, trolley) for push-out, like game/player/player.gd _push_out / _bus_push.
// The crowd calls add() for agents close to the rider each frame (crowd.obst = player.obst); sim.pushOut resolves them.
export class Obstacles {
  constructor(cap = 160) { this.a = new Float32Array(cap * 8); this.cap = cap; this.n = 0; }   // 96 -> 160 (events/): festival tents, stages and trucks share the list with people and cars
  begin() { this.n = 0; }
  // oriented box: centre (x,z), base height y, half sizes hx (across) hz (along), forward unit (fx,fz), top = height above y
  add(x, z, y, hx, hz, fx, fz, top = 1.8) {
    if (this.n >= this.cap) return;
    const a = this.a, i = this.n++ * 8;
    a[i] = x; a[i + 1] = z; a[i + 2] = y; a[i + 3] = hx; a[i + 4] = hz; a[i + 5] = fx; a[i + 6] = fz; a[i + 7] = top;
  }
  // out[0..1] = displacement that moves circle (x,z,r) at height y out of all boxes (0 when free)
  pushOut(x, z, r, y, out) {
    out[0] = out[1] = 0;
    const a = this.a;
    for (let k = 0; k < this.n; k++) {
      const i = k * 8;
      if (y > a[i + 2] + a[i + 7]) continue;
      const cx = a[i], cz = a[i + 1], hx = a[i + 3], hz = a[i + 4], fx = a[i + 5], fz = a[i + 6];
      const px = x + out[0] - cx, pz = z + out[1] - cz;
      const lf = px * fx + pz * fz, lr = px * -fz + pz * fx;           // along / across
      const qf = Math.max(-hz, Math.min(hz, lf)), qr = Math.max(-hx, Math.min(hx, lr));
      const ef = lf - qf, er = lr - qr, e2 = ef * ef + er * er;
      let df, dr;
      if (e2 > 1e-8) { const L = Math.sqrt(e2); if (L >= r) continue; const k2 = (r - L) / L; df = ef * k2; dr = er * k2; }
      else { const pf = hz - Math.abs(lf) + r, pr = hx - Math.abs(lr) + r; if (pr < pf) { df = 0; dr = (lr >= 0 ? 1 : -1) * pr; } else { df = (lf >= 0 ? 1 : -1) * pf; dr = 0; } }
      out[0] += fx * df - fz * dr; out[1] += fz * df + fx * dr;
    }
    return out;
  }
}
