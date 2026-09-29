// DOM overlays owned by the travel modes: the held-Tab vehicle picker (game/ui/vehicle_selector.gd), stamina / fuel arcs, plane
// instruments (throttle, airspeed, gear, landings / crashes) and short toasts. Injected by JS, nothing to edit in index.html.
import { NAMES } from './physics.js';

const ICON = {
  walk: '<circle cx="17" cy="4" r="3"/><path d="M17 8l-2 9-7 9M15 17l8 7M17 10l-9 5M17 10l8 5"/>',
  bike: '<circle cx="6" cy="20" r="5"/><circle cx="27" cy="20" r="5"/><path d="M6 20l6-10 7 10H6M23 10l4 10M23 10l-1-4M10 8h6"/>',
  ebike: '<circle cx="6" cy="20" r="5"/><circle cx="27" cy="20" r="5"/><path d="M6 20l6-10 7 10H6M23 10l4 10M23 10l-1-4M10 8h6"/><path class="g" d="M18 0l-3 5h4l-3 5"/>',
  trishaw: '<circle cx="6" cy="20" r="5"/><circle cx="27" cy="20" r="5"/><path d="M6 20l6-10 7 10H6M23 10l4 10M10 8h6"/><rect x="1" y="3" width="10" height="10"/>',
  skates: '<path d="M8 3v14h18l-1-5-9-2V3z"/><circle cx="8" cy="23" r="2.5"/><circle cx="15" cy="23" r="2.5"/><circle cx="22" cy="23" r="2.5"/>',
  jetpack: '<rect x="6" y="3" width="7" height="17"/><rect x="20" y="3" width="7" height="17"/><path d="M13 9h7"/><path class="g" d="M9.5 22v6M23.5 22v6"/>',
  plane: '<path d="M16 0l3 12 12 6v3l-12-4v6l5 4H8l5-4v-6L1 21v-3l12-6z" fill="currentColor"/>',
};
const CSS = `
#vp{position:fixed;inset:0;background:#0d0906ad;display:none;align-items:center;justify-content:center;z-index:40}
#vp.on{display:flex}
#vp .box{width:340px;background:#2b2118ee;border:1px solid #d8a85a88;border-radius:12px;padding:14px 16px;color:#f4e6cd;font-family:system-ui,sans-serif;box-shadow:0 10px 40px #000a}
#vp h2{margin:0;text-align:center;font-size:22px;letter-spacing:1px;font-weight:600}
#vp p{margin:4px 0 10px;text-align:center;font-size:13px;opacity:.75}
#vp button{display:flex;align-items:center;gap:12px;width:100%;height:40px;margin:3px 0;padding:0 12px;border-radius:8px;border:1px solid #d8a85a44;background:#3a2d20;color:inherit;font:15px system-ui;text-align:left;cursor:pointer}
#vp button.sel{background:#5a4326;border-color:#ffd990;color:#ffd990}
#vp button:disabled{opacity:.4;cursor:default}
#vp svg{width:32px;height:28px;fill:none;stroke:currentColor;stroke-width:1.6;stroke-linecap:round;stroke-linejoin:round}
#vp svg .g{stroke:#ffd990}
#gauge{position:fixed;left:50%;bottom:22px;transform:translateX(-50%);width:200px;height:7px;background:#0006;border-radius:4px;display:none;pointer-events:none;overflow:hidden}
#gauge i{display:block;height:100%;width:100%;background:#e8c547}
#gauge.fuel i{background:#5fb3e0}
#plane{position:fixed;left:50%;bottom:40px;transform:translateX(-50%);display:none;background:#0008;padding:6px 14px;border-radius:12px;font:12px ui-monospace,monospace;color:#fff;white-space:pre;text-align:center;pointer-events:none}
#modetoast{position:fixed;left:50%;top:14%;transform:translateX(-50%);background:#000b;color:#fff;padding:8px 16px;border-radius:14px;font:600 14px system-ui;opacity:0;transition:opacity .4s;pointer-events:none;z-index:41}`;

