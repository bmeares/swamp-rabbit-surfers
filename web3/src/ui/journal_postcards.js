// Postcards gallery data (game/ui/postcards.gd). The list is Save.mod('postcards').list, newest first, written by photo mode (photo/index.js: each entry {id, place, grade, frame,
// frame_name, date, clock, season, ..., thumb (a 320 px JPEG data URL)}), which also fires `srs:postcard {meta, thumb, canvas}`. This store adds the big picture: a 1280 px JPEG kept
// in IndexedDB under the entry's id (memory fallback when storage is blocked) for the journal's large view. A bare `srs:postcard {canvas, place, clock, frame}` (the interim
// interact/ photo) is accepted too and makes its own entry. Entries beyond the list's cap lose their picture.
const DB = 'srs-postcards', STORE = 'cards';

function openDB() {
  return new Promise((res) => {
    try {
      const r = indexedDB.open(DB, 2);
      r.onupgradeneeded = () => { const db = r.result; if (db.objectStoreNames.contains(STORE)) db.deleteObjectStore(STORE); db.createObjectStore(STORE); };
      r.onsuccess = () => res(r.result); r.onerror = () => res(null); r.onblocked = () => res(null);
    } catch { res(null); }
  });
}
const scaled = (src, w) => { const h = Math.round(src.height * w / src.width), c = document.createElement('canvas'); c.width = w; c.height = h; c.getContext('2d').drawImage(src, 0, 0, w, h); return c; };
const toCanvas = (url) => new Promise((res) => { const im = new Image(); im.onload = () => { const c = document.createElement('canvas'); c.width = im.naturalWidth; c.height = im.naturalHeight; c.getContext('2d').drawImage(im, 0, 0); res(c); }; im.onerror = () => res(null); im.src = url; });
const blobOf = (c, q) => new Promise((res) => c.toBlob(b => res(b), 'image/jpeg', q));

export class Postcards {
  constructor(save) { this.save = save; this.mem = new Map(); this.urls = new Map(); this.dbp = null; }
  get meta() { const m = this.save.mod('postcards', { list: [] }); if (!m.list) m.list = []; return m; }
  get list() { return this.meta.list; }             // newest first
  db() { return this.dbp ||= openDB(); }
  tx(mode, fn) { return this.db().then(db => !db ? null : new Promise((res) => { try { const tx = db.transaction(STORE, mode), r = fn(tx.objectStore(STORE)); tx.oncomplete = () => res(r && r.result !== undefined ? r.result : null); tx.onerror = tx.onabort = () => res(null); } catch { res(null); } })); }
  async put(id, blob) { this.mem.set(id, blob); await this.tx('readwrite', s => s.put(blob, id)); }
  async get(id) { if (this.mem.has(id)) return this.mem.get(id); const b = await this.tx('readonly', s => s.get(id)); if (b) this.mem.set(id, b); return b || null; }
  async del(id) { this.mem.delete(id); const u = this.urls.get(id); if (u) { URL.revokeObjectURL(u); this.urls.delete(id); } await this.tx('readwrite', s => s.delete(id)); }
  // drop pictures whose entry fell off the list
  async purge() { const keep = new Set(this.list.map(m => m.id)), keys = await this.tx('readonly', s => s.getAllKeys()); for (const k of keys || []) if (!keep.has(k)) await this.del(k); }
  // event detail from photo mode: {meta, thumb, canvas?}; or the interim {canvas, place, clock, frame}
  async onEvent(d, season) {
    let src = d.canvas || null, meta = d.meta;
    if (!meta) {
      if (!src && (d.blob || d.dataUrl || d.url)) src = await toCanvas(d.blob ? URL.createObjectURL(d.blob) : d.dataUrl || d.url);
      if (!src) return null;
      const when = new Date(); meta = { id: 'pc' + Date.now().toString(36), place: d.place || 'Greenville', clock: d.clock || '', frame: d.frame || '', frame_name: d.frame || '', season: season || '', date: when.toISOString().slice(0, 10), thumb: scaled(src, 320).toDataURL('image/jpeg', 0.78) };
      this.list.unshift(meta); if (this.list.length > 18) this.list.length = 18; this.save.patch({});
    }
    if (src) { try { await this.put(meta.id, await blobOf(scaled(src, Math.min(1280, src.width)), 0.88)); } catch { /* the thumbnail still shows */ } }
    this.purge(); window.dispatchEvent(new CustomEvent('srs:postcard-saved', { detail: meta })); return meta;
  }
  async fullURL(id) { let u = this.urls.get(id); if (u) return u; const b = await this.get(id); if (!b) return null; u = URL.createObjectURL(b); this.urls.set(id, u); return u; }
  async remove(id) { const i = this.list.findIndex(m => m.id === id); if (i >= 0) this.list.splice(i, 1); this.save.patch({}); await this.del(id); }
}
