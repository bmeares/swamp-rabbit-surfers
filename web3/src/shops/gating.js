// Vehicle unlock enforcement in story mode (game/main.gd _apply_play: `p.allowed = free_play ? FREE_MODES : ["walk"] + save.owned`; content.gd rent(): a BCycle adds "bike" for its
// 5 minutes). Free play unlocks everything (the Player reads `freePlay`). Owned modes come from `progress.owned` (Cafe shop, quest unlocks, dialogue `unlock:`). The plane is owned
// by the `plane` unlock (pilot licence) or free play. `?unlock=1` keeps everything open (tests / demos).
export const MODES = ['walk', 'bike', 'ebike', 'cargo_bike', 'scooter', 'skates', 'trishaw', 'jetpack'];   // = player.js MODES (the plane is separate)

export const LOCK_HINT = { cargo_bike: 'Buy a pizza cargo bike at the Reedy Rides.', scooter: 'Buy an electric scooter at the Reedy Rides.', bike: 'Buy a bike at the Swamp Rabbit Cafe, or rent a BCycle.', ebike: 'Buy the e-bike at the Swamp Rabbit Cafe (you need the bike first).', skates: 'Buy skates at the Swamp Rabbit Cafe.', trishaw: 'Buy the trishaw at the Swamp Rabbit Cafe.', jetpack: 'The jetpack is a reward: finish the licence quest chain.', plane: 'You need a pilot licence.' };
export class Gating {
  constructor(S, open = false, armed = false) { this.S = S; this.open = open; this.armed = armed; this.last = ''; this.rental = () => false; }   // armed: after a New Game / Continue from the title (srs:begin) or ?gate=1; `?notitle` dev sessions stay open
  allowedList() {
    const o = this.S.save.data.progress.owned || [], list = ['walk'];
    for (const m of MODES) if (m !== 'walk' && o.includes(m)) list.push(m);
    if (this.rental() && !list.includes('bike')) list.push('bike');
    if (o.includes('plane')) list.push('plane');
    return list;
  }
  // set the player's allowed set; a mode that is not allowed any more (rental over, a fresh story save) puts the rider back on foot
  apply(force = false) {
    const p = this.S.player; if (!p || !p.setAllowed) return;
    if (this.open || !this.armed || this.S.save.settings.freePlay) { if (this.last !== 'free') { this.last = 'free'; p.setAllowed(MODES); } return; }
    const list = this.allowedList(), key = list.join(); if (key === this.last && !force) return; this.last = key; p.setAllowed(list);
    const m = p.mode; if (m !== 'plane' && !list.includes(m) && !p.parked) p.setMode('walk');
  }
  can(mode) { return this.open || !this.armed || !!this.S.save.settings.freePlay || this.allowedList().includes(mode); }
}
