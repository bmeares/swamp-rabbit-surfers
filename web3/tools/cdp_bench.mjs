// usage: node cdp.mjs <url> <outprefix> <mode: shot|bench> <waitSec>
import { spawn } from 'child_process'; import fs from 'fs';
const [url, out, mode, wait, browser] = process.argv.slice(2);
const port = 9222 + Math.floor(Math.random() * 500);
const args = ['--ozone-platform=wayland', '--enable-gpu-rasterization', '--ignore-gpu-blocklist', '--remote-debugging-port=' + port, '--user-data-dir=/tmp/cdp-' + port, '--no-first-run', '--window-size=1600,900', '--enable-unsafe-webgpu'].concat(process.env.UNCAP ? ['--disable-frame-rate-limit', '--disable-gpu-vsync'] : []).concat([url]);
const ch = spawn('chromium', args, { stdio: 'ignore' });
const sleep = ms => new Promise(r => setTimeout(r, ms));
let ws;
for (let i = 0; i < 60; i++) { try { const t = await (await fetch(`http://127.0.0.1:${port}/json`)).json(); const p = t.find(x => x.type === 'page'); if (p) { ws = new WebSocket(p.webSocketDebuggerUrl); break; } } catch {} await sleep(500); }
await new Promise(r => ws.onopen = r);
let id = 0; const pend = new Map();
ws.onmessage = e => { const m = JSON.parse(e.data); if (m.method === 'Runtime.exceptionThrown') fs.appendFileSync(out + '.log', 'EXC ' + JSON.stringify(m.params.exceptionDetails.exception?.description || m.params.exceptionDetails.text).slice(0, 800) + '\n'); if (m.id && pend.has(m.id)) { pend.get(m.id)(m.result || m); pend.delete(m.id); } else if (m.method === 'Runtime.consoleAPICalled') { const s = m.params.args.map(a => a.value ?? a.description).join(' '); if (/BENCH|error|Error|perf/i.test(s)) fs.appendFileSync(out + '.log', s.slice(0, 600) + '\n'); } };
const send = (method, params = {}) => new Promise(r => { const i = ++id; pend.set(i, r); ws.send(JSON.stringify({ id: i, method, params })); });
const ev = async (expr) => (await send('Runtime.evaluate', { expression: expr, returnByValue: true })).result?.value;
await send('Runtime.enable');
if (mode === 'shot') {
  for (let i = 0; i < 180; i++) { if (await ev('window.__srs && window.__srs.ready')) break; await sleep(1000); }
  await sleep(+wait * 1000);
  const r = await send('Page.captureScreenshot', { format: 'png' }); fs.writeFileSync(out + '.png', Buffer.from(r.data, 'base64'));
  console.log('shot', out, await ev('document.getElementById("hud").textContent')); if (process.env.EVAL) console.log('EVAL', await ev(process.env.EVAL));
} else if (mode === 'bench') {
  const t0 = Date.now();
  for (;;) { const r = await ev('JSON.stringify(window.__benchResult||null)'); if (r && r !== 'null') { fs.writeFileSync(out + '.json', r); console.log(r.slice(0, 300)); break; } if (Date.now() - t0 > (+wait) * 1000) { console.log('timeout'); break; } await sleep(2000); }
} else if (mode === 'godot') {
  // let it load, then sample the perf telemetry lines from the console for `wait` seconds
  await sleep(+wait * 1000);
  const r = await send('Page.captureScreenshot', { format: 'png' }); fs.writeFileSync(out + '.png', Buffer.from(r.data, 'base64'));
}
ch.kill(); await sleep(500); process.exit(0);
