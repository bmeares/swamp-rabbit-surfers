// Storefront signs with real business names (game/world/storefront_sign.gdshader + storefront_signs_atlas, stylised): one fascia board per business on the facade of the building
// it stands in, facing the road (baked by tools/shops_data.py into shops.json `signs`: [name, x, z, nx, nz, halfWidth, y]). Cheap: a 4096 x 2048 canvas atlas of 170 name cells
// painted on demand (nearest 150 signs within 150 m, least-recently-needed cells recycled) and ONE dynamic merged quad mesh (1 draw call), rebuilt when the rider moves 25 m or
// every 1.5 s while a tile streams in. Signs only appear once their tile exists, so it keeps working as the world grows.
import * as THREE from 'three';

export const CW = 384, CH = 120, COLS = 10, ROWS = 17, AW = CW * COLS, AH = CH * ROWS, CELLS = COLS * ROWS, CAP = 150, RANGE = 150, ASPECT = CW / CH;
// board, text, trim: deep, tasteful shopfront colours
const PALS = [['#21414a', '#f5ecd6', '#d9b45f'], ['#5a2a2c', '#f7ead2', '#e0b46a'], ['#2f3d30', '#f1ead2', '#cfae62'], ['#2a2f47', '#f2eddc', '#d8b565'], ['#3a2e27', '#f4e8cf', '#d2a75a'],
  ['#1e2023', '#f3ecd8', '#d9b55e'], ['#493a20', '#f6ecd2', '#e6c375'], ['#552f4a', '#f5e9d6', '#dcb168'], ['#1f4a44', '#f4ecd8', '#e2bb68'], ['#7a3b2a', '#f7ecd7', '#f0cc80']];
const hash = (s) => { let h = 2166136261; for (let i = 0; i < s.length; i++) { h ^= s.charCodeAt(i); h = Math.imul(h, 16777619); } return h >>> 0; };
export const boardSize = (name, half) => { const w = Math.max(2.6, Math.min(half * 2, 2.6 + 0.1 * name.length)); return [w, w / ASPECT]; };

// paint one cell (also used by the tests): the board, an inset gold rule, the name in one or two lines
export function paintSign(g, name, x0, y0) {
  const pal = PALS[hash(name) % PALS.length]; g.save(); g.beginPath(); g.rect(x0, y0, CW, CH); g.clip();
  g.fillStyle = pal[0]; g.fillRect(x0, y0, CW, CH);
  const gr = g.createLinearGradient(0, y0, 0, y0 + CH); gr.addColorStop(0, 'rgba(255,255,255,.10)'); gr.addColorStop(0.5, 'rgba(255,255,255,0)'); gr.addColorStop(1, 'rgba(0,0,0,.22)'); g.fillStyle = gr; g.fillRect(x0, y0, CW, CH);
  g.strokeStyle = pal[2]; g.globalAlpha = 0.85; g.lineWidth = 3; g.strokeRect(x0 + 12, y0 + 12, CW - 24, CH - 24); g.globalAlpha = 0.4; g.lineWidth = 1.5; g.strokeRect(x0 + 18, y0 + 18, CW - 36, CH - 36); g.globalAlpha = 1;
  const t = name.toUpperCase().replace(/\s*&\s*/g, ' & '), font = (px) => `700 ${px}px Fraunces, "Iowan Old Style", Georgia, serif`, maxW = CW - 70;
  g.textAlign = 'center'; g.textBaseline = 'middle'; g.fillStyle = pal[1]; try { g.letterSpacing = '2px'; } catch { /* old engines */ }
  let px = 50; g.font = font(px);
  while (g.measureText(t).width > maxW && px > 30) { px -= 2; g.font = font(px); }
  if (g.measureText(t).width <= maxW) g.fillText(t, x0 + CW / 2, y0 + CH / 2 + 2);
  else {
    const w = t.split(' '); let best = 1, bd = 1e9; for (let i = 1; i < w.length; i++) { const a = w.slice(0, i).join(' ').length, b = w.slice(i).join(' ').length; if (Math.abs(a - b) < bd) { bd = Math.abs(a - b); best = i; } }
    const l1 = w.slice(0, best).join(' '), l2 = w.slice(best).join(' '); px = 40; g.font = font(px);
    while (Math.max(g.measureText(l1).width, g.measureText(l2).width) > maxW && px > 18) { px -= 2; g.font = font(px); }
    g.fillText(l1, x0 + CW / 2, y0 + CH / 2 - px * 0.5 + 2); g.fillText(l2, x0 + CW / 2, y0 + CH / 2 + px * 0.55 + 2);
  }
  g.restore();
}

