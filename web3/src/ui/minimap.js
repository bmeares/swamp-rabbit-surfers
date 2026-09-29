// Minimap + full map overlay renderer (2D canvas). World frame: +x east, +z south (screen down); heading 0 = north (-z).
// Shows the SRT route, landmarks (labelled on the full map), and the rider arrow. The minimap is hidden by default on phones.
const TAU = Math.PI * 2;

export class MapView {
  constructor(canvas, meta, data) {
    this.data = data || {}; this.c = canvas; this.g = canvas.getContext('2d'); this.meta = meta;
    this.lm = (meta.landmarks || []).filter((l, i, a) => a.findIndex(o => o.x === l.x && o.z === l.z) === i);
    this.cx = 0; this.cz = 0; this.scale = 1; this.dpr = 1;
  }
  resize() {
    const r = this.c.getBoundingClientRect(), d = Math.min(window.devicePixelRatio || 1, 2);
    const w = Math.max(2, Math.round(r.width * d)), h = Math.max(2, Math.round(r.height * d));
    if (this.c.width !== w || this.c.height !== h) { this.c.width = w; this.c.height = h; }
    this.dpr = d; return [w, h];
  }
  // px,pz: rider; radius: metres from centre to the nearest edge; opts: {rotate, yaw, center:[x,z], big}
  draw(px, pz, heading, radius, opts = {}) {
    const g = this.g, [w, h] = this.resize(), s = Math.min(w, h) / 2 / radius;
    const cx = opts.center ? opts.center[0] : px, cz = opts.center ? opts.center[1] : pz;
    const rot = opts.rotate ? -(opts.yaw || 0) : 0, cr = Math.cos(rot), sr = Math.sin(rot);
    const X = (x, z) => { const dx = x - cx, dz = z - cz; return w / 2 + (dx * cr - dz * sr) * s; };
    const Y = (x, z) => { const dx = x - cx, dz = z - cz; return h / 2 + (dx * sr + dz * cr) * s; };
    g.clearRect(0, 0, w, h);
    const bg = g.createRadialGradient(w / 2, h / 2, 0, w / 2, h / 2, Math.max(w, h) * 0.7);
    bg.addColorStop(0, '#3b4a33'); bg.addColorStop(1, '#27321f'); g.fillStyle = bg; g.fillRect(0, 0, w, h);
    // faint 100 m / 500 m grid
    const step = radius > 900 ? 500 : 100; g.strokeStyle = 'rgba(247,235,212,.07)'; g.lineWidth = 1; g.beginPath();
    const gx0 = Math.floor((cx - radius * 2) / step) * step, gx1 = cx + radius * 2;
    for (let x = gx0; x < gx1; x += step) { g.moveTo(X(x, cz - radius * 2), Y(x, cz - radius * 2)); g.lineTo(X(x, cz + radius * 2), Y(x, cz + radius * 2)); }
    for (let z = Math.floor((cz - radius * 2) / step) * step; z < cz + radius * 2; z += step) { g.moveTo(X(cx - radius * 2, z), Y(cx - radius * 2, z)); g.lineTo(X(cx + radius * 2, z), Y(cx + radius * 2, z)); }
    g.stroke();
    const D = this.data, view = [cx - radius * 1.5, cz - radius * 1.5, cx + radius * 1.5, cz + radius * 1.5];
    const inView = b => !(b[2] < view[0] || b[0] > view[2] || b[3] < view[1] || b[1] > view[3]);
    g.lineJoin = g.lineCap = 'round';
    // parks (soft green), neighbourhood borders + names (full map only)
    for (const p of D.places || []) {
      if (!inView(p.b)) continue;
      if (p.k === 1 && !opts.big) continue;
      g.beginPath(); for (const r of p.r) { r.forEach(([x, z], i) => i ? g.lineTo(X(x, z), Y(x, z)) : g.moveTo(X(x, z), Y(x, z))); g.closePath(); }
      if (p.k === 0) { g.fillStyle = 'rgba(96,142,84,.55)'; g.fill(); } else { g.strokeStyle = 'rgba(247,235,212,.16)'; g.lineWidth = this.dpr; g.stroke(); }
    }
    // bike lanes, then the Swamp Rabbit Trail
    g.strokeStyle = 'rgba(232,196,138,.32)'; g.lineWidth = 1.2 * this.dpr; g.beginPath();
    for (const l of D.lanes || []) { const a = l[0]; if (a[0] < view[0] || a[0] > view[2] || a[1] < view[1] || a[1] > view[3]) continue; l.forEach(([x, z], i) => i ? g.lineTo(X(x, z), Y(x, z)) : g.moveTo(X(x, z), Y(x, z))); }
    g.stroke();
    for (const [w, col] of [[(opts.big ? 5.2 : 4.8), 'rgba(20,12,8,.75)'], [(opts.big ? 2.8 : 2.6), '#f0cf94']]) {
      g.strokeStyle = col; g.lineWidth = w * this.dpr; g.beginPath();
      for (const l of D.trail || []) l.forEach(([x, z], i) => i ? g.lineTo(X(x, z), Y(x, z)) : g.moveTo(X(x, z), Y(x, z)));
      g.stroke();
    }
    if (opts.loop && opts.loop.length > 1) {   // the Three Parks Loop (R), a dashed white line over the trail
      g.setLineDash([7 * this.dpr, 6 * this.dpr]); g.strokeStyle = '#fffaf0'; g.lineWidth = 2 * this.dpr; g.beginPath();
      opts.loop.forEach((p, i) => i ? g.lineTo(X(p.x, p.z), Y(p.x, p.z)) : g.moveTo(X(p.x, p.z), Y(p.x, p.z))); g.stroke(); g.setLineDash([]);
    }
    if (opts.big) {   // neighbourhood names
      g.font = `600 ${11 * this.dpr}px "Source Sans 3", system-ui, sans-serif`; g.textAlign = 'center'; g.fillStyle = 'rgba(247,235,212,.5)';
      for (const p of D.places || []) if (p.k === 1 && inView(p.b) && radius < 2600) g.fillText(p.n.toUpperCase(), X((p.b[0] + p.b[2]) / 2, (p.b[1] + p.b[3]) / 2), Y((p.b[0] + p.b[2]) / 2, (p.b[1] + p.b[3]) / 2));
    }
    // landmarks
    const fs = (opts.big ? 13 : 10) * this.dpr; g.font = `600 ${fs}px "Source Sans 3", system-ui, sans-serif`; g.textAlign = 'center'; const taken = [];
    for (const l of this.lm) {
      const x = X(l.x, l.z), y = Y(l.x, l.z); if (x < -20 || y < -20 || x > w + 20 || y > h + 20) continue;
      g.fillStyle = '#f7ebd4'; g.strokeStyle = '#2a1a0c'; g.lineWidth = 1.5 * this.dpr; g.beginPath(); g.arc(x, y, 3.2 * this.dpr, 0, TAU); g.fill(); g.stroke();
      if (opts.big) {   // labels never overlap: a label that would land on an earlier one is skipped
        const tw = g.measureText(l.name).width, r = [x - tw / 2 - 3, y - 7 * this.dpr - fs, x + tw / 2 + 3, y - 4 * this.dpr];
        if (taken.some(t => !(r[2] < t[0] || r[0] > t[2] || r[3] < t[1] || r[1] > t[3]))) continue;
        taken.push(r); g.lineWidth = 3 * this.dpr; g.strokeStyle = 'rgba(20,12,8,.85)'; g.strokeText(l.name, x, y - 7 * this.dpr); g.fillStyle = '#ffdea3'; g.fillText(l.name, x, y - 7 * this.dpr);
      }
    }
    // rider arrow
    const ax = X(px, pz), ay = Y(px, pz), a = heading + rot;
    g.save(); g.translate(ax, ay); g.rotate(a); const r = (opts.big ? 9 : 7) * this.dpr;
    g.fillStyle = '#ffdea3'; g.strokeStyle = '#2a1a0c'; g.lineWidth = 1.6 * this.dpr; g.beginPath(); g.moveTo(0, -r * 1.3); g.lineTo(r * 0.85, r); g.lineTo(0, r * 0.45); g.lineTo(-r * 0.85, r); g.closePath(); g.fill(); g.stroke(); g.restore();
    // north mark
    const nx = w / 2 + Math.sin(-rot) * (Math.min(w, h) / 2 - 12 * this.dpr), ny = h / 2 - Math.cos(-rot) * (Math.min(w, h) / 2 - 12 * this.dpr);
    g.fillStyle = '#e0ad6b'; g.font = `700 ${11 * this.dpr}px "Source Sans 3", system-ui, sans-serif`; g.fillText('N', nx, ny + 4 * this.dpr);
    this.last = { s, cx, cz, w, h, cr, sr };
  }
}
