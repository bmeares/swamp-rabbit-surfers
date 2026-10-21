// The Settings volume sliders reach every track the audio module plays, including music.
// usage: node web3/tools/check_audio.mjs
import assert from 'node:assert/strict';

// The audio module lives in the browser (window.Audio, window CustomEvents); stub just enough for Node.
globalThis.addEventListener ||= () => {};
globalThis.window ||= {};
globalThis.window.Audio ||= class { constructor(src) { this.src = src; this.volume = 1; this.paused = true; this.currentTime = 0; } play() { this.paused = false; return Promise.resolve(); } pause() { this.paused = true; } };

const { Audio, mixGain } = await import('../src/audio.js');

// mixGain is the recorded level at a Settings volume (Godot apply_volumes): the file's mix gain times Master and the bus.
assert.equal(mixGain({}, 'music'), 1);
assert.equal(mixGain({ master: 1, music: 0.4 }, 'music'), 0.4);
assert.equal(mixGain({ master: 0.5, music: 0.4 }, 'music'), 0.2);
assert.equal(mixGain({ master: 1, music: 0 }, 'music'), 0, 'a Music slider at 0% silences music');
assert.equal(mixGain({ master: 0, music: 1 }, 'music'), 0, 'a Master slider at 0% silences music');
assert.ok(Math.abs(mixGain({ master: 1, music: 0.5 }, 'music', 6) - Math.min(1, 10 ** (6 / 20) * 0.5)) < 1e-9, 'the file mix gain joins Master and the bus');

const ui = { settings: { volume: { master: 0.5, music: 0.4 } }, playing: true };
const player = { pos: { x: 0, y: 0, z: 0 }, onBell: () => {} };
const audio = new Audio({ BASE: '', ui, player, getHour: () => 12, meta: { landmarks: [] } });

const song = audio.music('audio/greenville.mp3');
assert.equal(song.loop, true);
assert.equal(song.volume, 0.2, 'the concert song plays at Master x Music, not full volume');
assert.equal(audio.tracks.get('music:audio/greenville.mp3'), song, 'the song is reused across concerts');

// A change in the Sound tab updates a playing song at once (the srs:settings hook calls applyVolumes).
ui.settings.volume.music = 1;
audio.applyVolumes();
assert.equal(song.volume, 0.5);
ui.settings.volume.music = 0;
audio.applyVolumes();
assert.equal(song.volume, 0, 'dragging Music to 0% silences the song while it plays');
ui.settings.volume.master = 0;
ui.settings.volume.music = 0.6;
audio.applyVolumes();
assert.equal(song.volume, 0);

console.log('AUDIO PASS: Settings Master/Music reach the concert song (applied on start and live), and zero silences it.');
