// Water query over the streamed tiles' water meshes (river ribbons + ponds are real triangles at their own surface height).
// waterAt(x,z) -> { kind:'none'|'water'|'drop', surface, depth, cx, cz } ; depth = surface - terrain. Steep triangles (the stepped falls
// cascade) and a disc around the falls are 'drop': never swimmable ("never above a drop", swim.gd).
const T = 256, CELL = 16, N = T / CELL;
const key = (tx, tz) => tx + '_' + tz;
export const DROP_SLOPE = 0.10;         // rise/run of a water triangle above which it is a cascade
// reedy_river_falls landmark. Terrain-build specific: the river surface runs ~0.2..0.9 m above the lip (z<-10), falls ~13 m over z -10..90 and the lower pool sits at
// about -12.9. Water within r of the landmark and higher than `above` (the cascade + the reach upstream of the lip) is never swimmable ("never above a drop").
export const FALLS = { x: 21, z: 75.6, r: 190, above: -12.0, core: 46 };

export class WaterIndex {
  constructor(hf, waterMaterial, opts = {}) {
    this.hf = hf; this.mat = waterMaterial; this.tiles = new Map(); this.falls = opts.falls || FALLS;
    this.flow = [0, 0];
  }
  // index one tile record (t.group holds the water mesh). Safe to call with any tile; tiles without water are cheap.
  addTile(t) {
    const mesh = t.group?.children?.find(c => c.material === this.mat);
    if (!mesh) return;
    this.addArrays(t.tx, t.tz, mesh.geometry.attributes.position.array);
  }
  // pos: non-indexed triangle list (x,y,z per vertex)
  addArrays(tx, tz, pos) {
    const x0 = tx * T, z0 = tz * T, cells = new Array(N * N), tris = [];
    for (let i = 0; i + 8 < pos.length; i += 9) {
      const ax = pos[i], ay = pos[i + 1], az = pos[i + 2], bx = pos[i + 3], by = pos[i + 4], bz = pos[i + 5], cx = pos[i + 6], cy = pos[i + 7], cz = pos[i + 8];
      const det = (bz - cz) * (ax - cx) + (cx - bx) * (az - cz);
      if (Math.abs(det) < 1e-9) continue;
      // plane y = ay + gx*(x-ax) + gz*(z-az)
      const ux = bx - ax, uy = by - ay, uz = bz - az, vx = cx - ax, vy = cy - ay, vz = cz - az;
      const d2 = ux * vz - uz * vx;
      const gx = (uy * vz - uz * vy) / d2, gz = (ux * vy - uy * vx) / d2;
      const id = tris.length; tris.push({ ax, ay, az, bx, bz, cx, cz, gx, gz, det, slope: Math.hypot(gx, gz) });
      const minx = Math.min(ax, bx, cx), maxx = Math.max(ax, bx, cx), minz = Math.min(az, bz, cz), maxz = Math.max(az, bz, cz);
      const i0 = Math.max(0, Math.floor((minx - x0) / CELL)), i1 = Math.min(N - 1, Math.floor((maxx - x0) / CELL));
      const j0 = Math.max(0, Math.floor((minz - z0) / CELL)), j1 = Math.min(N - 1, Math.floor((maxz - z0) / CELL));
      for (let j = j0; j <= j1; j++) for (let k = i0; k <= i1; k++) (cells[j * N + k] ||= []).push(id);
    }
    this.tiles.set(key(tx, tz), { x0, z0, cells, tris });
  }
  delTile(t) { this.tiles.delete(key(t.tx, t.tz)); }
  // raw surface hit: { y, slope, gx, gz } or null
  surfaceAt(x, z) {
    const tx = Math.floor(x / T), tz = Math.floor(z / T), t = this.tiles.get(key(tx, tz)); if (!t) return null;
    const c = t.cells[Math.floor((z - t.z0) / CELL) * N + Math.floor((x - t.x0) / CELL)]; if (!c) return null;
    let best = null;
    for (const id of c) {
      const q = t.tris[id];
      const l1 = ((q.bz - q.cz) * (x - q.cx) + (q.cx - q.bx) * (z - q.cz)) / q.det;
      const l2 = ((q.cz - q.az) * (x - q.cx) + (q.ax - q.cx) * (z - q.cz)) / q.det;
      const l3 = 1 - l1 - l2;
      if (l1 < -1e-4 || l2 < -1e-4 || l3 < -1e-4) continue;
      const y = q.ay + q.gx * (x - q.ax) + q.gz * (z - q.az);
      if (!best || y > best.y) best = { y, slope: q.slope, gx: q.gx, gz: q.gz };
    }
    return best;
  }
  // distance (m) from (x,z) to the nearest shore (16 rays, 0.5 m steps + bisection, capped at max)
  edgeDist(x, z, max = 8, tmp = {}) {
    let best = max;
    for (let k = 0; k < 16; k++) {
      const a = k * Math.PI / 8, c = Math.cos(a), s = Math.sin(a);
      for (let r = 0.5; r - 0.5 < best; r += 0.5) {
        if (this.waterAt(x + c * r, z + s * r, tmp).kind === 'none') {   // first bank sample: bisect back to the shore (a drop is not a bank: the swimmer is held at it, not shoaled)
          let lo = r - 0.5, hi = r; for (let i = 0; i < 3; i++) { const m = (lo + hi) / 2; if (this.waterAt(x + c * m, z + s * m, tmp).kind === 'none') hi = m; else lo = m; }
          if (hi < best) best = hi; break;
        }
      }
    }
    return best;
  }
  // swim depth model (game/interact/swim.gd: shoaling toward the banks). The web terrain's river bed sits at the surface, so depth is synthetic:
  // 0.5 m of depth per metre from the bank, at most 2.5 m. Swimmable where deeper than SWIM_DEPTH.
  depthAt(x, z, tmp) { const q = this.waterAt(x, z, tmp); if (q.kind !== 'water') return 0; return Math.min(2.5, this.edgeDist(x, z, 6, {}) * 0.5); }
  waterAt(x, z, out = {}) {
    out.kind = 'none'; out.surface = -Infinity; out.depth = 0; out.cx = 0; out.cz = 0;
    const s = this.surfaceAt(x, z); if (!s) return out;
    const f = this.falls, dx = x - f.x, dz = z - f.z;
    out.surface = s.y; out.depth = s.y - this.hf.at(x, z);
    const d2 = dx * dx + dz * dz;
    if (s.slope > DROP_SLOPE || d2 < f.core * f.core || (d2 < f.r * f.r && s.y > f.above)) { out.kind = 'drop'; return out; }
    out.kind = 'water';
    // gentle downstream drift along the surface fall line
    const l = Math.hypot(s.gx, s.gz); if (l > 1e-4) { out.cx = -s.gx / l * 0.3; out.cz = -s.gz / l * 0.3; }
    return out;
  }
}
