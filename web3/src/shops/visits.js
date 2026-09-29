// Museum visits and the library book return (content.gd VISITS): F at the entrance pays once per game day (+25 for a museum, +10 for the book return); a second visit the same day
// only gets the "come back tomorrow" line. Landmark coordinates are the real ones; the web build has no entrance empties, so the spot is the facade the landmark's sign is on (baked `x, z`, 9 m).
import { toast, emit } from '../story/util.js';

export const VISIT_R = 9;
export class Visits {
  constructor(S, list) { this.S = S; this.list = list; this.by = Object.fromEntries(list.map(v => [v.id, v])); }
  key(v) { return `${v.id}:${this.S.env ? this.S.env.day | 0 : 0}`; }
  doneToday(v) { return this.S.st.flags.includes(this.key(v)); }
  nearest(px, pz) {
    let best = null, bd = 1e9; for (const v of this.list) { const r = v.r || VISIT_R, d = Math.hypot(v.x - px, v.z - pz); if (d < r && d < bd) { bd = d; best = v; } } return best;
  }
  prompt(v) { return v.kind === 'return' ? (this.doneToday(v) ? `${v.name}: book return (full today)` : `Return a library book  (+${v.bucks})`) : (this.doneToday(v) ? `${v.name}  (visited today)` : `Visit ${v.name}  (+${v.bucks})`); }
  visit(v) {
    const S = this.S;
    if (this.doneToday(v)) { toast(v.again); return false; }
    S.st.flags.push(this.key(v));
    S.st.visits = (S.st.visits | 0) + 1; S.save.addBucks(v.bucks); S.commit(`${v.msg} +${v.bucks} Rabbit Bucks`);
    emit('srs:visit', { id: v.id, bucks: v.bucks }); return true;
  }
}
