// Runs ON rog (headless Chromium on the GTX 970M via ANGLE / EGL): character shots in the live game: pedestrians met at 3-5 m on Main St, the rider on a bike, the wardrobe turntable for a few looks.
// usage: node char_rog_game.mjs <base url of the build> <out prefix>     (HEADLESS flags: the windowed Wayland path returns blank WebGL canvases on rog right now)
import { spawn } from 'child_process'; import fs from 'fs';
const [base, out] = process.argv.slice(2);
const port = 9800 + Math.floor(Math.random() * 150), dir = '/tmp/cdp-charg-' + port;
const ch = spawn('chromium', ['--headless=new', '--use-gl=angle', '--use-angle=gl-egl', '--enable-gpu-rasterization', '--ignore-gpu-blocklist', '--remote-debugging-port=' + port, '--user-data-dir=' + dir, '--no-first-run', '--window-size=1600,900', base + '/index.html?shot=1&notitle=1&hour=12&at=111,-360,180&mode=walk&pr=1'], { stdio: 'ignore' });
const sleep = ms => new Promise(r => setTimeout(r, ms)); let ws;
for (let i = 0; i < 60; i++) { try { const t = await (await fetch(`http://127.0.0.1:${port}/json`)).json(); const p = t.find(x => x.type === 'page'); if (p) { ws = new WebSocket(p.webSocketDebuggerUrl); break; } } catch {} await sleep(500); }
await new Promise(r => ws.onopen = r);
let id = 0; const pend = new Map(), logs = [];
ws.onmessage = e => { const m = JSON.parse(e.data); if (m.method === 'Runtime.exceptionThrown') logs.push('EXC ' + (m.params.exceptionDetails.exception?.description || m.params.exceptionDetails.text).slice(0, 300)); if (m.id && pend.has(m.id)) { pend.get(m.id)(m.result || m); pend.delete(m.id); } };
const send = (method, params = {}) => new Promise(r => { const i = ++id; pend.set(i, r); ws.send(JSON.stringify({ id: i, method, params })); });
const ev = async (expr) => { const r = await send('Runtime.evaluate', { expression: expr, returnByValue: true, awaitPromise: true }); if (r.exceptionDetails) throw new Error('eval: ' + (r.exceptionDetails.exception?.description || '').slice(0, 300)); return r.result?.value; };
const shot = async (name) => { const r = await send('Page.captureScreenshot', { format: 'png' }); fs.writeFileSync(`${out}_${name}.png`, Buffer.from(r.data, 'base64')); console.log('shot', name); };
await send('Runtime.enable'); await send('Emulation.setDeviceMetricsOverride', { width: 1600, height: 900, deviceScaleFactor: 1, mobile: false });
for (let i = 0; i < 240; i++) { if (await ev('!!(window.__srs && window.__srs.ready)')) break; await sleep(1000); }
await sleep(30000);   // let the crowd fill
console.log(await ev('JSON.stringify(__srs.crowd.stats)'));
// 1. pedestrians: stand 3.6 m from the closest near agents, look at them (three different ones)
const N = await ev(`(()=>{const c=__srs.crowd,p=__srs.player.pos;return c.agents.filter(a=>!a.hidden&&!a.dead&&a.mode!=='sit'&&a.type!=='yarddog'&&!a.dog&&Math.hypot(a.x-p.x,a.z-p.z)<150).length})()`);
console.log('agents near the start', N);
for (let k = 0; k < Math.min(6, N); k++) {
  // stand 3.2 m in front of a walker and 1.6 m to the side, looking at them: the camera (4 m behind the rider) meets the face at about 5 m
  await ev(`(()=>{const c=__srs.crowd,p0={x:111,z:-360};const l=c.agents.filter(a=>!a.hidden&&!a.dead&&a.mode!=='sit'&&a.type!=='yarddog'&&!a.dog&&Math.hypot(a.x-p0.x,a.z-p0.z)<150).sort((a,b)=>Math.hypot(a.x-p0.x,a.z-p0.z)-Math.hypot(b.x-p0.x,b.z-p0.z));const a=l[${k}];
    const fx=Math.sin(a.yaw),fz=Math.cos(a.yaw),sx=fz,sz=-fx,px=a.x+fx*3.2+sx*1.6,pz=a.z+fz*3.2+sz*1.6,h=Math.atan2(a.x-px,-(a.z-pz));__srs.player.place(px,pz,h);__srs.fcam.snap&&__srs.fcam.snap();})()`);
  await sleep(1800); await shot('street_' + k);
}
// 2. the rider on a bike, then walking, wardrobe looks
await ev(`__srs.player.place(111,-330,0)`); await ev(`__srs.player.setMode('bike')`); await sleep(2500); await shot('bike');
await ev(`__srs.player.setMode('walk')`); await sleep(1500);
const looks = [{ build: 'male', outfit: 'casual', hair: 'crop', face: 'oval', skin_tone: 3, hair_colour: 1 }, { build: 'female', outfit: 'cycling', hair: 'ponytail', face: 'freckles', skin_tone: 2, hair_colour: 3, helmet_colour: 2 },
  { build: 'female', outfit: 'sundress', hair: 'long', face: 'round', skin_tone: 5, hair_colour: 0 }, { build: 'male', outfit: 'business', hair: 'afro', face: 'glasses', skin_tone: 6, hair_colour: 0 }, { build: 'male', outfit: 'flannel', hair: 'bun', face: 'beard', skin_tone: 1, hair_colour: 4 }];
await ev(`__ui.wardrobe.open('pause')`); await sleep(1200);
for (let i = 0; i < looks.length; i++) { await ev(`__ui.wardrobe.draft=Object.assign({},__ui.wardrobe.draft,${JSON.stringify(looks[i])});__ui.wardrobe.refresh()`); await sleep(1600); await shot('wardrobe_' + i); }
console.log(logs.join(' | ').slice(0, 500));
ch.kill(); await sleep(400); fs.rmSync(dir, { recursive: true, force: true }); process.exit(0);
