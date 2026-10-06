// Quests (game/content/content.gd quests section): chains from quests.json with steps go_to / talk_to / deliver / ride_mode_distance / photo / eat_at / hang_hammock /
// fly_through / land_at, rewards in Rabbit Bucks (+ an unlock), the quest log text, and the goals the HUD / minimap / map / world beacons point at.
// State lives in Save.mod('story'): { quests: {id: {step, n, l0}}, done: [id], flags: [...], tips: [...] }.
import { toast, inRings, dist2 } from './util.js';

export const RING_R = 6.0;

export class Quests {
  constructor(S) { this.S = S; this.rings = []; this.lastPos = null; this.track = null; this.t = 0; }
  get st() { return this.S.st; }
  get data() { return this.S.data; }
  q(id) { return this.data.quest[id]; }
  // a quest whose destinations are all inside the web map (data-driven by tools/story_data.py)
  reachable(q) { return !!(q && q.reach); }
  active() { return Object.keys(this.st.quests).filter(id => this.q(id) && this.reachable(this.q(id))); }
  isDone(id) { return this.st.done.includes(id) || (this.st.story_completed || []).includes(id); }
  // a prerequisite that lives beyond the web map cannot be met here, so it does not lock the chain
  prereqMet(q) { return q.requires == null || this.isDone(q.requires) || !this.reachable(this.q(q.requires)); }
  available() { return this.data.quests.filter(q => !this.isDone(q.id) && !this.st.quests[q.id] && this.prereqMet(q) && this.reachable(q)); }
  beyond() { return this.data.quests.filter(q => !this.reachable(q)); }
  step(id) { return this.q(id).steps[this.st.quests[id].step | 0]; }
  start(id) {
    const q = this.q(id), st = this.st; if(q?.repeatable && st.done.includes(id)) st.done.splice(st.done.indexOf(id),1); if (!q || st.done.includes(id) || st.quests[id]) return false;
    if (!this.reachable(q)) { toast('That quest travels beyond the current map.'); return false; }
    if (!this.prereqMet(q)) { toast(`Finish "${this.q(q.requires).title}" first.`); return false; }
    st.quests[id] = { step: 0, n: 0 }; this.begin(id); this.S.commit(`New quest: ${q.title} (J for the journal)`);
    if (!this.track || !st.quests[this.track]) this.track = id;
    return true;
  }
  begin(id) {
    const q = this.q(id); if (!q || !this.reachable(q) || !this.st.quests[id]) return;
    const sp = this.step(id), qs = this.st.quests[id];
    if(sp.type==='deliver' && qs.cargo>0)qs.n=1;
    if (sp.type === 'fly_through') {
      const c = this.data.place(sp.near); if (!c || c.x == null) return;
      for (let i = 0; i < sp.rings; i++) {
        const a = Math.PI * 2 * i / sp.rings, x = c.x + Math.cos(a) * (80 + 20 * (i % 3)), z = c.z + Math.sin(a) * (80 + 20 * (i % 3)), dy = 25 + 5 * (i % 4);
        this.rings.push({ x, z, a, dy, quest: id, y: this.S.groundAt(x, z) + dy });
      }
      this.S.markers?.ringsDirty();
    }
    if (sp.type === 'land_at') qs.l0 = this.S.player.landings | 0;
  }
  advance(id) {
    const st = this.st, qs = st.quests[id], q = this.q(id); if (!qs) return;
    qs.step++; qs.n = 0;
    if (qs.step < q.steps.length) { this.begin(id); toast(`${q.title}: next, ${this.describe(q.steps[qs.step])}`); this.S.save.patch({}); return; }
    const first = !(st.story_completed || []).includes(id);
    delete st.quests[id]; st.done.push(id); st.story_completed ||= []; if(!st.story_completed.includes(id))st.story_completed.push(id);
    this.S.save.addBucks(q.reward_bucks | 0);
    const owned = this.S.save.data.progress.owned; if (q.unlock && !owned.includes(q.unlock)) owned.push(q.unlock);
    if(first && q.vehicle_reward && !owned.includes(q.vehicle_reward))owned.push(q.vehicle_reward);
    if (this.track === id) this.track = this.active()[0] || null;
    this.S.commit(`Quest complete: ${q.title}! +${q.reward_bucks} Rabbit Bucks${q.unlock ? ', unlocked ' + q.unlock.replace(/_/g, ' ') : ''}`);
    window.dispatchEvent(new CustomEvent('srs:quest-done', { detail: { id, title: q.title } }));
  }
  // event-driven steps: talk_to npc, photo place, eat_at business, hang_hammock near
  event(type, what) {
    for (const id of this.active()) {
      const sp = this.step(id); if (sp.type !== type) continue;
      const key = { talk_to: 'npc', eat_at: 'business', photo: 'place', hang_hammock: 'near' }[type]; let ok = sp[key] === what;
      if (type === 'photo' || type === 'hang_hammock') { const at = this.data.place(sp[key]); const p = this.S.player.pos; ok = !!at && at.on && dist2(p.x, p.z, at.x, at.z) < (type === 'photo' ? 60 : 400); }
      if (ok) this.advance(id);
    }
    this.S.minigames && this.S.minigames.onEvent(type, what);
  }
  describe(sp) {
    const D = this.data, n = (id) => D.placeName(id);
    switch (sp.type) {
      case 'service': case 'concert': return sp.label + ' at ' + n(sp.place);
      case 'go_to': return 'go to ' + n(sp.place);
      case 'talk_to': return 'talk to ' + D.npcName(sp.npc);
      case 'photo': return `photograph ${n(sp.place)} (P)`;
      case 'ride_mode_distance': return `${sp.mode === 'bus' ? 'ride the bus' : sp.mode} ${sp.meters} m`;
      case 'deliver': return `take the ${sp.item.replace(/_/g, ' ')} from ${n(sp.from)} to ${n(sp.to)}`;
      case 'eat_at': return 'eat at ' + n(sp.business);
      case 'hang_hammock': return 'hang a hammock near ' + n(sp.near);
      case 'fly_through': return `fly through ${sp.rings} rings near ${n(sp.near)}`;
      case 'land_at': return 'land at ' + n(sp.place);
    }
    return sp.type;
  }
  // progress text for the current step ("1200 / 2000 m", "ring 3 / 10", "pick up", "deliver it")
  progress(id) {
    const qs = this.st.quests[id]; if (!qs) return '';
    const sp = this.step(id);
    if (sp.type === 'ride_mode_distance') return `${Math.round(qs.n)} / ${sp.meters} m`;
    if (sp.type === 'deliver') return qs.n ? 'deliver it' : 'pick up';
    if (sp.type === 'fly_through') return `${qs.n | 0} / ${sp.rings} rings`;
    return '';
  }
  // where the current step points: [{x, z, label, quest}] (talk_to follows the live NPC)
  goals(id) {
    const qs = this.st.quests[id]; if (!qs || !this.q(id)) return [];
    const sp = this.step(id), D = this.data, out = [], P = (pid, label) => { const p = D.place(pid); if (p && p.on) out.push({ x: p.x, z: p.z, label: label || p.n, quest: id }); };
    switch (sp.type) {
      case 'service': case 'concert': P(sp.place,sp.label); break;
      case 'go_to': P(sp.place); break;
      case 'photo': P(sp.place, 'Photo: ' + D.placeName(sp.place)); break;
      case 'deliver': P(qs.n ? sp.to : sp.from, (qs.n ? 'Deliver: ' : 'Pick up: ') + D.placeName(qs.n ? sp.to : sp.from)); break;
      case 'eat_at': { const r = D.rest[sp.business]; if (r) out.push({ x: r.x, z: r.z, label: 'Eat: ' + r.name, quest: id }); else P(sp.business, 'Eat: ' + D.placeName(sp.business)); break; }
      case 'hang_hammock': P(sp.near, 'Hammock: ' + D.placeName(sp.near)); break;
      case 'land_at': P(sp.place); break;
      case 'talk_to': { const w = this.S.whereNpc(sp.npc); if (w) out.push({ x: w.x, z: w.z, label: D.npcName(sp.npc), quest: id }); break; }
      case 'fly_through': for (const r of this.rings) if (r.quest === id) out.push({ x: r.x, z: r.z, label: 'Ring', quest: id }); break;
    }
    return out;
  }
  // per frame: movement, arrivals, deliveries, rings
  tick(dt, p, mode) {
    const here = [p.pos.x, p.pos.z], moved = this.lastPos ? Math.min(dist2(here[0], here[1], this.lastPos[0], this.lastPos[1]), 60 * dt) : 0; this.lastPos = here;
    for (const id of this.active()) {
      const sp = this.step(id), qs = this.st.quests[id];
      switch (sp.type) {
        case 'go_to': {
          const pl = this.data.place(sp.place); if (!pl || !pl.on) break;
          const pk = pl.park ? this.S.parkRings(sp.place) : null;
          if (pk ? inRings(pk, here[0], here[1]) : dist2(here[0], here[1], pl.x, pl.z) < 20) this.advance(id);
          break;
        }
        case 'ride_mode_distance': if (mode === sp.mode) { qs.n += moved; if (qs.n >= sp.meters) this.advance(id); } break;
        case 'deliver': {
          const t = qs.n === 0 ? sp.from : sp.to, d = this.data.place(t);
          if (d && d.on && dist2(here[0], here[1], d.x, d.z) < 12) {
            if (qs.n === 0) { qs.n = 1; qs.cargo=sp.batch_size||1; toast(`Picked up the ${sp.item.replace(/_/g, ' ')}. Deliver it to ${this.data.placeName(sp.to)}.`); this.S.save.patch({}); } else {qs.cargo=Math.max(0,(qs.cargo||1)-1);this.advance(id);}
          }
          break;
        }
        case 'land_at': { const d = this.data.place(sp.place); if (d && d.on && (p.landings | 0) > (qs.l0 | 0) && dist2(here[0], here[1], d.x, d.z) < 1500) this.advance(id); break; }
      }
    }
    for (const r of this.rings.slice()) {
      if (!this.st.quests[r.quest]) { this.rings.splice(this.rings.indexOf(r), 1); this.S.markers?.ringsDirty(); continue; }
      if (Math.hypot(p.pos.x - r.x, p.pos.y - r.y, p.pos.z - r.z) < RING_R) {
        this.rings.splice(this.rings.indexOf(r), 1); this.S.markers?.ringsDirty();
        const qs = this.st.quests[r.quest]; qs.n++; const sp = this.step(r.quest); toast(`Ring ${qs.n}/${sp.rings}`); if (qs.n >= sp.rings) this.advance(r.quest);
      }
    }
  }
  // the log as text (also used by tests): active quests, available ones, counts
  log() {
    const out = ['QUESTS'];
    for (const id of this.active()) out.push(`- ${this.q(id).title}: ${this.describe(this.step(id))}`);
    for (const q of this.available().slice(0, 5)) out.push(`  available: ${q.title} (ask ${this.data.npcName(q.giver)})`);
    out.push(`done: ${this.st.done.length} / ${this.data.quests.filter(q => q.reach).length}`); return out.join('\n');
  }
}
