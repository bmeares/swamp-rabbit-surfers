// One themed list card for the shops (the Cafe): same look and keys as the restaurant menu of story/eat.js (mn-* classes of ui/journal.css), rows are
// { name, note, price, state: 'ok' | 'owned' | 'locked' | 'poor' | 'info', act() }. Number keys, Up / Down + Enter / F, Esc / 0 leaves, tap / click buys. Sets ui.overlay so the world holds.
import { esc } from '../story/util.js';

const h = (tag, cls, html) => { const e = document.createElement(tag); if (cls) e.className = cls; if (html != null) e.innerHTML = html; return e; };
let cssDone = false;
function css() {
  if (cssDone || typeof document === 'undefined') return; cssDone = true;
  const s = document.createElement('style'); s.textContent = `.mn-item.owned{opacity:.62}.mn-item.owned .pr::after,.mn-item.locked .pr::after,.mn-item.info .pr::after{content:''}.mn-item.owned .pr{color:#b6dca0}.mn-item.locked{opacity:.5}.mn-item.locked .pr{color:rgb(var(--text)/.6);font-weight:600}.mn-item.info .pr{color:rgb(var(--text)/.65);font-weight:600}.mn-note{margin:.1em 0 .5em;font-size:.86em;color:rgb(var(--text)/.7)}`;
  document.head.appendChild(s);
}
export class ShopMenu {
  constructor(S, id = 'sh-menu') {
    this.S = S; this.open_ = false; this.sel = 0; this.rows = []; this.build = null; css();
    const el = this.el = h('div', 'st-menu hidden'); el.id = id;
    el.innerHTML = `<div class="mn-card"><div class="mn-head"><div><div class="mn-name"></div><div class="mn-cuisine caps"></div></div><div class="mn-bucks"></div></div><div class="mn-note"></div><div class="mn-items"></div><button class="btn mn-leave" type="button"><span class="n">0</span>Leave</button></div>`;
    document.getElementById('ui').appendChild(el); this.q = (s) => el.querySelector(s);
    this.q('.mn-leave').addEventListener('click', () => this.close());
    addEventListener('keydown', (e) => this.key(e), true);
  }
  get isOpen() { return this.open_; }
  // build() -> { title, sub, note, rows } is called again after every purchase so the card repaints with the new state
  open(build) {
    this.build = build; this.open_ = true; this.sel = 0; this.paint(); this.el.classList.remove('hidden'); document.body.classList.add('st-menuing');
    this.S.ui.overlay = { close: () => this.close(), key: 'menu' };
  }
  paint() {
    const d = this.build(), box = this.q('.mn-items'); this.rows = d.rows; box.innerHTML = '';
    this.q('.mn-name').textContent = d.title; this.q('.mn-cuisine').textContent = d.sub || ''; this.q('.mn-note').innerHTML = d.note || ''; this.q('.mn-note').style.display = d.note ? '' : 'none';
    this.q('.mn-bucks').innerHTML = `<b>${this.S.save.bucks()}</b> Rabbit Bucks`;
    d.rows.forEach((r, i) => {
      const price = r.state === 'owned' ? 'Owned' : r.state === 'locked' ? 'Locked' : r.price != null ? r.price : '';
      const b = h('button', `btn mn-item ${r.state || 'ok'}${i === this.sel ? ' sel' : ''}`, `<span class="n">${i + 1}</span><span class="it">${esc(r.name)}</span><span class="bf">${esc(r.note || '')}</span><span class="pr">${price}</span>`);
      b.type = 'button'; b.addEventListener('click', () => this.pick(i)); box.appendChild(b);
    });
  }
  pick(i) { const r = this.rows[i]; if (!r || !r.act) return; const keep = r.keep !== false; const res = r.act(); if (res === 'close') { this.close(); return; } if (keep && this.open_) this.paint(); }
  key(e) {
    if (!this.open_) return; const n = this.rows.length;
    if (e.code === 'ArrowDown' || e.code === 'KeyS') { this.sel = (this.sel + 1) % n; this.paint(); }
    else if (e.code === 'ArrowUp' || e.code === 'KeyW') { this.sel = (this.sel + n - 1) % n; this.paint(); }
    else if (e.code === 'Enter' || e.code === 'KeyF' || e.code === 'KeyE') { if (e.repeat) return; this.pick(this.sel); }
    else if (e.code === 'Digit0') this.close();
    else if (/^Digit[1-9]$/.test(e.code)) { const i = +e.code.slice(5) - 1; if (i < n) { this.sel = i; this.pick(i); } }
    else return;
    e.preventDefault(); e.stopImmediatePropagation();
  }
  close() {
    if (!this.open_) return; this.open_ = false; this.el.classList.add('hidden'); document.body.classList.remove('st-menuing');
    if (this.S.ui.overlay && this.S.ui.overlay.key === 'menu') this.S.ui.overlay = null;
    const e = this.S.input.edges; e.delete('KeyF'); e.delete('KeyE'); e.delete('Enter');
  }
}
