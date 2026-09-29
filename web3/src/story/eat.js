// Restaurants (game/content/content.gd near_restaurant / open_menu / buy): F within 6 m of a real Greenville business opens its menu; a meal costs Rabbit Bucks and gives a
// 3 minute buff (stamina: restore now + double regeneration; speed: + N % top speed). Buying counts for eat_at quest steps and the food / coffee activities.
import { C } from '../modes/physics.js';
import { esc, toast, emit } from './util.js';

export const USE_R = 6.0, BUFF_S = 180;
const h = (tag, cls, html) => { const e = document.createElement(tag); if (cls) e.className = cls; if (html != null) e.innerHTML = html; return e; };
export const buffText = (b) => b.stat === 'speed' ? `+${b.amount}% speed` : `+${b.amount} stamina`;

export class Eat {
  constructor(S) {
    this.S = S; this.buff = null; this.rid = null; this.sel = 0; this.open_ = false; this.list = S.data.restaurants; this.meals = 0;
    if (typeof document === 'undefined') return;
    const el = this.el = h('div', 'st-menu hidden'); el.id = 'st-menu';
    el.innerHTML = `<div class="mn-card"><div class="mn-head"><div><div class="mn-name"></div><div class="mn-cuisine caps"></div></div><div class="mn-bucks"></div></div><div class="mn-items"></div><button class="btn mn-leave" type="button"><span class="n">0</span>Leave</button></div>`;
    document.getElementById('ui').appendChild(el); this.q = (s) => el.querySelector(s);
    this.q('.mn-leave').addEventListener('click', () => this.close());
    addEventListener('keydown', (e) => this.key(e), true);
  }
  get isOpen() { return this.open_; }
  nearest(px, pz) {
    let best = null, bd = USE_R;
    for (const r of this.list) { const dx = r.x - px; if (dx > USE_R || dx < -USE_R) continue; const d = Math.hypot(dx, r.z - pz); if (d < bd) { bd = d; best = r; } }
    return best;
  }
  open(rid) {
    const r = this.S.data.rest[rid]; if (!r) return false;
    this.rid = rid; this.open_ = true; this.sel = 0;
    this.q('.mn-name').textContent = r.name; this.q('.mn-cuisine').textContent = (r.cuisine || 'restaurant');
    this.paint(); this.el.classList.remove('hidden'); document.body.classList.add('st-menuing'); this.S.ui.overlay = { close: () => this.close(), key: 'menu' };
    return true;
  }
  paint() {
    const r = this.S.data.rest[this.rid], bucks = this.S.save.bucks(), box = this.q('.mn-items'); box.innerHTML = '';
    this.q('.mn-bucks').innerHTML = `<b>${bucks}</b> Rabbit Bucks`;
    r.menu.forEach((it, i) => {
      const b = h('button', 'btn mn-item' + (bucks < it.price ? ' poor' : '') + (i === this.sel ? ' sel' : ''), `<span class="n">${i + 1}</span><span class="it">${esc(it.item)}</span><span class="bf">${buffText(it.buff)}</span><span class="pr">${it.price}</span>`);
      b.type = 'button'; b.addEventListener('click', () => this.buy(this.rid, i)); box.appendChild(b);
    });
  }
  key(e) {
    if (!this.open_) return;
    const n = this.S.data.rest[this.rid].menu.length;
    if (e.code === 'ArrowDown' || e.code === 'KeyS') { this.sel = (this.sel + 1) % n; this.paint(); }
    else if (e.code === 'ArrowUp' || e.code === 'KeyW') { this.sel = (this.sel + n - 1) % n; this.paint(); }
    else if (e.code === 'Enter' || e.code === 'KeyF' || e.code === 'KeyE') { if (e.repeat) return; this.buy(this.rid, this.sel); }
    else if (e.code === 'Digit0') this.close();
    else if (/^Digit[1-9]$/.test(e.code)) { const i = +e.code.slice(5) - 1; if (i < n) this.buy(this.rid, i); }
    else return;
    e.preventDefault(); e.stopImmediatePropagation();
  }
  buy(rid, i) {
    const S = this.S, r = S.data.rest[rid], it = r && r.menu[i]; if (!it) return false;
    if (S.save.bucks() < it.price) { toast(`Need ${it.price} Rabbit Bucks.`); if (this.el) this.paint(); return false; }
    S.save.addBucks(-it.price);
    const p = S.player, s = p.sim;
    if (it.buff.stat === 'speed') s.speedMult = 1 + it.buff.amount / 100; else s.stamina = Math.min(1, s.stamina + it.buff.amount / 100);
    this.buff = { until: BUFF_S, stat: it.buff.stat, item: it.item, rid, doubleRegen: it.buff.stat !== 'speed' };
    this.meals++; S.st.meals = (S.st.meals | 0) + 1; (S.st.eaten ||= {})[rid] = (S.st.eaten[rid] | 0) + 1;
    S.commit(`${it.item}! ${it.buff.stat} buff for 3 minutes.`);
    S.quests.event('eat_at', rid); S.minigames.notifyPurchase(rid, it.item);
    const ev = typeof window !== 'undefined' && window.__srs && window.__srs.events; if (ev && ev.step) ev.step('eat_at', rid);   // festival activities (events/index.js step): Tent tasting crawl, Market breakfast, ...
    emit('srs:eat', { rid, item: it.item, price: it.price });
    this.close(); return true;
  }
  close() {
    if (!this.open_) return; this.open_ = false; this.el.classList.add('hidden'); document.body.classList.remove('st-menuing');
    if (this.S.ui.overlay && this.S.ui.overlay.key === 'menu') this.S.ui.overlay = null;
    const e = this.S.input.edges; e.delete('KeyF'); e.delete('KeyE'); e.delete('Enter');
  }
  // 3 minute buff clock (game seconds); stamina buffs double the regeneration
  update(dt) {
    const b = this.buff; if (!b) return;
    b.until -= dt;
    if (b.doubleRegen) { const s = this.S.player.sim; if (!s.sprinting) s.stamina = Math.min(1, s.stamina + C.STAMINA_REGEN * dt); }
    if (b.until <= 0) { if (b.stat === 'speed') this.S.player.sim.speedMult = 1; this.buff = null; toast('The meal wore off.'); }
  }
  buffLine() { const b = this.buff; if (!b) return ''; const t = Math.max(0, Math.ceil(b.until)); return `${b.item}: ${b.stat === 'speed' ? 'speed up' : 'stamina regen x2'}  ${Math.floor(t / 60)}:${String(t % 60).padStart(2, '0')}`; }
}
