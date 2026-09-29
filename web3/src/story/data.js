// Story data (public/story/story.json, baked by tools/story_data.py from game/data/content/*): quests, dialogue, NPC cards, restaurants, lore cards, minigames, tips.
import { norm } from './util.js';

export class StoryData {
  constructor(d) {
    Object.assign(this, d);
    this.quest = {}; for (const q of d.quests) this.quest[q.id] = q;
    this.rest = {}; for (const r of d.restaurants) this.rest[r.id] = r;
    this.tipById = {}; for (const t of d.tips) this.tipById[t.id] = t.text;
    this.parkBy = {}; for (const p of d.parks) this.parkBy[norm(p.name)] = p;
    this.nbBy = {}; for (const n of d.neighborhoods) this.nbBy[n.name] = n;
  }
  static async load(BASE) { const r = await fetch(BASE + 'story/story.json'); if (!r.ok) throw new Error('story.json ' + r.status); return new StoryData(await r.json()); }
  npc(id) { return this.npcs[id] || null; }
  npcName(id) { return this.npcs[id] ? this.npcs[id].name : String(id).replace(/_/g, ' '); }
  // place id -> {n, x, z, on, park} (landmarks, restaurants, hammock spots, parks referenced by quests)
  place(id) { return this.places[id] || null; }
  placeName(id) { const p = this.places[id]; if (p) return p.n; const r = this.rest[id]; return r ? r.name : String(id).replace(/_/g, ' '); }
  // where an NPC is at `hour`: their scheduled slot on the map, else home (null when off the map)
  npcSpot(id, hour) {
    const n = this.npcs[id]; if (!n) return null;
    for (const s of n.sched) if (hour >= s[0] && hour < s[1]) return s[2] != null ? { x: s[2], z: s[3], place: s[4] } : null;
    return n.home ? { x: n.home[0], z: n.home[1], place: 'home' } : null;
  }
}
