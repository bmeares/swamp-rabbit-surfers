// runs ON rog (GPU Chromium via Wayland): node char_cdp.mjs <url> <out.png> [W H]  -> waits for window.__ready (harness) or __srs.ready (game) and shoots the page or the #c canvas
import { spawn } from 'child_process'; import fs from 'fs';
const [url, out, W = '1800', H = '1200', wait = '1500'] = process.argv.slice(2);
const port = 9700 + Math.floor(Math.random() * 200), dir = '/tmp/cdp-chars-' + port;
const HL = process.env.HEADLESS ? ['--headless=new', '--use-gl=angle', '--use-angle=gl-egl'] : ['--ozone-platform=wayland'];
const ch = spawn('chromium', [...HL, '--enable-gpu-rasterization', '--ignore-gpu-blocklist', '--remote-debugging-port=' + port, '--user-data-dir=' + dir, '--no-first-run', `--window-size=${W},${H}`, '--enable-features=Vulkan', url], { stdio: 'ignore' });
const sleep = ms => new Promise(r => setTimeout(r, ms)); let ws;
for (let i = 0; i < 60; i++) { try { const t = await (await fetch(`http://127.0.0.1:${port}/json`)).json(); const p = t.find(x => x.type === 'page'); if (p) { ws = new WebSocket(p.webSocketDebuggerUrl); break; } } catch {} await sleep(500); }
await new Promise(r => ws.onopen = r);
let id = 0; const pend = new Map(), logs = [];
ws.onmessage = e => { const m = JSON.parse(e.data); if (m.method === 'Runtime.consoleAPICalled' && (m.params.type === 'error' || m.params.type === 'warning')) logs.push(m.params.type + ' ' + m.params.args.map(a => a.value ?? a.description).join(' ').slice(0, 300)); if (m.method === 'Runtime.exceptionThrown') logs.push('EXC ' + (m.params.exceptionDetails.exception?.description || m.params.exceptionDetails.text)); if (m.id && pend.has(m.id)) { pend.get(m.id)(m.result || m); pend.delete(m.id); } };
const send = (method, params = {}) => new Promise(r => { const i = ++id; pend.set(i, r); ws.send(JSON.stringify({ id: i, method, params })); });
const ev = async (expr) => (await send('Runtime.evaluate', { expression: expr, returnByValue: true })).result?.value;
await send('Runtime.enable'); if (process.env.HEADLESS) await send('Emulation.setDeviceMetricsOverride', { width: +W, height: +H, deviceScaleFactor: 1, mobile: false });
for (let i = 0; i < 240; i++) { if (await ev('!!(window.__ready || (window.__srs && window.__srs.ready))')) break; await sleep(1000); }
await sleep(+wait);
const data = (await send('Page.captureScreenshot', { format: 'png' })).data;
fs.writeFileSync(out, Buffer.from(data, 'base64'));
console.log('shot', out, logs.join(' | ').slice(0, 1200), await ev('JSON.stringify(window.__dbg||null) + " png=" + ((window.__png||"").length) + " fr=" + (window.__fr||0) + " px2=" + JSON.stringify(window.__px2)'));
ch.kill(); await sleep(400); fs.rmSync(dir, { recursive: true, force: true }); process.exit(0);