export class Signs {
  constructor(S, list) {
    this.S = S; this.list = list.map(a => { const [w, h] = boardSize(a[0], a[5]); return { name: a[0], x: a[1], z: a[2], nx: a[3], nz: a[4], y: a[6], w, h }; });
    this.grid = new Map(); this.list.forEach((s, i) => { const k = Math.floor(s.x / 64) + ':' + Math.floor(s.z / 64); (this.grid.get(k) || this.grid.set(k, []).get(k)).push(i); });
    this.cells = new Map(); this.free = Array.from({ length: CELLS }, (_, i) => CELLS - 1 - i); this.px = 1e9; this.pz = 1e9; this.t = 0; this.drawn = 0; this.stat = { painted: 0, rebuilds: 0 };
    const cv = this.cv = document.createElement('canvas'); cv.width = AW; cv.height = AH; this.g = cv.getContext('2d');
    const tex = this.tex = new THREE.CanvasTexture(cv); tex.colorSpace = THREE.SRGBColorSpace; tex.anisotropy = 4; tex.generateMipmaps = true; tex.minFilter = THREE.LinearMipmapLinearFilter;
    const geo = this.geo = new THREE.BufferGeometry(), n = CAP * 4;
    this.P = new Float32Array(n * 3); this.U = new Float32Array(n * 2); this.N = new Float32Array(n * 3); const idx = new Uint16Array(CAP * 6);
    for (let i = 0; i < CAP; i++) idx.set([i * 4, i * 4 + 1, i * 4 + 2, i * 4, i * 4 + 2, i * 4 + 3], i * 6);
    for (const [k, a] of [['position', this.P], ['uv', this.U], ['normal', this.N]]) { const at = new THREE.BufferAttribute(a, k === 'uv' ? 2 : 3); at.setUsage(THREE.DynamicDrawUsage); geo.setAttribute(k, at); }
    geo.setIndex(new THREE.BufferAttribute(idx, 1)); geo.setDrawRange(0, 0);
    this.mat = new THREE.MeshBasicMaterial({ map: tex, fog: true, polygonOffset: true, polygonOffsetFactor: -2, polygonOffsetUnits: -2 });
    this.mesh = new THREE.Mesh(geo, this.mat); this.mesh.frustumCulled = false; this.mesh.name = 'storefront-signs'; this.mesh.renderOrder = 1; S.scene.add(this.mesh);
    if (document.fonts && document.fonts.load) document.fonts.load('700 40px Fraunces').then(() => { this.cells.clear(); this.free = Array.from({ length: CELLS }, (_, i) => CELLS - 1 - i); this.t = 0; this.px = 1e9; }).catch(() => {});
  }
  cell(i, keep) {
    let c = this.cells.get(i); if (c !== undefined) return c;
    if (!this.free.length) { for (const [k, v] of this.cells) if (!keep.has(k)) { this.cells.delete(k); this.free.push(v); break; } if (!this.free.length) return -1; }
    c = this.free.pop(); this.cells.set(i, c); paintSign(this.g, this.list[i].name, (c % COLS) * CW, Math.floor(c / COLS) * CH); this.tex.needsUpdate = true; this.stat.painted++; return c;
  }
  update(dt, px, pz, night = 0) {
    const d = 0.82 + 0.18 * night; this.mat.color.setRGB(d, d, d);
    this.t -= dt; if (this.t > 0 && Math.hypot(px - this.px, pz - this.pz) < 25) return; this.t = 1.5; this.px = px; this.pz = pz; this.rebuild(px, pz);
  }
  rebuild(px, pz) {
    const W = this.S.world, hf = this.S.hf, near = [], r = Math.ceil(RANGE / 64);
    const cx = Math.floor(px / 64), cz = Math.floor(pz / 64);
    for (let i = -r; i <= r; i++) for (let j = -r; j <= r; j++) for (const k of this.grid.get((cx + i) + ':' + (cz + j)) || []) { const s = this.list[k], d = Math.hypot(s.x - px, s.z - pz); if (d < RANGE && W.tileAt(s.x, s.z)) near.push([d, k]); }
    near.sort((a, b) => a[0] - b[0]); if (near.length > CAP) near.length = CAP;
    const keep = new Set(near.map(a => a[1])); let n = 0; this.stat.rebuilds++;
    for (const [, k] of near) {
      const s = this.list[k], c = this.cell(k, keep); if (c < 0) continue;
      const y = s.y + hf.at(s.x, s.z), ox = s.x + s.nx * 0.07, oz = s.z + s.nz * 0.07, rx = s.nz, rz = -s.nx, hw = s.w / 2, hh = s.h / 2;
      const u0 = ((c % COLS) * CW + 3) / AW, u1 = ((c % COLS) * CW + CW - 3) / AW, v1 = 1 - (Math.floor(c / COLS) * CH + 3) / AH, v0 = 1 - (Math.floor(c / COLS) * CH + CH - 3) / AH;
      const P = this.P, U = this.U, N = this.N, o = n * 4;
      const set = (q, sx, sy, u, v) => { P.set([ox + rx * hw * sx, y + hh * sy, oz + rz * hw * sx], (o + q) * 3); U[(o + q) * 2] = u; U[(o + q) * 2 + 1] = v; N.set([s.nx, 0, s.nz], (o + q) * 3); };
      set(0, -1, -1, u0, v0); set(1, 1, -1, u1, v0); set(2, 1, 1, u1, v1); set(3, -1, 1, u0, v1); n++;
    }
    this.drawn = n; this.geo.setDrawRange(0, n * 6);
    for (const k of ['position', 'uv', 'normal']) this.geo.attributes[k].needsUpdate = true;
    this.geo.computeBoundingSphere();
  }
}
