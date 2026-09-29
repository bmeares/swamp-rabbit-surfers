// NPC dialogue (game/content/content.gd open_talk / show_node / choices / effect): a themed card at the bottom of the screen with a painted portrait, the name card,
// the line, and numbered choices (mouse / touch / keys 1-9, Up / Down + Enter / F / E). Effects run when a node is shown: give_quest, give_bucks, set_flag, unlock, teach.
// The world stands still while it is open (ui.overlay); Esc or Bye closes it and the resident goes back to their day (crowd.setTalking).
import { SKINS, HAIRS, SHIRTS, FLAG } from '../life/people.js';
import { esc, hash, toast, emit } from './util.js';

const h = (tag, cls, html) => { const e = document.createElement(tag); if (cls) e.className = cls; if (html != null) e.innerHTML = html; return e; };

export function paintPortrait(c, n, look) {
  const g = c.getContext('2d'), W = c.width, H = c.height, hs = (s) => hash((n.id || n.name || '') + s);
  const skin = SKINS[look?.skin ?? (hs('s') * 6 | 0)], hair = HAIRS[look?.hair ?? (hs('h') * 6 | 0)], shirt = look?.shirt || SHIRTS[(hs('c') * SHIRTS.length) | 0];
  const flags = look?.flags ?? 0, female = n.sex === 'female', senior = n.age === 'senior', child = n.age === 'child';
  const hue = (hs('bg') * 360) | 0;
  const bg = g.createLinearGradient(0, 0, 0, H); bg.addColorStop(0, `hsl(${hue} 28% 34%)`); bg.addColorStop(1, `hsl(${(hue + 30) % 360} 30% 18%)`); g.fillStyle = bg; g.fillRect(0, 0, W, H);
  const cx = W / 2, headR = W * (child ? 0.2 : 0.185), cy = H * (child ? 0.5 : 0.4);
  const long = (flags & FLAG.LONGHAIR) || (female && hs('l') < 0.6);
  if (long) { g.fillStyle = hair; g.beginPath(); g.ellipse(cx, cy + headR * 0.7, headR * 1.22, headR * 1.7, 0, 0, 7); g.fill(); }
  // shoulders
  g.fillStyle = shirt; g.beginPath(); g.moveTo(W * 0.1, H); g.quadraticCurveTo(W * 0.14, H * 0.66, cx, H * 0.66); g.quadraticCurveTo(W * 0.86, H * 0.66, W * 0.9, H); g.closePath(); g.fill();
  g.fillStyle = 'rgba(0,0,0,.14)'; g.beginPath(); g.moveTo(cx - W * 0.09, H * 0.66); g.lineTo(cx, H * 0.79); g.lineTo(cx + W * 0.09, H * 0.66); g.closePath(); g.fill();
  if (flags & FLAG.JACKET) { g.strokeStyle = 'rgba(0,0,0,.25)'; g.lineWidth = 2; g.beginPath(); g.moveTo(cx, H * 0.7); g.lineTo(cx, H); g.stroke(); }
  // neck + head
  g.fillStyle = skin; g.fillRect(cx - headR * 0.4, cy + headR * 0.6, headR * 0.8, headR * 0.9);
  g.beginPath(); g.ellipse(cx, cy, headR * 0.9, headR, 0, 0, 7); g.fill();
  g.fillStyle = 'rgba(160,80,60,.18)'; g.beginPath(); g.ellipse(cx - headR * 0.5, cy + headR * 0.25, headR * 0.16, headR * 0.1, 0, 0, 7); g.ellipse(cx + headR * 0.5, cy + headR * 0.25, headR * 0.16, headR * 0.1, 0, 0, 7); g.fill();
  // hair cap
  g.fillStyle = hair; g.beginPath(); g.ellipse(cx, cy - headR * 0.32, headR * 0.98, headR * 0.74, 0, Math.PI, 0); g.fill();
  if (!senior || hs('b') < 0.5) { g.beginPath(); g.ellipse(cx - headR * 0.85, cy - headR * 0.05, headR * 0.16, headR * 0.5, 0, 0, 7); g.ellipse(cx + headR * 0.85, cy - headR * 0.05, headR * 0.16, headR * 0.5, 0, 0, 7); g.fill(); }
  // eyes + smile
  g.fillStyle = '#2a1a12'; g.beginPath(); g.arc(cx - headR * 0.36, cy + headR * 0.02, headR * 0.075, 0, 7); g.arc(cx + headR * 0.36, cy + headR * 0.02, headR * 0.075, 0, 7); g.fill();
  g.strokeStyle = '#7a3b2c'; g.lineWidth = Math.max(2, headR * 0.06); g.lineCap = 'round'; g.beginPath(); g.arc(cx, cy + headR * 0.32, headR * 0.3, 0.2, Math.PI - 0.2); g.stroke();
  if (senior) { g.strokeStyle = 'rgba(40,30,25,.8)'; g.lineWidth = 2; g.beginPath(); g.arc(cx - headR * 0.36, cy + headR * 0.02, headR * 0.2, 0, 7); g.arc(cx + headR * 0.36, cy + headR * 0.02, headR * 0.2, 0, 7); g.moveTo(cx - headR * 0.16, cy); g.lineTo(cx + headR * 0.16, cy); g.stroke(); }
  if (flags & FLAG.HAT) { g.fillStyle = 'rgba(58,40,28,.95)'; g.beginPath(); g.ellipse(cx, cy - headR * 0.55, headR * 0.95, headR * 0.5, 0, Math.PI, 0); g.fill(); g.fillRect(cx - headR * 1.15, cy - headR * 0.58, headR * 2.3, headR * 0.14); }
  const v = g.createRadialGradient(cx, H * 0.45, W * 0.25, cx, H * 0.5, W * 0.75); v.addColorStop(0, 'rgba(0,0,0,0)'); v.addColorStop(1, 'rgba(0,0,0,.4)'); g.fillStyle = v; g.fillRect(0, 0, W, H);
}

