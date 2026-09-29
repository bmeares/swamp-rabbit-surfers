// Journal (game/ui/journal.gd + postcards.gd + the quest log of content.gd) in the game's menu theme: tabs Quests / Activities / Field / Lore / Postcards / Stats, opened with
// J (quests) or K (field notes) or from the pause menu; the world stands still while it is open (ui.overlay, Esc closes). Also the quest tracker under the HUD card (tap it to
// open the journal). Everything is DOM text written on open / on change; nothing runs per frame while it is closed.
import './journal.css';
import { Postcards } from './journal_postcards.js';
import { SPECIES, SPOT_LIST } from '../interact/spots.js';
import { esc, dist2 } from '../story/util.js';

const h = (tag, cls, html) => { const e = document.createElement(tag); if (cls) e.className = cls; if (html != null) e.innerHTML = html; return e; };
const TABS = [['quests', 'Quests'], ['activities', 'Activities'], ['field', 'Field'], ['lore', 'Lore'], ['postcards', 'Postcards'], ['stats', 'Stats']];
const bearing = (dx, dz) => ['N', 'NE', 'E', 'SE', 'S', 'SW', 'W', 'NW'][((Math.round(Math.atan2(dx, -dz) / (Math.PI / 4)) % 8) + 8) % 8];
const money = (n) => `<span class="jr-bucks">${n} Rabbit Bucks</span>`;

export class Tracker {
  constructor(S, journal) {
    this.S = S; this.j = journal;
    const card = document.getElementById('card'); this.el = h('div', 'st-track'); this.el.style.display = 'none';
    if (card) card.appendChild(this.el); else document.getElementById('ui').appendChild(this.el);
    this.el.addEventListener('click', () => { if (S.ui.state === 'play' && !S.ui.overlay) journal.open('quests'); });
    this.key = '';
  }
  lines() {
    const S = this.S, Q = S.quests, out = [], p = S.player.pos;
    const id = Q.track && S.st.quests[Q.track] ? Q.track : Q.active()[0];
    if (id) {
      const q = Q.q(id), g = Q.goals(id); let where = '';
      if (g.length) { let b = g[0], bd = 1e18; for (const r of g) { const d = dist2(r.x, r.z, p.x, p.z); if (d < bd) { bd = d; b = r; } } where = `${bd >= 1000 ? (bd / 1000).toFixed(1) + ' km' : Math.round(bd / 5) * 5 + ' m'} ${bearing(b.x - p.x, b.z - p.z)}`; }
      const pr = Q.progress(id);
      out.push({ k: 'q', t: q.title, s: Q.describe(Q.step(id)) + (pr ? '  ·  ' + pr : ''), w: where });
    }
    const a = S.minigames.selected(); if (a) { const f = Object.keys(S.minigames.st.progress[a.id] || {}).length; out.push({ k: 'a', t: a.name, s: `${f} / ${a.targets.length}`, w: '' }); }
    const b = S.eat.buffLine(); if (b) out.push({ k: 'b', t: 'Buff', s: b, w: '' });
    if (S.shops) out.push(...S.shops.rows());   // shops/: Cafe delivery run, BCycle rental clock
    return out;
  }
  update() {
    const L = this.lines(), key = JSON.stringify(L); if (key === this.key) return; this.key = key;
    this.el.style.display = L.length ? '' : 'none';
    this.el.innerHTML = L.map(l => `<div class="tk-row ${l.k}"><div class="tk-t caps">${esc(l.t)}</div><div class="tk-s">${esc(l.s)}</div>${l.w ? `<div class="tk-w">${esc(l.w)}</div>` : ''}</div>`).join('');
  }
}

