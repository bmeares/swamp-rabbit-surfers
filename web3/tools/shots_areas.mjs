// Screenshots of the special areas (src/areas/) in the real page (headless Chromium software GL, or `gpu` on rog).
// usage: node tools/shots_areas.mjs <build url> <out dir> [scene,scene...|all] [pr] [gpu]
// Beyond the terrain build the areas draw on the baked DEM ground (areas/index.js fallback cells); the map boundary is widened here so the rider may stand there.
import { launch } from './cdp_lib.mjs';
import { launchGpu } from './cdp_gpu.mjs';
const base = process.argv[2] || 'http://127.0.0.1:5601/index.html', out = process.argv[3] || '.', which = (process.argv[4] || 'all').split(','), pr = process.argv[5] || '0.8', gpu = process.argv[6] === 'gpu';
const u = `${base}?notitle&at=0,92,0&hour=13&mode=walk&shadows=${gpu ? 1 : 0}&nointeract=1&nostory=1&noevents=1&nocrowd=1&notraffic=1&pr=${pr}&aa=${gpu ? 1 : 0}&radius=${gpu ? 760 : 420}&areasforce=1&free=1`;
const b = gpu ? await launchGpu(u, { size: '1600,900' }) : await launch(u, { size: '1280,720' });
for (let i = 0; i < 300; i++) { if (await b.ev('!!(window.__srs&&window.__srs.ready&&window.__srs.areas&&window.__srs.areas.ready)')) break; await b.sleep(1000); }
await b.ev(`(() => { const S = window.__srs; window.S = S; S.world.meta.bbox = [-12000, -17000, 12000, 9000]; S.ui.overlay = null;
  window.tp = (x, z, h = 0) => { S.player.place(x, z, h); S.fcam.snap(); };
  window.cam = (x, y, z, tx, ty, tz) => { S.fcam.update = function () { this.pos[0] = x; this.pos[1] = y; this.pos[2] = z; this.pivot[0] = tx; this.pivot[1] = ty; this.pivot[2] = tz; }; };
  window.gy = (x, z) => S.world.hf.at(x, z);
  window.look = (x, z, h, dy, tx, tz, ty = 2) => { const y = gy(x, z); cam(x, y + h, z, tx, gy(tx, tz) + ty, tz); };
  window.view = (tx, tz, dist, bearing, elev, dy = 1.5) => { const b = bearing * Math.PI / 180, e = elev * Math.PI / 180, ty = gy(tx, tz) + dy, fx = Math.sin(b), fz = -Math.cos(b); const cxp = tx - fx * dist * Math.cos(e), czp = tz - fz * dist * Math.cos(e); cam(cxp, Math.max(ty + dist * Math.sin(e), gy(cxp, czp) + 1.4), czp, tx, ty, tz); };
  window.freecam = () => { delete S.fcam.update; };
  document.getElementById('hud') && (document.getElementById('hud').style.display = 'none'); })()`);
const shot = async (name, wait = 3500) => { await b.sleep(wait); await b.ev(`document.getElementById('toast')&&document.getElementById('toast').classList.remove('show')`); await b.shot(`${out}/${name}.png`); console.log('shot', name); };
const until = async (expr, ms = 60000) => { const t = Date.now(); while (Date.now() - t < ms) { if (await b.ev(expr)) return true; await b.sleep(300); } return false; };
const go = async (id, x, z, h = 0) => { await b.ev(`tp(${x}, ${z}, ${h})`); await until(`S.areas.builtIds().includes('${id}')`); await b.sleep(1500); };
const scenes = JSON.parse(process.env.SCENES_JSON || '{}');
const S = (await import(process.env.SCENES || './scenes_areas.mjs')).default;
for (const k of Object.keys(S)) if (which.includes('all') || which.includes(k)) { try { await S[k]({ b, go, shot, until, ev: b.ev.bind(b) }); } catch (e) { console.log('scene', k, 'failed', String(e.message).slice(0, 300)); } }
console.log(b.logs.slice(0, 8));
await b.close();
