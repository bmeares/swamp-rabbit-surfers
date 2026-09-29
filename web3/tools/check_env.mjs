// node web3/tools/check_env.mjs : pure-logic checks for the environment port (env/solar.js, env/weather.js). No browser, no three.js.
import { solar, lookAt, hoursPerSec, bandOf, bandHours, dateOf, dateText, seasonFor, moonPhase, dirVec, SEASONS, BAND_S, NOON } from '../src/env/solar.js';
import { Weather, plan, TARGET, STATES, fogHoursK } from '../src/env/weather.js';
let ok = 0, bad = 0; const t = (c, m) => { if (c) ok++; else { bad++; console.log('FAIL', m); } };
// sun path: noon elevation by season at 34.85N (winter ~31.9, summer ~77)
const noon = (s) => solar(NOON[s], s)[0];
t(Math.abs(noon('winter') - (90 - 34.85 - 21)) < 0.2, 'winter noon ' + noon('winter')); t(Math.abs(noon('summer') - (90 - 34.85 + 22)) < 0.2, 'summer noon ' + noon('summer'));
t(Math.abs(noon('fall') - (90 - 34.85 - 8)) < 0.2, 'fall noon'); t(solar(0, 'fall')[0] < -20, 'midnight sun below horizon');
t(solar(NOON.fall, 'fall')[1] > 170 && solar(NOON.fall, 'fall')[1] < 190, 'noon sun due south'); t(solar(9, 'fall')[1] < 180 && solar(17, 'fall')[1] > 180, 'sun east in the morning, west in the evening');
const d = dirVec(30, 90); t(d[0] > 0.8 && Math.abs(d[2]) < 1e-6, 'east = +x');
// clock: a 20 real-minute day for every season
for (const s of SEASONS) { let sec = 0, h = 0; const dt = 0.25; while (h < 24) { const r = hoursPerSec(h, s); h += r * dt; sec += dt; } t(Math.abs(sec - 1200) < 30, `${s} day = ${sec.toFixed(0)} s`); }
t(hoursPerSec(12, 'fall') < hoursPerSec(0, 'fall'), 'night passes faster than day'); t(bandOf(12, 'fall') === 'day' && bandOf(0, 'fall') === 'night', 'bands');
// palette
for (const e of [-30, -8, 0, 5, 30, 60]) { const L = lookAt(e); t(L.zenith.every(v => v >= 0 && v <= 1) && L.horizon.every(v => v >= 0 && v <= 1) && L.exp >= 1, 'look ' + e); }
t(lookAt(45).zenith[2] > lookAt(-18).zenith[2] * 3, 'day sky is brighter than night'); t(lookAt(0).horizon[0] > lookAt(0).horizon[2], 'sunset horizon is warm'); t(Math.abs(lookAt(10).horizon[0] - 0.96) < 1e-9, 'row value at 10 deg');
// calendar
t(seasonFor(9) === 'fall' && seasonFor(12) === 'winter' && seasonFor(4) === 'spring' && seasonFor(7) === 'summer', 'season_for');
const dt0 = dateOf([2026, 9], 0), dt1 = dateOf([2026, 9], 29), dt2 = dateOf([2026, 9], 30);
t(dt0.day === 1 && dt0.month === 9 && dateText(dt0) === 'Tue Sep 1', 'epoch ' + dateText(dt0)); t(dt1.day === 30 && dt2.month === 10 && dt2.day === 1 && seasonFor(dt2.month) === 'fall', 'month rollover'); t(dateOf([2026, 12], 31).year === 2027, 'year rollover');
t(moonPhase(0) > 0.4 && moonPhase(0) < 0.5, 'starts near full'); t(Math.abs(moonPhase(29.5) - moonPhase(0)) < 1e-9, 'moon cycle 29.5 days');
// weather: seeded plans are deterministic, states valid, transitions ease, wetness soaks and dries
for (const s of SEASONS) for (let day = 0; day < 60; day++) { const p = plan(20260925, day, s), q = plan(20260925, day, s); t(JSON.stringify(p) === JSON.stringify(q), 'plan deterministic'); t(p.every(e => STATES.includes(e[1])), 'plan states'); t(p.every((e, i) => i === 0 || e[0] >= p[i - 1][0]), `plan sorted ${s} ${day} ${JSON.stringify(p)}`); if (s === 'summer') t(!p.some(e => e[1] === 'snow' || e[1] === 'fog'), 'no snow / fog in summer'); }
const seen = new Set(); for (let day = 0; day < 400; day++) for (const e of plan(20260925, day, ['spring', 'summer', 'fall', 'winter'][day % 4])) seen.add(e[1]);
for (const s of ['clear', 'hazy', 'fog', 'overcast', 'rain', 'storm', 'snow']) t(seen.has(s), 'plans reach ' + s);
const W = new Weather(); W.force('rain', true); t(W.wetness === 1 && W.rain === 1 && W.overcast === 0.85, 'forced rain is instant'); t(W.fog === 1.8, 'rain fog multiplier');
W.force('clear', false); for (let i = 0; i < 60; i++) W.update(1, 12, 3, 'fall'); t(W.rain > 0.02 && W.rain < 0.9, 'rain eases out over minutes (' + W.rain.toFixed(2) + ')');
for (let i = 0; i < 500; i++) W.update(1, 12, 3, 'fall'); t(W.rain < 0.01 && W.overcast < 0.02, 'clear again'); t(W.wetness < 0.05, 'ground dried (' + W.wetness.toFixed(2) + ')');
const R = new Weather(); R.force('rain', false); for (let i = 0; i < 400; i++) R.update(1, 12, 3, 'fall'); t(R.wetness > 0.95, 'rain soaks the ground');
const S = new Weather(); S.force('snow', false); for (let i = 0; i < 600; i++) S.update(1, 12, 3, 'winter'); t(S.snow > 0.6 && S.cur.snow > 0.95, 'snow cover builds');
const F = new Weather(); F.force('fog', true); t(F.fog > 3, 'fog is dense (' + F.fog.toFixed(1) + ')'); t(fogHoursK(6) === 1 && fogHoursK(9) === 0 && fogHoursK(8.75) > 0 && fogHoursK(8.75) < 1, 'fog hours');
const Th = new Weather(); Th.force('thunderstorm', true); let flashes = 0, thunders = 0; Th.onThunder = () => thunders++; for (let i = 0; i < 600; i++) { Th.update(0.1, 20, 1, 'summer'); if (Th.flash > 0) flashes++; } t(Th.flashes >= 5 && thunders >= 4 && flashes > 5, `storm flashes ${Th.flashes} thunder ${thunders}`);
t(new Weather().forecast(8, 3, 'fall').length > 3, 'forecast text');
console.log(bad ? `${bad} FAILED, ${ok} ok` : `check_env: all ${ok} checks passed`); process.exit(bad ? 1 : 0);
