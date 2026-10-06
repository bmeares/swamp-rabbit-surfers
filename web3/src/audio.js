// Stream the game's recorded ambience after a user gesture, outside startup.
export class Audio {
  constructor({ BASE, ui, player, getHour, meta }) {
    Object.assign(this, { BASE, ui, player, getHour, meta });
    player.realAudio = this;
    this.tracks = new Map(); this.info = {}; this.enabled = false; this.birdT = 25;
    const unlock = () => this.unlock();
    addEventListener('pointerdown', unlock); addEventListener('keydown', unlock);
    addEventListener('srs:coins', e => { if (e.detail.gain > 0) this.effect('coin_pickup'); });
    const bell = player.onBell; player.onBell = () => { bell?.(); this.effect('bicycle_bell'); };
    addEventListener('pagehide', () => { for (const a of this.tracks.values()) a.pause(); });
  }
  async unlock() {
    if (this.loading || this.enabled) return;
    this.loading = true;
    try {
      const r = await fetch(this.BASE + 'audio/manifest.json'); if (!r.ok) throw new Error('audio manifest unavailable');
      this.info = await r.json(); this.enabled = true;
    } catch (error) { console.warn('ambience', error); }
    this.loading = false;
  }
  track(name, loop = false) {
    if (!this.tracks.has(name)) { const a = new window.Audio(this.BASE + 'audio/' + name + '.ogg'); a.loop = loop; a.preload = 'none'; this.tracks.set(name, a); }
    return this.tracks.get(name);
  }
  gain(name, bus) { return Math.min(1, 10 ** ((this.info[name]?.gain_db || 0) / 20) * (this.ui.settings.volume.master ?? 1) * (this.ui.settings.volume[bus] ?? 1)); }
  effect(name) {
    if (!this.enabled || !this.ui.playing) return;
    const a = this.track(name); a.volume = this.gain(name, 'sfx'); a.currentTime = 0; a.play().catch(() => {});
  }
  update(dt) {
    if (!this.enabled) return;
    const playing = this.ui.playing, p = this.player.pos;
    const falls = this.meta.landmarks.find(l => l.id === 'falls_park') || { x: 0, z: 95.6 };
    const d = Math.hypot(p.x - falls.x, p.z - falls.z);
    const levels = { wind_light: 1, river_falls_near: Math.max(0, 1 - d / 50), river_falls_far: Math.max(0, 1 - d / 100) * Math.min(1, d / 35) };
    for (const [name, level] of Object.entries(levels)) {
      if (!this.tracks.has(name) && (!playing || level === 0)) continue;
      const a = this.track(name, true), target = playing ? level * this.gain(name, 'ambience') : 0;
      a.volume += (target - a.volume) * Math.min(1, dt * 2);
      if (target > 0 && a.paused) { a.volume = target; a.play().catch(() => {}); }
      if (target === 0 && a.volume < .001) a.pause();
    }
    if (playing && (this.birdT -= dt) <= 0) {
      this.birdT = 25 + Math.random() * 20;
      if (this.getHour() >= 6 && this.getHour() < 20) {
        const a = this.track('bird_cardinal_1'); a.volume = this.gain('bird_cardinal_1', 'ambience'); a.currentTime = 0; a.play().catch(() => {});
      }
    }
  }
}