export class Dialogue {
  constructor(S) {
    this.S = S; this.npc = null; this.node = null; this.shown = []; this.sel = 0; this.open_ = false;
    const el = this.el = h('div', 'st-talk hidden'); el.id = 'st-talk';
    el.innerHTML = `<div class="tk-card"><div class="tk-portrait"><canvas width="160" height="160"></canvas></div><div class="tk-body"><div class="tk-head"><span class="tk-name"></span><span class="tk-role"></span></div><div class="tk-text"></div><div class="tk-choices"></div></div></div>`;
    document.getElementById('ui').appendChild(el);
    this.q = (s) => el.querySelector(s);
    addEventListener('keydown', (e) => this.key(e), true);
  }
  get isOpen() { return this.open_; }
  dlg(n) { return n && n.dlg && this.S.data.dialogue[n.dlg]; }
  open(id) {
    const S = this.S, n = S.data.npc(id); if (!n) return false;
    const d = this.dlg(n); this.npc = { id, ...n }; this.open_ = true;
    S.crowd?.setTalking(id, true, [S.player.pos.x, S.player.pos.z]);
    const ag = S.crowd?.npcs?.get(id), look = ag ? { skin: ag.skin, hair: ag.hair, flags: ag.flags, shirt: ag.col ? '#' + ag.col.getHexString() : null } : null;
    paintPortrait(this.q('canvas'), this.npc, look);
    this.q('.tk-name').innerHTML = esc(n.name) + (n.pron ? `<i>${esc(n.pron)}</i>` : '');
    this.q('.tk-role').textContent = (n.persona || '').split(/[.;]/)[0].slice(0, 110);
    this.el.classList.remove('hidden'); document.body.classList.add('st-talking');
    S.ui.overlay = { close: () => this.close(), key: 'talk' };
    S.quests.event('talk_to', id);
    if (d) this.show(d.start); else { this.showLine(S.crowd?.greeting(id) || 'Hi!', []); }
    return true;
  }
  show(nodeId) {
    const d = this.dlg(this.npc), node = nodeId != null && d && d.nodes[nodeId];
    if (!node) return this.close();
    this.node = node;
    for (const e of node.effects || []) this.S.effect(e);
    const ch = (node.choices || []).filter(c => !c.if || this.S.owns(c.if.replace(/^unlocked:/, '')));
    this.showLine(node.text, ch);
  }
  showLine(text, choices) {
    this.q('.tk-text').textContent = text;
    const box = this.q('.tk-choices'); box.innerHTML = ''; this.shown = choices; this.sel = 0;
    choices.forEach((c, i) => { const b = h('button', 'btn tk-choice', `<span class="n">${i + 1}</span>${esc(c.text)}`); b.type = 'button'; b.addEventListener('click', () => this.pick(i)); box.appendChild(b); });
    if (!choices.length) { const b = h('button', 'btn tk-choice tk-bye', '<span class="n">1</span>Bye'); b.type = 'button'; b.addEventListener('click', () => this.close()); box.appendChild(b); }
    this.paintSel();
  }
  paintSel() { [...this.q('.tk-choices').children].forEach((b, i) => b.classList.toggle('sel', i === this.sel)); }
  pick(i) { const c = this.shown[i]; if (!c) { this.close(); return; } this.show(c.next); }
  key(e) {
    if (!this.open_) return;
    const n = Math.max(1, this.shown.length);
    if (e.code === 'ArrowDown' || e.code === 'KeyS') { this.sel = (this.sel + 1) % n; this.paintSel(); }
    else if (e.code === 'ArrowUp' || e.code === 'KeyW') { this.sel = (this.sel + n - 1) % n; this.paintSel(); }
    else if (e.code === 'Enter' || e.code === 'KeyF' || e.code === 'KeyE' || e.code === 'Space') { if (e.repeat) return; this.shown.length ? this.pick(this.sel) : this.close(); }
    else if (/^Digit[1-9]$/.test(e.code)) { const i = +e.code.slice(5) - 1; if (i < n) { this.shown.length ? this.pick(i) : this.close(); } }
    else return;
    e.preventDefault(); e.stopImmediatePropagation();
  }
  close() {
    if (!this.open_) return; this.open_ = false;
    const S = this.S; S.crowd?.setTalking(this.npc.id, false); this.el.classList.add('hidden'); document.body.classList.remove('st-talking');
    if (S.ui.overlay && S.ui.overlay.key === 'talk') S.ui.overlay = null;
    S.input.edges.delete('KeyF'); S.input.edges.delete('KeyE'); S.input.edges.delete('Enter'); S.input.edges.delete('Space');
    emit('srs:talk-end', { id: this.npc.id }); this.npc = null; this.node = null;
    void toast;
  }
}
