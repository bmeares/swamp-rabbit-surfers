// Bakes public/data/events.json for src/events/: the nine calendar events of game/data/content/events.json merged with events_content.json (display name, blurb, NPC lines,
// activities), every place / offset resolved to web-map coordinates (meta.json landmarks), the closed-street polylines from traffic.json (tools/roadnet.mjs), the
// parks cards of parks.json, the three Unity Park time-trial checkpoints (main.gd _trial_points) and the group-ride list (web-native: the Godot game has no group ride).
// usage: node web3/tools/bake_events.mjs
import fs from 'fs'; import path from 'path'; import { fileURLToPath } from 'url';
const here = path.dirname(fileURLToPath(import.meta.url)), W = path.join(here, '..'), G = path.join(W, '..', 'game', 'data', 'content');
const J = (p) => JSON.parse(fs.readFileSync(p, 'utf8'));
const ev = J(path.join(G, 'events.json')), ec = J(path.join(G, 'events_content.json')), parks = J(path.join(G, 'parks.json'));
const meta = J(path.join(W, 'public/data/meta.json')), traffic = J(path.join(W, 'public/data/traffic.json')), mapd = J(path.join(W, 'public/ui/map.json'));
const lm = Object.fromEntries(meta.landmarks.map(l => [l.id, [l.x, l.z]]));
const tev = Object.fromEntries(traffic.events.map(e => [e.id, e]));
const cd = Object.fromEntries(ec.events.map(e => [e.id, e]));
const r1 = (v) => Math.round(v * 10) / 10;
const xz = (place, off) => { const p = lm[place]; if (!p) throw new Error('unknown place ' + place); return [r1(p[0] + (off ? off[0] : 0)), r1(p[1] + (off ? off[1] : 0))]; };
const mainKey = (e) => e.place && e.place.main_st ? e.place.main_st.join('|') : null;
const byMain = {}; for (const e of ev.events) if (mainKey(e) && tev[e.id] && tev[e.id].path) byMain[mainKey(e)] = e.id;

const events = ev.events.map(e => {
  const c = cd[e.id] || {}, t = tev[e.id] || {};
  const pt = e.place.point ? xz(e.place.point, e.place.offset) : null;
  const props = (e.props || []).map(pr => {
    const o = { ...pr };
    if (pr.main_st || ['along', 'ends', 'trees_along', 'lamps', 'parade'].includes(pr.at)) o.pathId = pr.main_st ? byMain[pr.main_st.join('|')] : e.id;
    const place = pr.place || e.place.point;
    if (place) o.c = xz(place, pr.offset || (place === e.place.point ? e.place.offset : null));
    return o;
  });
  const attend = e.attend ? { ...e.attend } : null;
  if (attend && attend.place) attend.c = xz(attend.place, attend.offset);
  const acts = (c.activities || []).map(a => ({ ...a, c: a.place ? xz(a.place) : null, fromC: a.from ? xz(a.from) : null, toC: a.to ? xz(a.to) : null }));
  return {
    id: e.id, name: c.display_name || e.id, banner: e.banner, blurb: c.blurb || '', npcLines: c.npc_lines || [], when: e.when, closed: !!e.road_closed, crowd: e.crowd || null,
    hum: e.crowd && e.crowd.hum || null, path: t.path || null, point: pt, marker: e.marker ? { c: xz(e.marker.at), label: e.marker.label } : null, props, attend, activities: acts, note: e.source_note || '',
  };
});
// Unity Park time trial: the trail vertices within 400 m of the park, south-most / middle / north-most (+z is south)
const near = []; for (const line of mapd.trail) for (const q of line) if (Math.hypot(q[0] - lm.unity_park[0], q[1] - lm.unity_park[1]) < 400) near.push(q);
near.sort((a, b) => b[1] - a[1]);
const trial = near.length < 3 ? [[lm.unity_park[0], lm.unity_park[1] + 150], lm.unity_park, [lm.unity_park[0], lm.unity_park[1] - 150]] : [near[0], near[near.length >> 1], near[near.length - 1]];
const rides = [
  { id: 'saturday_group_ride', name: 'Swamp Rabbit Saturday Group Ride', when: { weekdays: [6], hours: [8, 10] }, blurb: 'A friendly no-drop pack rolls the Three Parks Loop on the Swamp Rabbit Trail at an easy 20 km/h. Tuck in behind them.', pace: 5.5, riders: 11, bucks: 60, meters: 500, note: 'web-native (approx schedule): the Godot game has no group ride' },
  { id: 'wednesday_spin', name: 'Wednesday Evening Spin', when: { weekdays: [3], months: [3, 4, 5, 6, 7, 8, 9, 10], hours: [17.5, 19.5] }, blurb: 'After-work spin on the Three Parks Loop: same easy pace, the pack waits for the back.', pace: 6.2, riders: 8, bucks: 60, meters: 500, note: 'web-native (approx schedule)' },
];
const pk = {}; for (const [k, v] of Object.entries(parks.parks)) pk[k] = [v.blurb, v.reward_hint];
const out = { events, rides, trial: trial.map(q => [r1(q[0]), r1(q[1])]), parks: pk, templates: parks.templates, loop: traffic.loop.pts };
fs.writeFileSync(path.join(W, 'public/data/events.json'), JSON.stringify(out));
console.log('events.json', (fs.statSync(path.join(W, 'public/data/events.json')).size / 1024).toFixed(0) + ' KB', events.map(e => e.id + ':' + e.props.length).join(' '), 'trial', JSON.stringify(out.trial));