export class ModeUI {
  constructor(player) {
    this.player = player; this.open = false; this.sel = 0; this.choices = []; this.toastT = 0; this.gaugeV = -1;
    const st = document.createElement('style'); st.textContent = CSS; document.head.appendChild(st);
    const mk = (id, tag = 'div', par = document.body) => { const e = document.createElement(tag); e.id = id; par.appendChild(e); return e; };
    this.el = mk('vp'); this.el.innerHTML = '<div class="box"><h2>CHOOSE YOUR RIDE</h2><p>Release Tab to select &bull; arrows or click</p><div id="vprows"></div></div>';
    this.rows = this.el.querySelector('#vprows');
    this.gauge = mk('gauge'); this.gauge.innerHTML = '<i></i>'; this.bar = this.gauge.firstChild;
    this.plane = mk('plane'); this.toastEl = mk("modetoast");
    const hint = document.getElementById('hint');
    if (hint) hint.innerHTML = 'WASD / arrows move &middot; drag mouse / Q,E look &middot; Space jump / power &middot; Shift sprint &middot; B bell &middot; Tab next ride (hold: picker) &middot; 1-7 pick ride &middot; N time of day &middot; F3 stats';
    this.el.addEventListener('pointerdown', (e) => { if (e.target === this.el) this.close(); });
  }
  openPicker(choices) {
    this.choices = choices; this.sel = Math.max(0, choices.findIndex(c => c.current));
    this.rows.innerHTML = '';
    choices.forEach((c, i) => {
      const b = document.createElement('button'); b.disabled = !c.available;
      b.innerHTML = `<svg viewBox="0 0 32 28">${ICON[c.id]}</svg><span>${NAMES[c.id]}${c.available ? '' : '  (locked, free play)'}</span>`;
      b.onclick = () => { this.sel = i; this.player.pickVehicle(c.id); };
      b.onpointerenter = () => { if (c.available) { this.sel = i; this.hl(); } };
      this.rows.appendChild(b);
    });
    this.open = true; this.el.classList.add('on'); this.hl();
  }
  hl() { [...this.rows.children].forEach((b, i) => b.classList.toggle('sel', i === this.sel)); }
  close() { this.open = false; this.el.classList.remove('on'); }
  selectedId() { return this.choices[this.sel]?.id || ''; }
  nav(step) {
    for (let o = 1; o <= this.choices.length; o++) { const i = (this.sel + o * step + this.choices.length * 4) % this.choices.length; if (this.choices[i].available) { this.sel = i; break; } }
    this.hl();
  }
  toast(msg, secs = 2.6) { this.toastEl.textContent = msg; this.toastEl.style.opacity = 1; this.toastT = secs; }
  update(dt, s) {
    if (this.toastT > 0 && (this.toastT -= dt) <= 0) this.toastEl.style.opacity = 0;
    // stamina (sprint modes) / fuel (jetpack, not in free play): a thin arc while not full
    let v = 1, kind = 'stam';
    if (s.mode === 'jetpack') { if (!s.freePlay) { v = s.fuel; kind = 'fuel'; } } else if (s.mode !== 'plane') v = s.stamina;
    const show = v < 0.999;
    if (show !== this._gs || Math.abs(v - this.gaugeV) > 0.004 || kind !== this._gk) {
      this.gauge.style.display = show ? 'block' : 'none'; this.gauge.className = kind === 'fuel' ? 'fuel' : ''; this.bar.style.width = (v * 100) + '%';
      this.gaugeV = v; this._gs = show; this._gk = kind;
    }
    if (s.mode === 'plane') {
      const t = `THR ${'|'.repeat(Math.round(s.thr * 20)).padEnd(20, '.')} ${(s.thr * 100).toFixed(0)}%\n`
        + `${(s.speed * 3.6).toFixed(0)} km/h  ALT ${s.height.toFixed(0)} m  GEAR ${s.gearDown ? 'DOWN' : 'UP'}${s.onFloor ? '  ON GROUND' : ''}\n`
        + `landings ${s.landings}  crashes ${s.crashes}`;
      if (t !== this._pt) { this.plane.textContent = t; this._pt = t; }
      this.plane.style.display = 'block';
    } else if (this.plane.style.display !== 'none') this.plane.style.display = 'none';
  }
}
