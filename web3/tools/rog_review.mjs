// Runs ON rog (headless Chromium on the GTX 970M via ANGLE / EGL): one page load, many spots. usage: node rog_review.mjs <base url> <out dir> <spots.json> [only]
// spots.json: [{ n, x, z, h (deg), hour, mode, js (eval before the shot), wait (ms) }]
import { spawn } from 'child_process'; import fs from 'fs';
const [base, out, spotsFile, only = ''] = process.argv.slice(2);
const spots = JSON.parse(fs.readFileSync(spotsFile, 'utf8')).filter(s => s.n.includes(only));
const port = 9300 + Math.floor(Math.random() * 300), dir = '/tmp/cdp-rev-' + port; fs.mkdirSync(out, { recursive: true });
const ch = spawn('chromium', ['--headless=new', '--use-gl=angle', '--use-angle=gl-egl', '--enable-gpu-rasterization', '--ignore-gpu-blocklist', '--remote-debugging-port=' + port, '--user-data-dir=' + dir, '--no-first-run', '--window-size=1600,900', base + '/index.html?notitle=1&hour=12&at=0,92,0&mode=walk&shot=1'], { stdio: 'ignore' });
const sleep = ms => new Promise(r => setTimeout(r, ms)); let ws;
for (let i = 0; i < 60; i++) { try { const t = await (await fetch(`http://127.0.0.1:${port}/json`)).json(); const p = t.find(x => x.type === 'page'); if (p) { ws = new WebSocket(p.webSocketDebuggerUrl); break; } } catch {} await sleep(500); }
await new Promise(r => ws.onopen = r);
let id = 0; const pend = new Map(), logs = [];
ws.onmessage = e => { const m = JSON.parse(e.data); if (m.method === 'Runtime.exceptionThrown') logs.push('EXC ' + (m.params.exceptionDetails.exception?.description || m.params.exceptionDetails.text).slice(0, 400)); if (m.method === 'Runtime.consoleAPICalled' && m.params.type === 'error') logs.push('ERR ' + m.params.args.map(a => a.value ?? a.description).join(' ').slice(0, 300)); if (m.id && pend.has(m.id)) { pend.get(m.id)(m.result || m); pend.delete(m.id); } };
const send = (method, params = {}) => new Promise(r => { const i = ++id; pend.set(i, r); ws.send(JSON.stringify({ id: i, method, params })); });
const ev = async (expr) => { const r = await send('Runtime.evaluate', { expression: expr, returnByValue: true, awaitPromise: true }); if (r.exceptionDetails) return 'EVALERR ' + (r.exceptionDetails.exception?.description || '').slice(0, 200); return r.result?.value; };
await send('Runtime.enable'); await send('Emulation.setDeviceMetricsOverride', { width: 1600, height: 900, deviceScaleFactor: 1, mobile: false });
for (let i = 0; i < 240; i++) { if (await ev('!!(window.__srs && window.__srs.ready)')) break; await sleep(1000); }
await sleep(+(process.env.WARM || 8000));
for (const s of spots) {
  const r = await ev(`(async()=>{const S=__srs;S.player.setMode(${JSON.stringify(s.mode || 'walk')});S.setHour(${s.hour ?? 12});${s.x !== undefined ? `S.player.place(${s.x},${s.z},${s.h || 0});S.fcam.snap&&S.fcam.snap();` : ''}let R;${s.js ? `R=await (async()=>{${s.js}})();` : ''}return R===undefined?'ok':JSON.stringify(R)})()`);
  await sleep(s.wait || 6000); if (s.after) console.log('after', s.n, JSON.stringify(await ev(s.after)));
  const p = await send('Page.captureScreenshot', { format: 'png' }); fs.writeFileSync(`${out}/${s.n}.png`, Buffer.from(p.data, 'base64')); console.log('shot', s.n, r);
}
console.log(logs.slice(0, 12).join('\n'));
ch.kill(); await sleep(400); fs.rmSync(dir, { recursive: true, force: true }); process.exit(0);
