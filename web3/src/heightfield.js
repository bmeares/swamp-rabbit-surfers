// Heightfield decoded from public/data/terrain.bin (gzip of W3H1 header + u16 grid). Shared by main thread and workers.
export async function gunzip(buf) {
  const u = new Uint8Array(buf);
  if (u[0] !== 0x1f || u[1] !== 0x8b) return buf;   // server already decoded it
  const ds = new DecompressionStream('gzip');
  const stream = new Blob([buf]).stream().pipeThrough(ds);
  return await new Response(stream).arrayBuffer();
}

export class Heightfield {
  static async load(url) {
    const r = await fetch(url);
    const raw = await gunzip(await r.arrayBuffer());
    const dv = new DataView(raw);
    const w = dv.getUint32(4, true), h = dv.getUint32(8, true);
    const gx0 = dv.getFloat32(12, true), gz0 = dv.getFloat32(16, true), step = dv.getFloat32(20, true);
    const lo = dv.getFloat32(24, true), hi = dv.getFloat32(28, true);
    const q = new Uint16Array(raw, 36, w * h);
    const data = new Float32Array(w * h);
    const k = (hi - lo) / 65535;
    for (let i = 0; i < data.length; i++) data[i] = lo + q[i] * k;
    return new Heightfield(data, w, h, gx0, gz0, step);
  }
  constructor(data, w, h, gx0, gz0, step) {
    Object.assign(this, { data, w, h, gx0, gz0, step });
  }
  // bilinear height (m above the Liberty Bridge ground) at world x,z
  at(x, z) {
    let fx = (x - this.gx0) / this.step, fz = (z - this.gz0) / this.step;
    if (fx < 0) fx = 0; else if (fx > this.w - 1.001) fx = this.w - 1.001;
    if (fz < 0) fz = 0; else if (fz > this.h - 1.001) fz = this.h - 1.001;
    const ix = fx | 0, iz = fz | 0, tx = fx - ix, tz = fz - iz, w = this.w, d = this.data;
    const i = iz * w + ix;
    const a = d[i], b = d[i + 1], c = d[i + w], e = d[i + w + 1];
    return (a + (b - a) * tx) * (1 - tz) + (c + (e - c) * tx) * tz;
  }
  normal(x, z, out) {
    const e = 2.0;
    const dx = this.at(x + e, z) - this.at(x - e, z), dz = this.at(x, z + e) - this.at(x, z - e);
    const l = Math.hypot(dx, 2 * e, dz);
    out[0] = -dx / l; out[1] = 2 * e / l; out[2] = -dz / l;
  }
}
