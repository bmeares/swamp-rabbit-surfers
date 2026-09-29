// DOM overlay for the interaction layer: floating context prompt, toast messages, the hidden-spot title card, sit caption, loop HUD line,
// journal page and the touch action buttons. Everything is created lazily and is safe to construct under Node (no document -> no-ops).
const CSS = `
.ix{position:fixed;pointer-events:none;font:13px/1.35 system-ui,-apple-system,sans-serif;color:#fff;z-index:4}
#ix-caption{right:28px;bottom:26px;font-variant:small-caps;letter-spacing:.09em;font-size:14px;text-shadow:0 0 6px #000,0 0 2px #000;opacity:0;transition:opacity .8s;text-align:right}
#ix-card{inset:0;display:none;opacity:0;text-align:center}
#ix-card .box{position:absolute;left:50%;top:26%;transform:translate(-50%,-50%);width:min(660px,90vw);padding:38px 10px;background:radial-gradient(closest-side,#1a1208a0,#1a120800)}
#ix-card .k{font-variant:small-caps;letter-spacing:.22em;font-size:13px;color:#f3ead2cc}
#ix-card .t{font:600 38px/1.15 Georgia,'Times New Roman',serif;margin:8px 0;color:#fbf4e0;text-shadow:0 2px 12px #000}
#ix-card .r{height:1px;width:240px;margin:10px auto;background:linear-gradient(90deg,#c99a4b00,#c99a4bd9,#c99a4b00)}
#ix-card .l{font:18px/1.45 Georgia,serif;color:#f3ead2;text-shadow:0 1px 8px #000}
#ix-card .w{font-variant:small-caps;letter-spacing:.14em;font-size:13px;margin-top:10px;color:#f3ead2b8}
#ix-journal{inset:0;display:none;background:#0a0f0cc0;pointer-events:auto;overflow:auto;backdrop-filter:blur(3px)}
#ix-journal .page{max-width:640px;margin:8vh auto;padding:26px 30px;background:#f4ecd8;color:#3a2a1a;border-radius:6px;box-shadow:0 10px 40px #000a;font:15px/1.5 Georgia,serif}
#ix-journal h2{margin:0 0 4px;font-size:28px} #ix-journal h3{font-variant:small-caps;letter-spacing:.12em;margin:18px 0 4px;color:#8a6a35;font-size:15px}
#ix-journal .row{display:flex;justify-content:space-between;gap:12px;border-bottom:1px dotted #b89a6a66;padding:3px 0} #ix-journal .row i{color:#8a6a35}
#ix-journal .dim{opacity:.45}
#ix-photo{inset:0;display:none;border:22px solid #f4ead5;box-shadow:inset 0 0 0 2px #b89a6a;pointer-events:none}
#ix-photo span{position:absolute;left:0;right:0;bottom:-18px;text-align:center;font:italic 12px Georgia,serif;color:#3a2a1a}
`;
export class UI {
  constructor(enabled = true) {
    this.on = enabled && typeof document !== 'undefined';
    this.state = { toast: 0, card: null }; this.events = enabled && typeof document === 'undefined' ? [] : null; this.promptOn = false; this.promptText = '';
    if (!this.on) return;
    const st = document.createElement('style'); st.textContent = CSS; document.head.appendChild(st);
    const mk = (id, cls = 'ix') => { const e = document.createElement('div'); e.id = id; e.className = cls; document.body.appendChild(e); return e; };
    this.caption = mk('ix-caption');
    this.card = mk('ix-card'); this.card.innerHTML = '<div class="box"><div class="k"></div><div class="t"></div><div class="r"></div><div class="l"></div><div class="w"></div></div>';
    this.journal = mk('ix-journal', 'ix'); this.photo = mk('ix-photo'); this.photo.innerHTML = '<span></span>';
  }
  // HUD event bus (ui/hud.js): srs:prompt {text,key}, srs:toast {text}, srs:info {text}; ui/touch.js: srs:hammock-near {near}, srs:feature {photo}
  emit(name, detail) { this.events && this.events.push([name, detail]); if (typeof window !== 'undefined') window.dispatchEvent(new CustomEvent(name, { detail })); }
  setPrompt(text, key) {
    const k = (text || '') + '|' + (text ? key : '');
    if (k === this._pk) return; this._pk = k; this.promptOn = !!text; this.promptText = text || '';
    this.emit('srs:prompt', { text: text || '', key });
  }
  setHammockNear(near) { near = !!near; if (near === this._hnear) return; this._hnear = near; this.emit('srs:hammock-near', { near }); }
  feature(o) { this.emit('srs:feature', o); }
  toast(text, secs = 4) { this.lastToast = text; this.emit('srs:toast', { text }); }
  setLoop(text) { if (text === this._lt) return; this._lt = text; this.emit('srs:info', { text }); }
  setCaption(text) { this.captionText = text || ''; if (!this.on) return; if (text !== this._ct) { if (text) this.caption.textContent = text.toUpperCase(); this._ct = text; this.caption.style.opacity = text ? 0.92 : 0; } }
  // title card: kicker, title, lore, reward line; fades in .6 s, holds 2 s, out .9 s (spots.gd)
  showCard(k, t, l, w) {
    this.lastCard = { k, t, l, w };
    if (!this.on) return;
    const q = s => this.card.querySelector(s); q('.k').textContent = k; q('.t').textContent = t; q('.l').textContent = l; q('.w').textContent = w || '';
    const c = this.card; c.style.display = 'block'; c.style.transition = 'opacity .6s'; requestAnimationFrame(() => { c.style.opacity = 1; });
    clearTimeout(this._c1); clearTimeout(this._c2);
    this._c1 = setTimeout(() => { c.style.transition = 'opacity .9s'; c.style.opacity = 0; }, 2600);
    this._c2 = setTimeout(() => { c.style.display = 'none'; }, 3600);
  }
}
