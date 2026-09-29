// Frame cost of the events on the real GPU (run ON rog via rog_events.sh, or anywhere with a display): stands on Main St and samples requestAnimationFrame for N s in each scenario:
// no event, Fall for Greenville by day, by night, Saturday Market, Jazz Fest, with the group ride. Reports fps avg / 1% low, draw calls, triangles, events + crowd JS ms.
// usage: node tools/perf_events.mjs <build url> <out json> [secs] [uncap]
import { launchGpu } from './cdp_gpu.mjs';
import fs from 'fs';
const base = process.argv[2], out = process.argv[3], secs = +(process.argv[4] || 20), uncap = process.argv[5] === 'uncap';
const b = await launchGpu(`${base}?notitle&at=139,-480,0&hour=13&mode=walk&shadows=1&nointeract=1&pr=1.5&aa=1`, { uncap });
for (let i = 0; i < 300; i++) { if (await b.ev('!!(window.__srs&&window.__srs.ready&&window.__srs.events&&window.__srs.events.ready&&window.__srs.traffic.ready)')) break; await b.sleep(1000); }
await b.ev(`(() => { const s = window.__srs; window.S = s; window.E = s.events; window.tp = (x, z, h) => { s.player.place(x, z, h); s.fcam.snap(); }; window.force = (ids) => s.traffic.closures.setForced(ids);
  window.samp = (secs) => new Promise(res => { const d = []; let last = performance.now(), t0 = last; const jsA = []; const f = (n) => { d.push(n - last); last = n; jsA.push(E.stat.ms); if (n - t0 < secs * 1000) requestAnimationFrame(f); else { d.shift(); d.sort((a, b) => a - b); const avg = d.reduce((a, b) => a + b, 0) / d.length; const p99 = d[Math.floor(d.length * 0.99)]; const i = S.renderer.info; res({ fps: +(1000 / avg).toFixed(1), fps1: +(1000 / p99).toFixed(1), frames: d.length, hitch50: d.filter(x => x >= 50).length, calls: i.render.calls, tris: Math.round(i.render.triangles / 1000), evJs: +(jsA.reduce((a, b) => a + b, 0) / jsA.length).toFixed(3), ped: S.crowd.stats.pedNear + S.crowd.stats.pedFar, fest: S.crowd.agents.filter(a => a.cat === 'fest' && !a.dead).length, items: E.props.stat.drawn }); } }; requestAnimationFrame(f); }); })()`);
const res = {};
const run = async (name, setup, wait = 6) => { await b.ev(setup); await b.sleep(wait * 1000); res[name] = await b.ev(`samp(${secs})`); console.log(name, JSON.stringify(res[name])); };
const stand = `(() => { const p = E.byId.fall_for_greenville.path, n = p.length / 2 - 1, f = 0.63 * n, i = Math.floor(f), t = f - i; const x = p[i*2] + (p[i*2+2]-p[i*2]) * t, z = p[i*2+1] + (p[i*2+3]-p[i*2+1]) * t, h = Math.atan2(p[i*2+2]-p[i*2], -(p[i*2+3]-p[i*2+1])); tp(x, z, h); S.setCam(h, 0.14); })()`;
await run('main_st_no_event', `force([]); S.env.setSeason('fall'); S.setHour(14); ${stand}`);
await run('fall_day', `force(['fall_for_greenville']); S.setHour(14); ${stand}`, 12);
await run('fall_night', `S.setHour(21); ${stand}`, 8);
await b.ev(`force(['saturday_market']); S.env.setSeason('summer'); S.setHour(10)`); for (let i = 0; i < 100 && !(await b.ev(`E.placed.has('saturday_market')`)); i++) await b.sleep(200);
await run('saturday_market', `tp(160, -500, 0.2)`, 10);
await b.ev(`force(['jazz_fest']); S.setHour(20.4)`); for (let i = 0; i < 100 && !(await b.ev(`E.placed.has('jazz_fest')`)); i++) await b.sleep(200);
await run('jazz_fest', `(() => { const s = E.placed.get('jazz_fest').stages[0]; tp(s.x + s.fx * 20, s.z + s.fz * 20, Math.atan2(-s.fx, s.fz)); })()`, 10);
await b.ev(`force([]); S.env.setSeason('summer'); S.setHour(9); S.player.setMode('bike'); E.forceRide('saturday_group_ride')`); for (let i = 0; i < 100 && !(await b.ev(`E.pack && E.pack.active`)); i++) await b.sleep(200);
await run('group_ride', `(() => { const q = E.pack.slots()[3]; tp(q.x - q.dx * 25, q.z - q.dz * 25, Math.atan2(q.dx, -q.dz)); })()`, 8);
res.ua = await b.ev('navigator.userAgent'); res.gpu = await b.ev(`(() => { const gl = S.renderer.getContext(), e = gl.getExtension('WEBGL_debug_renderer_info'); return e ? gl.getParameter(e.UNMASKED_RENDERER_WEBGL) : '?'; })()`);
fs.writeFileSync(out, JSON.stringify(res, null, 1)); console.log(b.logs.slice(0, 4)); await b.close();
