// Signalised junctions on Main St (world_builder.gd _junction_props / _main_signal_add): which junctions get signals, their cycle, and where the cantilever masts
// stand. Pure logic (no THREE) so the traffic sim and the headless check can use it; signalsview.js draws them.
// A junction is signalised when Main St runs through it (3+ drive arms, one or more Main St arms) and either an OSM signal point is within 35 m or two of its arms
// are primary / secondary / tertiary streets (two arterials meet). Cycle 30 s, offset per junction: Main St green 12, yellow 3, all red 1.5, cross green 9, yellow 3, all red 1.5.
export const CYCLE = { mainGreen: 12, yellow: 3, clear: 1.5, crossGreen: 9 };
const T = CYCLE.mainGreen + CYCLE.yellow + CYCLE.clear + CYCLE.crossGreen + CYCLE.yellow + CYCLE.clear;
export const RED = 0, YELLOW = 1, GREEN = 2;

export class SignalJunction {
  constructor(j, off) { this.j = j; this.off = off; this.x = j.x; this.z = j.z; }
  // main: Main St axis (true) or the cross streets
  state(main, now) {
    const t = (now + this.off) % T, C = CYCLE;
    if (main) return t < C.mainGreen ? GREEN : t < C.mainGreen + C.yellow ? YELLOW : RED;
    const a = C.mainGreen + C.yellow + C.clear;
    return t >= a && t < a + C.crossGreen ? GREEN : t >= a + C.crossGreen && t < a + C.crossGreen + C.yellow ? YELLOW : RED;
  }
}

export function buildSignals(net, osm) {
  const signals = new Map(), list = [];
  for (const j of net.junctions.values()) {
    // merge arms pointing the same way (a way passing through two junction vertices of one cluster)
    const arms = [];
    for (const a of j.arms) { const m = arms.find(b => b.fx * a.fx + b.fz * a.fz > 0.9 && (b.ri === a.ri || Math.hypot(b.vx - a.vx, b.vz - a.vz) < 26)); if (m) { if (a.main) m.main = true; continue; } arms.push({ ...a }); }
    const drive = arms.length, mainArms = arms.filter(a => a.main).length;
    if (drive < 3 || mainArms < 1) continue;
    const near = osm.some(q => Math.hypot(q[0] - j.x, q[1] - j.z) < 35);
    const major = arms.filter(a => a.cls <= 5).length;
    if (!near && major < 3) continue;
    const sj = new SignalJunction(j, ((Math.abs(Math.round(j.x * 7.3) * 31 + Math.round(j.z * 3.1)) % 300) / 10));
    sj.arms = arms.map(a => {
      let cross = 3;
      for (const b of arms) if (b !== a) cross = Math.max(cross, b.w / 2);
      const along = cross + 3.8, hw = a.w / 2 + 0.85;
      // mast on the right of the traffic driving in (f = -arm), cantilever arm across the carriageway: local +X = left of f, local +Z = f
      const fx = -a.fx, fz = -a.fz, rx = -fz, rz = fx;
      return { x: a.vx + a.fx * along + rx * hw, z: a.vz + a.fz * along + rz * hw, fx, fz, main: a.main, ri: a.ri };
    });
    signals.set(j.k, sj); list.push(sj);
  }
  return { signals, list };
}
