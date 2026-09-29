// Explore layer (game/interact/spots.gd, sightings.gd, explore.gd): the journal (localStorage), hidden spots with a title card, wildlife sightings,
// the journal page (J) and photo mode (P, Enter saves a postcard PNG). Wildlife is a handful of instanced procedural animals (wildlife.js).
import SPOTS from './data/spots.json' with { type: 'json' };

const BOUNDS = [-2304, -2304, 1280, 1024];   // the web map (tile grid); spots outside it cannot be reached
export const SPOT_LIST = SPOTS.spots.filter(s => s.x >= BOUNDS[0] && s.x <= BOUNDS[2] && s.z >= BOUNDS[1] && s.z <= BOUNDS[3]);
export const SPOT_TOTAL = SPOTS.spots.length;

// persistent explorer state: lives in Save.mod('journal') when a save store is given (saved with the rest), else in memory (tests)
export class Journal {
  constructor(save) {
    const def = { spots: {}, species: {}, frames: [], bucks: 0, photos: 0, loops: 0, checkpoints: 0 };
    this.save = save || null;
    this.mem = save && save.mod ? save.mod('journal', def) : def;
    for (const k in def) if (this.mem[k] === undefined) this.mem[k] = def[k];
  }
  get spots() { return this.mem.spots; } get species() { return this.mem.species; } get frames() { return this.mem.frames; }
  commit() { if (this.save && this.save.patch) this.save.patch({}); }
}

export class Spots {
  constructor(ix) { this.ix = ix; this.t = 0; this.shown = 0; this.lastFound = ""; this.queue = []; this.list = SPOT_LIST; }
  inside(s, x, y, z) {
    if (Math.hypot(x - s.x, z - s.z) > s.radius_m) return false;
    const h = y - this.ix.world.hf.at(x, z);
    return h >= s.above_ground_m[0] && h <= s.above_ground_m[1];
  }
  at(x, y, z) { for (const s of SPOT_LIST) if (this.inside(s, x, y, z)) return s; return null; }
  foundCount() { return SPOT_LIST.filter(s => this.ix.journal.spots[s.id]).length; }
  update(dt, p) {
    this.t -= dt; if (this.t > 0) return; this.t = 0.25;
    if (this.queue.length && !this.ix.photo.active) this.show(this.queue.shift());
    for (const s of SPOT_LIST) if (!this.ix.journal.spots[s.id] && this.inside(s, p.pos.x, p.pos.y, p.pos.z)) { this.find(s); break; }
  }
  find(s) {
    const j = this.ix.journal; if (j.spots[s.id]) return;
    j.spots[s.id] = this.ix.when();
    if (s.reward && s.reward.kind === 'frame' && !j.frames.includes(s.reward.id)) j.frames.push(s.reward.id);
    j.commit(); this.lastFound = s.id;
    if (this.ix.photo.active) this.queue.push(s); else this.show(s);
  }
  show(s) {
    this.shown++;
    this.ix.ui.showCard(`HIDDEN SPOT  ·  ${this.foundCount()} OF ${SPOT_LIST.length}`, s.name, s.lore, s.reward && s.reward.kind === 'frame' ? 'POSTCARD FRAME UNLOCKED  ·  ' + String(s.reward.name).toUpperCase() : '');
  }
}

export const SPECIES = {
  mallard: { name: 'Mallard', fact: 'Only the hen quacks; the drake with the glossy green head just whistles.' },
  heron: { name: 'Great Blue Heron', fact: 'It stands motionless in the Reedy shallows, waiting for a fish to wander by.' },
  squirrel: { name: 'Eastern Gray Squirrel', fact: 'It buries thousands of acorns a fall and forgets many; every one forgotten is a future oak.' },
  cottontail: { name: 'Eastern Cottontail', fact: 'Freezes first and runs second. The white tail is a flag for the rest of the rabbits.' },
};

// looking time on any animal within 8 m and a 25 degree cone of the view builds up; 1.5 s stamps the species once per save
export class Sightings {
  constructor(ix) { this.ix = ix; this.looking = {}; this.stamped = 0; this.t = 0; this.RANGE = 8; this.LOOK_S = 1.5; this.CONE = 0.906; this.STEP = 0.1; }
  update(dt, p, camera) {
    this.t -= dt; if (this.t > 0) return; this.t = this.STEP;
    const wl = this.ix.wildlife; if (!wl) return;
    const j = this.ix.journal, eye = camera.position, fwd = this.ix.tmpDir.set(0, 0, -1).applyQuaternion(camera.quaternion);
    const now = {};
    for (const a of wl.sightable()) {
      if (j.species[a.species] || now[a.species]) continue;
      if (Math.hypot(a.x - p.pos.x, a.z - p.pos.z) > this.RANGE) continue;
      const tx = a.x - eye.x, ty = a.y + 0.15 - eye.y, tz = a.z - eye.z, l = Math.hypot(tx, ty, tz);
      if (l < 0.05 || (fwd.x * tx + fwd.y * ty + fwd.z * tz) / l < this.CONE) continue;
      now[a.species] = a;
    }
    for (const k of Object.keys(this.looking)) if (!now[k]) delete this.looking[k];
    for (const k of Object.keys(now)) { this.looking[k] = (this.looking[k] || 0) + this.STEP; if (this.looking[k] >= this.LOOK_S - 0.001) { this.stamp(k, now[k]); delete this.looking[k]; } }
  }
  stamp(sp, a) {
    const j = this.ix.journal; if (j.species[sp]) return;
    const w = this.ix.when(); w.place = this.ix.placeName(a.x, a.z); j.species[sp] = w; j.commit(); this.stamped++;
    const info = SPECIES[sp] || { name: sp, fact: '' };
    this.ix.ui.toast(`New in your journal  ·  ${Object.keys(j.species).length} / ${Object.keys(SPECIES).length}\n${info.name}\n${info.fact}`, 6);
  }
}

