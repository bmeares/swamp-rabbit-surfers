// Lore cards / historic markers (game/events/lore.gd): at a hero landmark, neighbourhood entry or park, F reads a card (one-liner + detail + source note); the first read of
// each card pays 15 Rabbit Bucks ("lore:<id>" in progress.found). Pressing F again at the same place shows the next card. The Lore Log lives in the journal.
import { esc, toast } from './util.js';

export const LORE_BUCKS = 15;
const h = (tag, cls, html) => { const e = document.createElement(tag); if (cls) e.className = cls; if (html != null) e.innerHTML = html; return e; };

export class Lore {
  constructor(S) {
    this.S = S; this.cards = S.data.lore; this.near = -1; this.spots = []; this.next = {}; this.shownAt = -1; this.t = 0; this.hideT = 0;
    const by = new Map();
    for (const c of this.cards) { const k = c.kind + ':' + c.key; if (!by.has(k)) by.set(k, { x: c.x, z: c.z, r: c.r, key: c.key, kind: c.kind, cards: [] }); by.get(k).cards.push(c); }
    this.spots = [...by.values()];
    if (typeof document === 'undefined') return;
    const el = this.el = h('div', 'st-lore'); el.id = 'st-lore';
    el.innerHTML = `<div class="lr-kicker caps"></div><div class="lr-title"></div><div class="lr-line"></div><div class="lr-detail"></div><div class="lr-src caps"></div>`;
    document.getElementById('ui').appendChild(el);
    el.addEventListener('click', () => { el.classList.remove('show'); this.hideT = 0; });
  }
  readIds() { return this.S.save.data.progress.found.filter(k => k.startsWith('lore:')).map(k => k.slice(5)); }
  isRead(id) { return this.S.save.data.progress.found.includes('lore:' + id); }
  percent() { return Math.round(100 * this.readIds().length / Math.max(1, this.cards.length)); }
  spotAt(px, pz) { for (let i = 0; i < this.spots.length; i++) { const s = this.spots[i]; if (Math.abs(s.x - px) < s.r && Math.abs(s.z - pz) < s.r && Math.hypot(s.x - px, s.z - pz) < s.r) return i; } return -1; }
  // the card the next F press will read at the spot the rider stands at, or null
  pending(px, pz) {
    const i = this.spotAt(px, pz); this.near = i; if (i < 0) return null;
    const cs = this.spots[i].cards; return cs[(this.next[i] || 0) % cs.length];
  }
  prompt(c) { return c ? `Read: ${c.title}${this.isRead(c.id) ? '' : `  (+${LORE_BUCKS})`}` : ''; }
  read() {
    const i = this.near; if (i < 0) return false;
    const cs = this.spots[i].cards, c = cs[(this.next[i] || 0) % cs.length]; this.next[i] = (this.next[i] || 0) + 1; this.show(c);
    if (!this.isRead(c.id)) { this.S.save.data.progress.found.push('lore:' + c.id); this.S.save.addBucks(LORE_BUCKS); this.S.save.patch({}); toast(`Lore: ${c.title} +${LORE_BUCKS} Rabbit Bucks`); this.S.minigames?.onEvent('lore', c.id); }
    return true;
  }
  show(c) {
    if (!this.el) return; const q = (s) => this.el.querySelector(s);
    q('.lr-kicker').textContent = c.kind === 'park' ? 'Park history' : c.kind === 'neighborhood' ? 'Neighbourhood history' : 'Historic marker';
    q('.lr-title').textContent = c.title; q('.lr-line').textContent = c.one; q('.lr-detail').textContent = c.detail; q('.lr-src').innerHTML = 'Source: ' + esc(c.src);
    this.el.classList.add('show'); this.hideT = 22; this.shownAt = this.near;
  }
  update(dt, px, pz) {
    if (this.hideT > 0) { this.hideT -= dt; if (this.hideT <= 0 || this.spotAt(px, pz) !== this.shownAt) { this.hideT = 0; this.el && this.el.classList.remove('show'); } }
  }
}
