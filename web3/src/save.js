// Save + settings store (the web equivalent of user://save.json and user://settings.json).
// localStorage with an in-memory fallback (private windows / blocked storage never throw).
//   save     'srs.save.v1'      { v, pos:{x,z,y,heading}, mode, hour, freePlay, appearance:{}, progress:{bucks,owned:[],found:[]}, mods:{name:any}, savedAt }
//   settings 'srs.settings.v1'  { quality, renderRes, volume:{master,ambience,sfx,vehicle,music,ui}, minimap, minimapRotate, showFps, lookSens, ... }
// Other modules keep their own state under Save.mod('name') (objects are saved with the rest); progress/appearance are shared blobs.
// Events (window): 'srs:save' after every flush, 'srs:settings' {key,value} on every settings change.

const KEY_SAVE = 'srs.save.v1', KEY_SET = 'srs.settings.v1';
const mem = {};
const store = {
  get(k) { try { const v = localStorage.getItem(k); if (v != null) return v; } catch { /* blocked */ } return mem[k] ?? null; },
  set(k, v) { mem[k] = v; try { localStorage.setItem(k, v); } catch { /* blocked */ } },
  del(k) { delete mem[k]; try { localStorage.removeItem(k); } catch { /* blocked */ } },
};
const parse = (s) => { try { const o = JSON.parse(s); return o && typeof o === 'object' ? o : null; } catch { return null; } };

export const isMobile = () => matchMedia('(pointer: coarse)').matches || /[?&]touch=1/.test(location.search);

export const DEFAULT_SETTINGS = () => ({
  quality: isMobile() ? 'Basic' : 'High',          // Low: no shadows, 1x pixel ratio; High: shadows, up to 1.5x
  renderRes: 'Auto',                            // Auto / 720p / 1080p / Native
  volume: { master: 0.8, ambience: 0.8, sfx: 0.8, vehicle: 0.8, music: 0.6, ui: 0.8 },
  minimap: !isMobile(), minimapRotate: false, showFps: false,
  lookSens: 0.5,                                // touch look sensitivity 0.25..2 (Godot LOOK_DEFAULT 0.5)
  freePlay: false,
});

export const STARTER_BUCKS = 20;                // main.gd STARTER_BUCKS
export const newSave = (freePlay = false) => ({
  v: 1, pos: null, mode: 'bike', hour: null, freePlay, appearance: {},
  progress: { bucks: STARTER_BUCKS, owned: [], found: [] }, mods: {}, savedAt: 0,
});

class SaveStore {
  constructor() {
    this.slot = Math.max(1,Math.min(6,Number(store.get('srs.activeSlot'))||1));
    if(!store.get('srs.slot.1') && store.get(KEY_SAVE))store.set('srs.slot.1',store.get(KEY_SAVE));
    this.data = parse(store.get('srs.slot.'+this.slot));
    if (this.data && this.data.v !== 1) this.data = null;
    this.exists = !!this.data;
    if (!this.data) this.data = newSave();
    this.data.mods ||= {}; this.data.progress ||= { bucks: STARTER_BUCKS, owned: [], found: [] };
    const s = parse(store.get(KEY_SET)) || {};
    const d = DEFAULT_SETTINGS();
    this.settings = { ...d, ...s, volume: { ...d.volume, ...(s.volume || {}) } };
    this._dirty = false; this._t = 0;
  }
  has() { return this.exists; }
  mod(name, def = {}) { return (this.data.mods[name] ||= def); }
  patch(p) { Object.assign(this.data, p); this._dirty = true; }
  bucks() { return this.data.progress.bucks | 0; }
  addBucks(n) { this.data.progress.bucks = Math.max(0, this.bucks() + n); this._dirty = true; window.dispatchEvent(new CustomEvent('srs:coins', { detail: { bucks: this.bucks(), gain: n } })); }
  slots(){return Array.from({length:6},(_,i)=>({id:i+1,data:parse(store.get('srs.slot.'+(i+1)))}));}
  chooseSlot(id){const data=parse(store.get('srs.slot.'+id));if(!data)return false;this.slot=id;this.data=data;this.exists=true;this.settings.freePlay=!!data.freePlay;store.set('srs.activeSlot',String(id));return true;}
  newGame(freePlay) { const empty=this.slots().find(s=>!s.data);if(!empty)throw new Error('All six game slots are occupied');this.slot=empty.id;store.set('srs.activeSlot',String(this.slot));const keep = this.data.appearance; this.data = newSave(freePlay); this.data.appearance = keep || {}; this.settings.freePlay = freePlay; this.exists = true; this._dirty = true; this.flush(); this.saveSettings(); }
  set(key, value) {                                // settings
    if (key.startsWith('volume.')) this.settings.volume[key.slice(7)] = value; else this.settings[key] = value;
    this.saveSettings(); window.dispatchEvent(new CustomEvent('srs:settings', { detail: { key, value } }));
  }
  saveSettings() { store.set(KEY_SET, JSON.stringify(this.settings)); }
  flush() {
    this.data.savedAt = Date.now(); this._dirty = false; this.exists = true;
    store.set('srs.slot.'+this.slot, JSON.stringify(this.data));
    window.dispatchEvent(new CustomEvent('srs:save'));
  }
  // periodic autosave (main loop calls tick(dt) with a getter that fills pos/mode/hour)
  tick(dt, capture) { this._t += dt; if (this._t >= 30) { this._t = 0; capture?.(this); this.flush(); } }
  clear() { store.del('srs.slot.'+this.slot); this.exists = false; this.data = newSave(); }
  export() { return JSON.stringify({ save: this.data, settings: this.settings }); }
}

export const Save = new SaveStore();
window.__save = Save;
