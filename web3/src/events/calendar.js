// Events calendar helpers (pure, no THREE): human text for the `when` rules of game/data/content/events.json and "when is the next one" lookups for the pause-menu
// Calendar page. The rule matching itself is traffic/closures.js `matchWhen` (port of events.gd match_when); this file only reads it.
//   whenText(w)                          "2nd weekend of October, 11 AM to 10 PM"
//   nextStart(ev, epoch, day, hour)      { days, hour, date } of the next window (days 0 = today, `now` true while inside a window) or null
//   daysText(n)                          "today" / "tomorrow" / "in 12 days"
import { matchWhen } from '../traffic/closures.js';
import { dateOf } from '../env/solar.js';

export const MONTHS = ['January', 'February', 'March', 'April', 'May', 'June', 'July', 'August', 'September', 'October', 'November', 'December'];
export const WEEKDAYS = ['Sunday', 'Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday'];
const ord = (n) => n + (['th', 'st', 'nd', 'rd'][(n % 100 - 20) % 10] || ['th', 'st', 'nd', 'rd'][n % 100] || 'th');
export const clock = (h) => { h = ((h % 24) + 24) % 24; const hh = Math.floor(h), mm = Math.round((h - hh) * 60); const ap = hh >= 12 ? 'PM' : 'AM'; const h12 = hh % 12 || 12; return h12 + (mm ? ':' + String(mm).padStart(2, '0') : '') + ' ' + ap; };

function monthsText(ms) {
  const a = [...ms].sort((x, y) => x - y);
  if (a.length === 1) return MONTHS[a[0] - 1];
  let run = true; for (let i = 1; i < a.length; i++) if (a[i] !== a[i - 1] + 1) run = false;
  if (run) return MONTHS[a[0] - 1] + ' to ' + MONTHS[a[a.length - 1] - 1];
  // wrap-around (Nov, Dec, Jan)
  const w = a.filter(m => m >= 10).concat(a.filter(m => m < 10)); let wrap = true; for (let i = 1; i < w.length; i++) if (w[i] !== (w[i - 1] % 12) + 1) wrap = false;
  return wrap ? MONTHS[w[0] - 1] + ' to ' + MONTHS[w[w.length - 1] - 1] : a.map(m => MONTHS[m - 1].slice(0, 3)).join(', ');
}
export function whenText(w) {
  const parts = [];
  if (w.nth_weekend) parts.push(ord(w.nth_weekend.n) + ' weekend of ' + MONTHS[w.nth_weekend.month - 1]);
  else if (w.nth_weekday) parts.push(ord(w.nth_weekday.n) + ' ' + WEEKDAYS[w.nth_weekday.weekday] + ' of ' + MONTHS[w.nth_weekday.month - 1]);
  else if (w.dates) {
    parts.push(w.dates.map(r => { const f = (s) => { const [m, d] = s.split('-').map(Number); return MONTHS[m - 1].slice(0, 3) + ' ' + d; }; return r[0] === r[1] ? f(r[0]) : f(r[0]) + ' to ' + f(r[1]); }).join(', '));
  } else {
    if (w.weekdays) parts.push(w.weekdays.length === 7 ? 'every day' : w.weekdays.length === 6 && !w.weekdays.includes(1) ? 'Tuesday to Sunday' : w.weekdays.map(d => WEEKDAYS[d] + 's').join(', '));
    if (w.months) parts.push((w.weekdays ? '' : 'all of ') + monthsText(w.months));
  }
  const hs = w.hours;
  if (hs && !(hs[0] === 0 && hs[1] === 24)) parts.push(clock(hs[0]) + ' to ' + clock(hs[1]));
  return parts.join(', ');
}
export const daysText = (n) => n <= 0 ? 'today' : n === 1 ? 'tomorrow' : n < 14 ? 'in ' + n + ' days' : n < 60 ? 'in ' + Math.round(n / 7) + ' weeks' : 'in ' + Math.round(n / 30) + ' months';
export const dateShort = (dt) => WEEKDAYS[dt.weekday].slice(0, 3) + ' ' + MONTHS[dt.month - 1].slice(0, 3) + ' ' + dt.day;

// the next window that starts at or after (day, hour); `now` while a window is running. epoch = [year, month] of game day 0 (env.mod.epoch)
export function nextStart(ev, epoch, day, hour, horizon = 400) {
  const w = ev.when, hs = w.hours || [0, 24];
  const fn = (k) => (off) => dateOf(epoch, day + k + off);
  if (matchWhen(w, fn(0), hour)) return { days: 0, hour, now: true, date: dateOf(epoch, day) };
  for (let k = 0; k <= horizon; k++) {
    if (k === 0 && hour > hs[0] && hs[0] <= hs[1]) continue;   // today's window already ran
    if (matchWhen(w, fn(k), hs[0])) return { days: k, hour: hs[0], now: false, date: dateOf(epoch, day + k) };
  }
  return null;
}
export const endText = (ev) => { const h = (ev.when.hours || [0, 24])[1]; return clock(h === 24 ? 0 : h); };
