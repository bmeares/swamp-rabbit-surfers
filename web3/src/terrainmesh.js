// Terrain grid patch (positions, normals, aerial uv) sampled from the shared Heightfield.
export function terrainPatch(hf, x0, z0, n, step, aer, drop = 0) {
  const nv = (n + 1) * (n + 1);
  const pos = new Float32Array(nv * 3), nor = new Float32Array(nv * 3), uv = new Float32Array(nv * 2);
  const nn = [0, 1, 0];
  let k = 0;
  const aw = aer.w * aer.px, ah = aer.h * aer.px;
  for (let j = 0; j <= n; j++) for (let i = 0; i <= n; i++) {
    const x = x0 + i * step, z = z0 + j * step;
    pos[k * 3] = x; pos[k * 3 + 1] = hf.at(x, z) - drop; pos[k * 3 + 2] = z;
    hf.normal(x, z, nn);
    nor[k * 3] = nn[0]; nor[k * 3 + 1] = nn[1]; nor[k * 3 + 2] = nn[2];
    uv[k * 2] = (x - aer.x0) / aw; uv[k * 2 + 1] = (z - aer.z0) / ah;
    k++;
  }
  return { pos, nor, uv };
}
const idxCache = {};
export function gridIndex(n) {
  if (idxCache[n]) return idxCache[n];
  const idx = new Uint16Array(n * n * 6);
  let k = 0;
  for (let j = 0; j < n; j++) for (let i = 0; i < n; i++) {
    const a = j * (n + 1) + i, b = a + 1, c = a + n + 1, d = c + 1;
    // CCW seen from +y (x east, z south): a -> c -> b
    idx[k++] = a; idx[k++] = c; idx[k++] = b; idx[k++] = b; idx[k++] = c; idx[k++] = d;
  }
  return (idxCache[n] = idx);
}