// photo mode + journal page
const HIDE = ['hudroot', 'hud', 'mode', 'hint', 'touch', 'ix-caption'];   // HUD, debug text, touch layer
export class Explore {
  constructor(ix) { this.ix = ix; this.active = false; this.snaps = 0; this.open = false; }
  enter() {
    if (this.active) return; this.active = true;
    const ui = this.ix.ui; if (!ui.on) return;
    ui.photo.style.display = 'block'; ui.photo.firstChild.textContent = 'Enter: save postcard   P: back';
    for (const id of HIDE) { const e = document.getElementById(id); if (e) { e.dataset.ixvis = e.style.visibility; e.style.visibility = 'hidden'; } }
  }
  exit() {
    if (!this.active) return; this.active = false;
    const ui = this.ix.ui; if (!ui.on) return;
    ui.photo.style.display = 'none';
    for (const id of HIDE) { const e = document.getElementById(id); if (e && e.dataset.ixvis !== undefined) { e.style.visibility = e.dataset.ixvis; delete e.dataset.ixvis; } }
  }
  // render once more and compose the postcard: cream border (or the unlocked frame colours), caption line
  snap() {
    const ix = this.ix, r = ix.renderer; this.snaps++; ix.journal.mem.photos++; ix.journal.commit();
    if (!r || typeof document === 'undefined') return null;
    r.render(ix.scene, ix.camera);
    const src = r.domElement, w = src.width, h = src.height, b = Math.round(Math.min(w, h) * 0.045), cap = Math.round(b * 1.8);
    const c = document.createElement('canvas'); c.width = w + b * 2; c.height = h + b + cap; const g = c.getContext('2d');
    const frame = SPOTS.default_frame, last = SPOT_LIST.find(s => s.id === ix.spots.lastFound), fr = (last && last.reward.kind === 'frame') ? last.reward : frame;
    g.fillStyle = fr.border; g.fillRect(0, 0, c.width, c.height); g.strokeStyle = fr.rule; g.lineWidth = Math.max(2, b * 0.08); g.strokeRect(b * 0.6, b * 0.6, c.width - b * 1.2, c.height - b * 1.2);
    g.drawImage(src, b, b, w, h);
    g.fillStyle = fr.ink; g.font = `italic ${Math.round(cap * 0.42)}px Georgia, serif`; g.textAlign = 'center';
    g.fillText(`${ix.placeName(ix.player.pos.x, ix.player.pos.z)}  -  ${ix.clockText(ix.hour)}`, c.width / 2, h + b + cap * 0.62);
    c.toBlob(bl => { if (!bl) return; const a = document.createElement('a'); a.href = URL.createObjectURL(bl); a.download = 'swamp-rabbit-postcard-' + Date.now() + '.png'; a.click(); setTimeout(() => URL.revokeObjectURL(a.href), 4000); });
    ix.ui.toast('Postcard saved.', 2.5); ix.event?.('photo');
    window.dispatchEvent(new CustomEvent('srs:postcard', { detail: { canvas: c, place: ix.placeName(ix.player.pos.x, ix.player.pos.z), clock: ix.clockText(ix.hour), frame: fr.name || 'Cream' } }));   // story/ + ui/journal.js keep it in the Postcards page
    return c;
  }
  toggleJournal() {
    const ui = this.ix.ui; this.open = !this.open; if (!ui.on) return;
    const j = this.ix.journal, el = ui.journal;
    if (!this.open) { el.style.display = 'none'; return; }
    const sp = Object.keys(SPECIES).map(k => { const v = j.species[k], i = SPECIES[k]; return v ? `<div class="row"><span>${i.name}</span><i>${v.place || ''} ${v.clock || ''}</i></div>` : `<div class="row dim"><span>? ? ?</span><i></i></div>`; }).join('');
    const st = SPOT_LIST.map(s => { const v = j.spots[s.id]; return v ? `<div class="row"><span>${s.name}</span><i>${v.clock || ''}</i></div>` : `<div class="row dim"><span>${s.hint}</span><i></i></div>`; }).join('');
    el.innerHTML = `<div class="page"><h2>Field journal</h2><div class="dim">K to close (or click)</div><h3>Wildlife  ${Object.keys(j.species).length} / ${Object.keys(SPECIES).length}</h3>${sp}<h3>Hidden spots  ${this.ix.spots.foundCount()} / ${SPOT_LIST.length}</h3>${st}<h3>Three Parks Loop</h3><div class="row"><span>Checkpoints reached</span><i>${j.mem.checkpoints}</i></div><div class="row"><span>Rabbit Bucks</span><i>${j.mem.bucks}</i></div><div class="row"><span>Postcards</span><i>${j.mem.photos}</i></div></div>`;
    el.style.display = 'block'; el.onclick = () => { this.toggleJournal(); };
  }
}
