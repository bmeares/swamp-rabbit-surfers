// DOM for the events module (own CSS, injected once, uses the HUD's tokens): the title card (event starts, park entered), the rows under the HUD card ("Fall for Greenville
// is on" + the attend progress), and the pause-menu Calendar page.
import { whenText, nextStart, daysText, dateShort, endText, clock } from './calendar.js';

const esc = s => String(s).replace(/[&<>"]/g, c => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;' }[c]));
const CSS = `
#evcard { position: absolute; left: 50%; top: calc(var(--sat) + 4.6em); transform: translate(-50%, -8px); width: min(30em, 92vw); padding: .75em 1.2em .85em; text-align: center; opacity: 0; transition: opacity .7s, transform .7s; pointer-events: none; z-index: 3; background: rgb(var(--ink) / .74); }
#evcard.show { opacity: 1; transform: translate(-50%, 0); }
body.touch #evcard { top: calc(var(--sat) + 108px); } body.portrait #evcard { top: calc(var(--sat) + 172px); }
#evcard .k { font-size: .7em; letter-spacing: .2em; color: var(--c-accent); text-transform: uppercase; font-weight: 650; }
#evcard h3 { margin: .1em 0 .2em; font: 640 1.55em/1.1 var(--serif); font-variation-settings: 'opsz' 72, 'SOFT' 100; color: var(--c-text); }
#evcard p { margin: 0; font-size: .95em; color: rgb(var(--text) / .88); }
#evcard .ch { display: flex; flex-wrap: wrap; justify-content: center; gap: .3em .5em; margin-top: .5em; }
#evcard .ch span { font-size: .78em; padding: .1em .65em; border-radius: 999px; border: 1px solid rgb(var(--accent) / .45); color: rgb(var(--text) / .92); background: rgb(var(--ink) / .4); }
#card .evrows { margin-top: .35em; font-size: .86em; color: rgb(var(--text) / .92); display: none; }
#card .evrows div { display: flex; gap: .45em; align-items: baseline; white-space: pre-line; max-width: 18em; }
#card .evrows b { color: var(--c-gold); font-weight: 650; letter-spacing: .05em; font-size: .85em; text-transform: uppercase; flex: none; }
.evcal { display: grid; gap: .5em; }
.evcal .now { font-size: .9em; color: rgb(var(--text) / .85); margin-bottom: .2em; }
.evcal h4 { margin: .9em 0 .1em; font-size: .78em; letter-spacing: .16em; color: var(--c-accent); text-transform: uppercase; font-weight: 650; }
.evc { padding: .6em .8em .7em; border-radius: 12px; background: rgb(var(--text) / .06); border: 1px solid rgb(var(--accent) / .22); }
.evc.on { border-color: rgb(var(--accent) / .85); background: rgb(var(--accent) / .14); }
.evc .t { display: flex; align-items: baseline; gap: .5em; flex-wrap: wrap; } .evc .nm { font: 620 1.12em/1.15 var(--serif); }
.evc .s { margin-left: auto; font-size: .72em; letter-spacing: .1em; text-transform: uppercase; font-weight: 700; padding: .12em .65em; border-radius: 999px; background: rgb(var(--text) / .12); color: rgb(var(--text) / .9); }
.evc.on .s { background: #7bbf7a; color: #10210f; }
.evc .w { font-size: .85em; color: var(--c-gold); margin-top: .1em; } .evc .b { font-size: .88em; color: rgb(var(--text) / .82); margin-top: .25em; }
.evc ul { margin: .35em 0 0; padding: 0; list-style: none; font-size: .82em; color: rgb(var(--text) / .8); } .evc li { padding-left: 1.2em; position: relative; } .evc li::before { content: ''; position: absolute; left: .2em; top: .5em; width: .5em; height: .5em; border-radius: 50%; border: 1.5px solid var(--c-accent); }
.evc li.done { color: rgb(var(--text) / .55); } .evc li.done::before { background: var(--c-accent); }
#evcard, body.touch #evcard, body.portrait #evcard {left:calc(var(--sal) + 14px);top:calc(var(--sat) + 134px);bottom:auto;transform:none;width:min(270px,42vw);padding:8px 10px;font-size:12px;text-align:left;}
#evcard.show {transform:none;} #evcard h3 {font-size:16px;} #evcard p, #evcard .ch {display:none;}
body.touch #evcard {top:auto;bottom:calc(var(--sab) + 160px);width:min(220px,45vw);}
`;
export function injectCss() { if (document.getElementById('evstyle')) return; const s = document.createElement('style'); s.id = 'evstyle'; s.textContent = CSS; document.head.appendChild(s); }

export class Card {
  constructor(root) { this.el = document.createElement('div'); this.el.id = 'evcard'; this.el.className = 'pill'; root.appendChild(this.el); this.t = 0; }
  show({ kicker = '', title, body = '', chips = [], secs = 7 }) {
    this.el.innerHTML = (kicker ? `<div class="k">${esc(kicker)}</div>` : '') + `<h3>${esc(title)}</h3>` + (body ? `<p>${esc(body)}</p>` : '') + (chips.length ? `<div class="ch">${chips.map(c => `<span>${esc(c)}</span>`).join('')}</div>` : '');
    this.el.classList.add('show'); this.t = secs;
  }
  update(dt) { if (this.t > 0 && (this.t -= dt) <= 0) this.el.classList.remove('show'); }
}
// rows appended to the HUD card: [{tag, text}]
export class Rows {
  constructor() { this.host = document.querySelector('#card'); this.el = document.createElement('div'); this.el.className = 'evrows'; if (this.host) this.host.appendChild(this.el); this.key = ''; }
  set(rows) {
    if (!this.host) { this.host = document.querySelector('#card'); if (this.host) this.host.appendChild(this.el); }
    const k = rows.map(r => r.tag + '|' + r.text).join('\n'); if (k === this.key) return; this.key = k;
    this.el.innerHTML = rows.map(r => `<div><b>${esc(r.tag)}</b><span>${esc(r.text)}</span></div>`).join(''); this.el.style.display = rows.length ? 'block' : 'none';
  }
}

// the Calendar page: what is on now, what is coming (from env.mod.epoch + env.day + the clock), the group rides
export function buildCalendar(f, ev) {
  const env = ev.env, epoch = env.mod.epoch, day = env.day, hour = ev.getHour();
  const wrap = document.createElement('div'); wrap.className = 'evcal';
  wrap.innerHTML = `<div class="now">${esc(env.dateText())} &middot; ${esc(env.season[0].toUpperCase() + env.season.slice(1))} &middot; ${esc(clock(hour))}</div>`;
  const rows = ev.defs.map(e => { const n = nextStart(e, epoch, day, hour); return { e, n: ev.isActive(e.id) && !(n && n.now) ? { days: 0, hour, now: true, date: env.date() } : n }; }).sort((a, b) => (a.n ? a.n.days + (a.n.now ? -1e3 : 0) : 1e9) - (b.n ? b.n.days + (b.n.now ? -1e3 : 0) : 1e9));
  const card = (e, n, isRide) => {
    const on = isRide ? ev.rideActive(e.id) : ev.isActive(e.id), done = (a) => ev.done(e.id, a.name);
    const status = on ? 'on now' : n ? daysText(n.days) + (n.days > 0 && n.days < 300 ? '' : '') : 'not this year';
    const acts = isRide ? [{ name: `Ride with the pack for ${e.meters} m`, bucks: e.bucks }] : [...(e.attend ? [{ name: e.attend.name, bucks: e.attend.bucks, text: e.attend.text }] : []), ...e.activities.map(a => ({ name: a.name, bucks: a.reward_bucks, type: a.type }))];
    const d = document.createElement('div'); d.className = 'evc' + (on ? ' on' : '');
    d.innerHTML = `<div class="t"><span class="nm">${esc(e.name)}</span><span class="s">${esc(status)}</span></div><div class="w">${esc(whenText(e.when))}${n && !n.now ? ' &middot; next ' + esc(dateShort(n.date)) : on ? ' &middot; until ' + esc(endText(e)) : ''}</div><div class="b">${esc(e.blurb)}</div>` +
      (acts.length ? `<ul>${acts.map(a => `<li class="${!isRide && done(a) ? 'done' : ''}">${esc(a.name)}${a.bucks ? ' &middot; +' + a.bucks + ' Rabbit Bucks' : ''}</li>`).join('')}</ul>` : '');
    return d;
  };
  const now = rows.filter(r => r.n && r.n.now), soon = rows.filter(r => !(r.n && r.n.now));
  const rNow = ev.rides.filter(r => ev.rideActive(r.id));
  if (now.length || rNow.length) { const h = document.createElement('h4'); h.textContent = 'Happening now'; wrap.appendChild(h); for (const r of now) wrap.appendChild(card(r.e, r.n)); for (const r of rNow) wrap.appendChild(card(r, null, true)); }
  const h2 = document.createElement('h4'); h2.textContent = 'Coming up'; wrap.appendChild(h2);
  for (const r of soon) wrap.appendChild(card(r.e, r.n));
  const h3 = document.createElement('h4'); h3.textContent = 'Group rides on the Swamp Rabbit Trail'; wrap.appendChild(h3);
  for (const r of ev.rides.filter(r => !ev.rideActive(r.id))) { const n = nextStart(r, epoch, day, hour); wrap.appendChild(card(r, n, true)); }
  const t = document.createElement('div'); t.className = 'note'; t.textContent = 'Unity Park time trial: ride through the three glowing rings any time (Rabbit Bucks for a fast lap).'; wrap.appendChild(t);
  f.appendChild(wrap);
}
