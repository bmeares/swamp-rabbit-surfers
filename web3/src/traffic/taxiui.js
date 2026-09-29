// The Bike Taxi phone (pedicab.gd toggle_phone): C or the pause menu row opens a list of the 10 nearest landmarks (150 m .. 5 km) with the fare, tap / click one to call the
// nearest roaming cab. Touch friendly (>= 48 px rows), themed with the UI's variables (ui/ui.css), closes with Esc / C / Close.
const CSS = `
#tx-phone{position:fixed;left:50%;top:50%;transform:translate(-50%,-50%);z-index:26;width:min(24em,92vw);max-height:80vh;overflow:auto;background:var(--panel,rgb(18 11 8/.88));color:var(--c-text,#f7ebd4);
 border:1px solid rgb(255 222 163/.22);border-radius:16px;box-shadow:0 10px 40px rgb(0 0 0/.45);padding:1.1em 1.2em;font:16px/1.3 var(--font,system-ui,sans-serif);pointer-events:auto;display:none;backdrop-filter:blur(6px)}
#tx-phone h2{margin:0 0 .15em;font:600 1.35em var(--serif,Georgia,serif);color:var(--c-gold,#ffdea3)}
#tx-phone .sub{font-size:.85em;opacity:.75;margin-bottom:.7em}
#tx-phone button{display:flex;justify-content:space-between;align-items:center;width:100%;gap:1em;text-align:left;min-height:3em;margin:.25em 0;padding:.45em .9em;border-radius:10px;border:1px solid transparent;background:rgb(255 255 255/.07);color:inherit;font:inherit;cursor:pointer}
#tx-phone button:hover,#tx-phone button:focus-visible{background:rgb(117 79 43/.7);border-color:rgb(224 173 107/.5);outline:none}
#tx-phone button em{font-style:normal;opacity:.75;white-space:nowrap}
#tx-phone .close{justify-content:center;margin-top:.6em;background:transparent;border-color:rgb(255 255 255/.2)}
`;

export class TaxiPhone {
  constructor(taxi, env) {   // env: { player() -> {x,z}, toast(text), bucks() }
    this.taxi = taxi; this.env = env; this.open = false;
    if (typeof document === 'undefined') return;
    const st = document.createElement('style'); st.textContent = CSS; document.head.appendChild(st);
    this.el = document.createElement('div'); this.el.id = 'tx-phone'; document.body.appendChild(this.el);
    addEventListener('keydown', e => { if (this.open && e.code === 'Escape') { this.close(); e.stopPropagation(); } }, true);
  }
  toggle() { this.open ? this.close() : this.show(); }
  close() { this.open = false; if (this.el) this.el.style.display = 'none'; }
  show() {
    if (!this.el) return;
    const p = this.env.player(), list = this.taxi.destinations(p.x, p.z), b = this.env.bucks();
    this.el.innerHTML = `<h2>Greenville Bike Taxi</h2><div class="sub">Where to?${b >= 0 ? ' You have ' + b + ' Rabbit Bucks.' : ''}</div>`;
    for (const d of list) {
      const btn = document.createElement('button'); btn.innerHTML = `<span></span><em>~${d.fare} bucks</em>`; btn.firstChild.textContent = d.name;
      btn.onclick = () => { const why = this.taxi.call(d.id); if (why) this.env.toast(why); this.close(); };
      this.el.appendChild(btn);
    }
    if (!list.length) this.el.insertAdjacentHTML('beforeend', '<div class="sub">Nowhere within reach from here.</div>');
    const c = document.createElement('button'); c.className = 'close'; c.textContent = 'Close'; c.onclick = () => this.close(); this.el.appendChild(c);
    this.el.style.display = 'block'; this.open = true; (this.el.querySelector('button') || c).focus();
  }
}