export class Journal {
  constructor(S) {
    this.S = S; this.open_ = false; this.tab = 'quests'; this.postcards = new Postcards(S.save);
    const root = this.el = h('div', 'jr hidden'); root.id = 'jr';
    root.innerHTML = `<div class="jr-scrim"></div><div class="jr-panel"><header><div class="jr-title"><h2>Journal</h2><span class="jr-sub caps"></span></div><button class="btn chip jr-close" type="button">Close</button></header><nav class="jr-tabs"></nav><div class="jr-body"></div></div><div class="jr-lightbox hidden"></div>`;
    document.getElementById('ui').appendChild(root);
    this.q = (s) => root.querySelector(s);
    this.q('.jr-close').addEventListener('click', () => this.close()); this.q('.jr-scrim').addEventListener('click', () => this.close());
    root.addEventListener('click', (e) => this.click(e));
    this.tracker = new Tracker(S, this);
    addEventListener('srs:postcard-saved', () => { if (this.open_ && this.tab === 'postcards') this.render(); });
    addEventListener('srs:quest-done', () => { if (this.open_) this.render(); });
  }
  get isOpen() { return this.open_; }
  open(tab) {
    if (tab) this.tab = tab; this.open_ = true; this.render(); this.el.classList.remove('hidden');
    requestAnimationFrame(() => this.el.classList.add('show'));
    this.S.ui.overlay = { close: () => this.close(), key: 'journal' }; this.S.input.edges.clear();
  }
  close() {
    if (!this.open_) return; this.open_ = false; this.el.classList.remove('show'); this.q('.jr-lightbox').classList.add('hidden');
    setTimeout(() => { if (!this.open_) this.el.classList.add('hidden'); }, 260);
    if (this.S.ui.overlay && this.S.ui.overlay.key === 'journal') this.S.ui.overlay = null;
    this.S.input.edges.clear(); this.tracker.update();
  }
  counts() {
    const S = this.S, Q = S.quests, j = S.ix.journal, pc = this.postcards.list.length;
    return { quests: Q.active().length || '', lore: S.lore.readIds().length, field: Object.keys(j.species).length + S.ix.spots.foundCount(), postcards: pc || '' };
  }
  render() {
    const S = this.S, c = this.counts();
    this.q('.jr-tabs').innerHTML = TABS.map(([k, n]) => `<button class="btn chip jr-tab${k === this.tab ? ' on' : ''}" data-tab="${k}" type="button">${n}${c[k] !== undefined && c[k] !== '' ? `<i>${c[k]}</i>` : ''}</button>`).join('');
    this.q('.jr-sub').textContent = `${S.save.bucks()} Rabbit Bucks`;
    const body = this.q('.jr-body'); const top = body.scrollTop; body.innerHTML = this['tab_' + this.tab]();
    body.scrollTop = this.tabChanged ? 0 : top; this.tabChanged = false;
  }
  click(e) {
    const t = e.target.closest('[data-tab],[data-act]'); if (!t) { if (e.target.closest('.jr-lightbox') && !e.target.closest('.lb-box')) this.q('.jr-lightbox').classList.add('hidden'); return; }
    if (t.dataset.tab) { this.tab = t.dataset.tab; this.tabChanged = true; this.render(); return; }
    const S = this.S, a = t.dataset.act, v = t.dataset.v;
    if (a === 'track') { S.quests.track = v; this.tracker.update(); S.computeGoals(); this.render(); }
    else if (a === 'select') { S.minigames.select(v); this.render(); this.tracker.update(); }
    else if (a === 'lore') { const d = t.closest('.jr-card').querySelector('.lore-more'); if (d) d.classList.toggle('hidden'); }
    else if (a === 'pc') this.lightbox(v);
    else if (a === 'pcx') { this.q('.jr-lightbox').classList.add('hidden'); }
    else if (a === 'pcdel') { this.postcards.remove(v).then(() => { this.q('.jr-lightbox').classList.add('hidden'); this.render(); }); }
    else if (a === 'pcdl') { const m = this.postcards.list.find(x => x.id === v); this.postcards.fullURL(v).then(u => { const l = document.createElement('a'); l.href = u || (m && m.thumb) || ''; l.download = `swamp-rabbit-postcard-${m ? String(m.place).replace(/\W+/g, '-') : v}.jpg`; if (l.href) l.click(); }); }
  }
  // ---- tabs (HTML strings)
  tab_quests() {
    const S = this.S, Q = S.quests, D = S.data, st = S.st; let out = '';
    const pf = S.parksFound();
    out += `<div class="jr-sec"><h3>Active</h3></div>`;
    const act = Q.active();
    if (!act.length) out += `<div class="jr-card dim">No active quests. Talk to the residents around the city: the ones with a quest to give show as a silver pin on the map.</div>`;
    for (const id of act) {
      const q = Q.q(id), qs = st.quests[id], tracked = Q.track === id;
      const steps = q.steps.map((sp, i) => `<li class="${i < qs.step ? 'done' : i === qs.step ? 'now' : ''}">${esc(Q.describe(sp))}${i === qs.step && Q.progress(id) ? `<i> ${esc(Q.progress(id))}</i>` : ''}</li>`).join('');
      out += `<div class="jr-card${tracked ? ' hot' : ''}"><div class="jr-row"><div class="jr-grow"><div class="jr-name">${esc(q.title)}</div><div class="caps sm">from ${esc(D.npcName(q.giver))}</div></div><button class="btn chip" data-act="track" data-v="${id}" type="button"${tracked ? ' disabled' : ''}>${tracked ? 'TRACKED' : 'TRACK'}</button></div><p>${esc(q.description)}</p><ol class="jr-steps">${steps}</ol><div class="jr-reward">${money(q.reward_bucks)}${q.unlock ? ` <span class="caps sm">unlocks ${esc(q.unlock.replace(/_/g, ' '))}</span>` : ''}</div></div>`;
    }
    const av = Q.available();
    out += `<div class="jr-sec"><h3>Available</h3><span class="caps sm">${av.length}</span></div>`;
    if (!av.length) out += `<div class="jr-card dim">Nothing new right now. Finished: ${st.done.length} of ${D.quests.filter(q => q.reach).length}.</div>`;
    for (const q of av) { const w = S.whereNpc(q.giver), spot = w ? (w.live ? 'nearby now' : w.place === 'home' ? 'at home' : String(w.place).startsWith('wander:') ? 'out around ' + String(w.place).slice(7).replace(/_/g, ' ') : D.placeName(w.place)) : 'off the map'; out += `<div class="jr-card"><div class="jr-row"><div class="jr-grow"><div class="jr-name">${esc(q.title)}</div><div class="caps sm">ask ${esc(D.npcName(q.giver))} · ${esc(spot)}</div></div>${money(q.reward_bucks)}</div><p>${esc(q.description)}</p></div>`; }
    const done = st.done.map(id => Q.q(id)).filter(Boolean);
    if (done.length) { out += `<div class="jr-sec"><h3>Completed</h3><span class="caps sm">${done.length}</span></div>`; for (const q of done) out += `<div class="jr-card dim"><div class="jr-row"><div class="jr-grow"><div class="jr-name">${esc(q.title)}</div></div><span class="caps sm">done</span></div></div>`; }
    const bey = Q.beyond();
    if (bey.length) out += `<div class="jr-sec"><h3>Beyond the map</h3><span class="caps sm">${bey.length}</span></div><div class="jr-card dim"><p>${bey.map(q => esc(q.title)).join(' · ')}</p><p class="sm">These quests travel past the edge of the web map (the Swamp Rabbit Cafe, Travelers Rest, Furman, Paris Mountain, the airport). They open up when the map grows.</p></div>`;
    out += `<div class="jr-sec"><h3>Parks found</h3><span class="caps sm">${pf[0]} / ${D.parks.length}</span></div><div class="jr-card dim"><p>Walk into a park to find it: ${D.parks.filter(p => S.save.data.progress.found.includes('park:' + p.name)).map(p => esc(p.display)).join(', ') || 'none yet'}.</p></div>`;
    return out;
  }
  tab_activities() {
    const S = this.S, mg = S.minigames; let out = `<div class="jr-sec"><h3>Activities</h3></div><p class="jr-intro">Choose one adventure. Progress is saved as you explore.</p>`;
    for (const a of mg.entries()) {
      const state = a.done ? 'DONE' : a.selected ? 'ACTIVE' : a.locked ? 'LOCKED' : 'SELECT', dis = a.done || a.selected || a.locked || a.total === 0;
      const facts = a.kind === 'architecture' && a.facts ? Object.keys(mg.st.progress[a.id] || {}).map(k => a.facts[k] ? `<div class="sm">${esc(a.facts[k])}</div>` : '').join('') : '';
      const note = a.total === 0 ? (a.kind === 'zoo' ? 'Zoo exhibits are not in the web map yet.' : 'Its places are outside the web map.') : a.locked ? 'Finish the story milestone first (or turn on free play).' : '';
      out += `<div class="jr-card${a.done || a.selected ? ' hot' : ''}"><div class="jr-row"><div class="jr-grow"><div class="jr-name">${esc(a.name)}</div><p>${esc(a.hint)}</p>${facts}${note ? `<div class="sm dimtxt">${esc(note)}</div>` : ''}</div><div class="jr-side"><button class="btn chip" data-act="select" data-v="${a.id}" type="button"${dis ? ' disabled' : ''}>${state}</button><span class="caps sm">${a.found} / ${a.total}</span></div></div></div>`;
    }
    return out;
  }
  tab_field() {
    const S = this.S, j = S.ix.journal, loop = j.mem; let out = `<div class="jr-sec"><h3>Wildlife</h3><span class="caps sm">${Object.keys(j.species).length} / ${Object.keys(SPECIES).length}</span></div><p class="jr-intro">Stand near an animal and watch it for a moment: within eight metres, a second and a half.</p><div class="jr-grid2">`;
    for (const k of Object.keys(SPECIES)) {
      const sp = SPECIES[k], seen = j.species[k];
      out += `<div class="jr-card${seen ? '' : ' dim'}"><div class="jr-name">${seen ? esc(sp.name) : '? ? ?'}</div><p>${seen ? esc(sp.fact) : 'Not seen yet.'}</p>${seen ? `<div class="caps sm">First seen at ${esc(seen.place || 'Greenville')}, ${esc(seen.clock || '')}</div>` : ''}</div>`;
    }
    out += `</div><div class="jr-sec"><h3>Hidden spots</h3><span class="caps sm">${S.ix.spots.foundCount()} / ${SPOT_LIST.length}</span></div><p class="jr-intro">Quiet places along the trail and in the parks. Each one leaves you a postcard frame.</p>`;
    for (const s of SPOT_LIST) {
      const f = j.spots[s.id];
      out += `<div class="jr-card${f ? '' : ' dim'}"><div class="jr-name">${f ? esc(s.name) : 'An undiscovered place'}</div><p>${esc(f ? s.lore : s.hint)}</p>${f ? `<div class="caps sm">Found ${esc(f.clock || '')} · ${esc(s.reward && s.reward.name || '')} frame</div>` : ''}</div>`;
    }
    out += `<div class="jr-sec"><h3>Three Parks Loop</h3></div><div class="jr-card dim"><p>Checkpoints reached: <b>${loop.checkpoints | 0}</b> · Loops finished: <b>${loop.loops | 0}</b> · Press R to draw the route.</p></div>`;
    return out;
  }
  tab_lore() {
    const S = this.S, L = S.lore, read = new Set(L.readIds()); let out = `<div class="jr-sec"><h3>Lore log</h3><span class="caps sm">${read.size} / ${L.cards.length} · ${L.percent()}%</span></div><p class="jr-intro">Stand at a landmark, park or historic marker and press F to read its plaque. Each new one pays 15 Rabbit Bucks.</p>`;
    const cards = [...L.cards].sort((a, b) => (read.has(b.id) - read.has(a.id)));
    for (const c of cards) {
      if (read.has(c.id)) out += `<div class="jr-card" data-act="lore"><div class="jr-name">${esc(c.title)}</div><p>${esc(c.one)}</p><div class="lore-more hidden"><p>${esc(c.detail)}</p><div class="caps sm">Source: ${esc(c.src)}</div></div></div>`;
      else { const pl = S.data.place(c.key); out += `<div class="jr-card dim"><div class="jr-name">An unread ${c.kind === 'landmark' ? 'plaque' : c.kind === 'park' ? 'park marker' : 'neighbourhood marker'}</div><div class="caps sm">near ${esc(pl ? pl.n : c.key.replace(/_/g, ' '))}</div></div>`; }
    }
    return out;
  }
  tab_postcards() {
    const S = this.S, list = this.postcards.list, frames = S.ix.journal.frames, nice = (m) => [m.short || (m.date ? new Date(m.date + 'T12:00').toLocaleDateString(undefined, { month: 'short', day: 'numeric' }) : ''), m.season ? m.season[0].toUpperCase() + m.season.slice(1) : '', m.clock].filter(Boolean).join(' · ');
    let out = `<div class="jr-sec"><h3>Postcards</h3><span class="caps sm">${list.length} saved</span></div><div class="caps sm jr-frames">Frames ${frames.length + 1} / ${SPOT_LIST.length + 1}</div>`;
    if (!list.length) return out + `<div class="jr-card dim">No postcards yet. Press P anywhere to step out of the moment, frame it, and press Enter to keep it.</div>`;
    out += `<div class="jr-pgrid">`;
    for (const m of list) out += `<button class="jr-pc" data-act="pc" data-v="${esc(m.id)}" type="button"><span class="jr-pcimg">${m.thumb ? `<img src="${esc(m.thumb)}" alt="">` : '<i></i>'}</span><span class="jr-pcplace">${esc(m.place)}</span><span class="caps sm">${esc(nice(m))}</span></button>`;
    return out + '</div>';
  }
  tab_stats() {
    const S = this.S, D = S.data, st = S.st, j = S.ix.journal, pf = S.parksFound(), found = S.save.data.progress.found;
    const tile = (n, l) => `<div class="jr-stat"><b>${n}</b><span class="caps sm">${l}</span></div>`;
    const statues = found.filter(k => k.startsWith('photo:')).length, tips = st.tips.length;
    let out = `<div class="jr-sec"><h3>Stats</h3></div><div class="jr-stats">` + tile(S.save.bucks(), 'Rabbit Bucks') + tile(`${st.done.length}/${D.quests.filter(q => q.reach).length}`, 'Quests done') + tile(`${pf[0]}/${D.parks.length}`, 'Parks found') +
      tile(`${S.lore.readIds().length}/${S.lore.cards.length}`, 'Lore read') + tile(`${Object.keys(j.species).length}/${Object.keys(SPECIES).length}`, 'Wildlife') + tile(`${S.ix.spots.foundCount()}/${SPOT_LIST.length}`, 'Hidden spots') +
      tile(this.postcards.list.length, 'Postcards') + tile(st.meals | 0, 'Meals eaten') + tile(`${statues}/${D.statues.length}`, 'Statue photos') + tile(`${Object.keys(S.minigames.st.completed).length}/${S.minigames.list.length}`, 'Activities done') + `</div>`;
    out += `<div class="jr-sec"><h3>Trail tips learned</h3><span class="caps sm">${tips} / ${D.tips.length}</span></div>`;
    if (!tips) out += `<div class="jr-card dim">Chat with the residents to pick up tips.</div>`;
    for (const id of st.tips) out += `<div class="jr-card"><p>${esc(S.tip(id))}</p></div>`;
    return out;
  }
  async lightbox(id) {
    const m = this.postcards.list.find(x => x.id === id); if (!m) return; const full = await this.postcards.fullURL(id), lb = this.q('.jr-lightbox'), src = full || m.thumb;
    const cap = [m.date, m.clock, m.frame_name || m.frame, m.grade && m.grade !== 'Natural' ? m.grade : ''].filter(Boolean).join(' · ');
    lb.innerHTML = `<div class="lb-box">${src ? `<img src="${esc(src)}" alt="">` : '<div class="jr-card dim">The picture is no longer stored on this device.</div>'}<div class="lb-cap"><div><div class="jr-name">${esc(m.place)}</div><div class="caps sm">${esc(cap)}</div></div><div class="lb-btns"><button class="btn chip" data-act="pcdl" data-v="${esc(id)}" type="button">Download</button><button class="btn chip" data-act="pcdel" data-v="${esc(id)}" type="button">Delete</button><button class="btn chip" data-act="pcx" type="button">Close</button></div></div></div>`;
    lb.classList.remove('hidden');
  }
}
