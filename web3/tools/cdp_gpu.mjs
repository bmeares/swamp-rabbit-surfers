// CDP driver for rog (GTX 970M, Wayland, real GPU): same interface as cdp_lib.mjs launch() but a windowed chromium the way cdp_bench.mjs starts it. Run ON rog with
// XDG_RUNTIME_DIR=/run/user/1000 WAYLAND_DISPLAY=wayland-0 (see rog_events.sh). export launchGpu(url, {size, uncap})
import { spawn } from 'child_process'; import fs from 'fs';
export async function launchGpu(url, { size = '1600,900', uncap = false } = {}) {
  const port = 9222 + Math.floor(Math.random() * 500), dir = '/tmp/cdp-ev-' + port;
  const args = ['--ozone-platform=wayland', '--enable-gpu-rasterization', '--ignore-gpu-blocklist', '--remote-debugging-port=' + port, '--user-data-dir=' + dir, '--no-first-run', '--window-size=' + size, '--enable-unsafe-webgpu', ...(uncap ? ['--disable-frame-rate-limit', '--disable-gpu-vsync'] : []), url];
  const ch = spawn('chromium', args, { stdio: 'ignore' });
  const sleep = ms => new Promise(r => setTimeout(r, ms));
  let ws;
  for (let i = 0; i < 60 && !ws; i++) { try { const t = await (await fetch(`http://127.0.0.1:${port}/json`)).json(); const p = t.find(x => x.type === 'page'); if (p) ws = new WebSocket(p.webSocketDebuggerUrl); } catch {} if (!ws) await sleep(500); }
  await new Promise(r => ws.onopen = r);
  let id = 0; const pend = new Map(), logs = [];
  ws.onmessage = e => { const m = JSON.parse(e.data);
    if (m.method === 'Runtime.exceptionThrown') logs.push('EXC ' + (m.params.exceptionDetails.exception?.description || m.params.exceptionDetails.text).slice(0, 600));
    else if (m.method === 'Runtime.consoleAPICalled') { const s = m.params.args.map(a => a.value ?? a.description).join(' '); if (m.params.type === 'error') logs.push(s.slice(0, 400)); }
    if (m.id && pend.has(m.id)) { pend.get(m.id)(m.result || m); pend.delete(m.id); } };
  const send = (method, params = {}) => new Promise(r => { const i = ++id; pend.set(i, r); ws.send(JSON.stringify({ id: i, method, params })); });
  await send('Runtime.enable');
  const ev = async (expr) => { const r = await send('Runtime.evaluate', { expression: expr, returnByValue: true, awaitPromise: true }); if (r.exceptionDetails) throw new Error('eval: ' + (r.exceptionDetails.exception?.description || r.exceptionDetails.text)); return r.result?.value; };
  const shot = async (file) => { const r = await send('Page.captureScreenshot', { format: 'png' }); fs.writeFileSync(file, Buffer.from(r.data, 'base64')); };
  const close = async () => { try { ws.close(); } catch {} ch.kill(); await sleep(500); fs.rmSync(dir, { recursive: true, force: true }); };
  return { ev, shot, close, logs, sleep, send };
}
