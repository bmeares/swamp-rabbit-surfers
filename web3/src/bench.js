// ?bench=1 : fly the Godot bench route (game/debug/bench.gd) for 120 s after an 8 s warm-up and report frame statistics.
export class Bench {
  constructor(route, secs = 120, speed = 24.3, warm = 8) {
    this.pts = route; this.secs = secs; this.speed = speed; this.warm = warm;
    this.cum = [0];
    for (let i = 1; i < route.length; i++) this.cum.push(this.cum[i - 1] + Math.hypot(route[i][0] - route[i - 1][0], route[i][1] - route[i - 1][1]));
    this.total = this.cum[this.cum.length - 1];
    this.state = 'wait'; this.t = 0; this.d = 0; this.seg = 0;
    this.frames = []; this.cpu = []; this.js = []; this.draws = []; this.tris = []; this.hitches = [];
    this.t0 = performance.now();
  }
  at(d) {
    d = Math.min(d, this.total - 0.01);
    while (this.seg < this.pts.length - 2 && this.cum[this.seg + 1] < d) this.seg++;
    const a = this.pts[this.seg], b = this.pts[this.seg + 1], L = this.cum[this.seg + 1] - this.cum[this.seg] || 1, u = (d - this.cum[this.seg]) / L;
    return { x: a[0] + (b[0] - a[0]) * u, z: a[1] + (b[1] - a[1]) * u, heading: Math.atan2(b[0] - a[0], -(b[1] - a[1])) };
  }
  // called once per frame after render; returns null until done, then the result
  frame(dt, cpuMs, info, worldReady, extra, jsMs = 0) {
    if (this.state === 'wait') { if (worldReady) { this.state = 'warm'; this.t = 0; this.loadMs = performance.now() - this.t0; } return null; }
    this.t += dt;
    if (this.state === 'warm') { if (this.t >= this.warm) { this.state = 'run'; this.t = 0; this.d = 0; this.seg = 0; } return null; }
    this.frames.push(dt * 1000); this.cpu.push(cpuMs); this.js.push(jsMs);
    this.draws.push(info.render.calls); this.tris.push(info.render.triangles);
    if (dt * 1000 >= 50) this.hitches.push({ t: +this.t.toFixed(2), ms: +(dt * 1000).toFixed(1) });
    this.d += this.speed * dt;
    if (this.t >= this.secs || this.d >= this.total) { this.state = 'done'; return this.result(info, extra); }
    return null;
  }
  result(info, extra) {
    const f = this.frames.slice().sort((a, b) => a - b), n = f.length;
    const q = p => f[Math.min(n - 1, Math.floor(p * n))];
    const worst = f.slice(Math.floor(n * 0.99)); const w = worst.reduce((a, b) => a + b, 0) / Math.max(1, worst.length);
    const c = this.cpu.slice().sort((a, b) => a - b), cq = p => c[Math.min(c.length - 1, Math.floor(p * c.length))];
    const sum = a => a.reduce((x, y) => x + y, 0);
    const total = sum(this.frames);
    return Object.assign({
      engine: 'three.js web', route: 'godot bench city route (Falls/Liberty Bridge -> Main St -> SRT -> Unity Park)',
      route_m: Math.round(Math.min(this.d, this.total)), duration_s: +(total / 1000).toFixed(1), warmup_s: this.warm, frames: n,
      fps_avg: +(1000 * n / total).toFixed(1), fps_1pct_low: +(1000 / w).toFixed(1),
      frame_ms: { p50: +q(0.5).toFixed(2), p95: +q(0.95).toFixed(2), p99: +q(0.99).toFixed(2), max: +f[n - 1].toFixed(2) },
      js_update_ms: (() => { const j = this.js.slice().sort((a, b) => a - b); return { avg: +(sum(j) / j.length).toFixed(2), p99: +j[Math.min(j.length - 1, Math.floor(0.99 * j.length))].toFixed(2), max: +j[j.length - 1].toFixed(2) }; })(),
      cpu_ms: { avg: +(sum(c) / c.length).toFixed(2), p99: +cq(0.99).toFixed(2), max: +c[c.length - 1].toFixed(2) },
      hitches_ge50ms: this.hitches.length, hitch_list: this.hitches.slice(0, 20),
      draw_calls: { avg: Math.round(sum(this.draws) / n), max: Math.max(...this.draws) },
      triangles: { avg: Math.round(sum(this.tris) / n), max: Math.max(...this.tris) },
      geometries: info.memory.geometries, textures: info.memory.textures, load_ms_to_first_frame: Math.round(this.loadMs),
    }, extra || {});
  }
}
