// The recorded level a track needs at a Settings volume (Godot audio.gd apply_volumes): the file's mix gain
// times Master and the track's bus. A slider at 0% silences the track (Godot mutes the bus at zero).
export const mixGain = (volume = {}, bus = 'sfx', gainDb = 0) =>
  Math.min(1, 10 ** (gainDb / 20) * (volume.master ?? 1) * (volume[bus] ?? 1));

// Stream the game's recorded ambience after a user gesture, outside startup.
export class Audio {
  constructor({ BASE, ui, player, getHour, meta }) {
    Object.assign(this, { BASE, ui, player, getHour, meta });
    player.realAudio = this;
    this.tracks = new Map(); this.info = {}; this.enabled = false; this.birdT = 25;
    this.buses = new Map();   // track name -> volume bus, so a Settings change re-applies its level (music: live)
    const unlock = () => this.unlock();
    addEventListener('pointerdown', unlock); addEventListener('keydown', unlock);
    addEventListener('srs:coins', e => { if (e.detail.gain > 0) this.effect('coin_pickup'); });
    addEventListener('srs:settings', e => { if (String(e.detail?.key || '').startsWith('volume.')) this.applyVolumes(); });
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
  gain(name, bus) { return mixGain(this.ui.settings.volume, bus, this.info[name]?.gain_db || 0); }
  // A song (the concert's Greenville recording) obeys the Music and Master sliders, applied at once and live:
  // the track is registered on the music bus so a Settings change updates it while it plays.
  music(src, loop = true) {
    const name = 'music:' + src;
    if (!this.tracks.has(name)) {
      const a = new window.Audio(src); a.loop = loop; a.preload = 'none';
      this.tracks.set(name, a); this.buses.set(name, 'music');
    }
    const a = this.tracks.get(name);
    a.volume = this.gain(name, 'music');
    return a;
  }
  applyVolumes() {
    for (const [name, bus] of this.buses) { const a = this.tracks.get(name); if (a) a.volume = this.gain(name, bus); }
  }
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
