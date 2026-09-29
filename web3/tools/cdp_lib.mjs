// Minimal headless-Chromium CDP driver for tests: const b = await launch(url); await b.ev('expr'); b.close()
import { spawn } from 'child_process'; import fs from 'fs';
export async function launch(url, { bin = process.env.CHROME || 'chromium-browser', size = '1280,720', gpu = !!process.env.SRS_GPU } = {}) {
  const port = 9600 + Math.floor(Math.random() * 300), dir = '/tmp/cdp-ix-' + port;
  const args = ['--headless=new', '--no-sandbox', '--remote-debugging-port=' + port, '--user-data-dir=' + dir, '--no-first-run', '--window-size=' + size, '--ignore-gpu-blocklist',
    ...(gpu ? ['--use-angle=gl-egl', '--use-gl=angle'] : ['--use-angle=swiftshader', '--use-gl=angle', '--enable-unsafe-swiftshader']), url];
  const ch = spawn(bin, args, { stdio: process.env.SRS_CHROME_LOG ? ['ignore', fs.openSync(process.env.SRS_CHROME_LOG, 'a'), fs.openSync(process.env.SRS_CHROME_LOG, 'a')] : 'ignore' });
  ch.on('exit', (c, sg) => { if (process.env.SRS_CHROME_LOG) fs.appendFileSync(process.env.SRS_CHROME_LOG, `\nCHROME EXIT ${c} ${sg}\n`); });
  const sleep = ms => new Promise(r => setTimeout(r, ms));
  let ws;
  for (let i = 0; i < 60 && !ws; i++) { try { const t = await (await fetch(`http://127.0.0.1:${port}/json`)).json(); const p = t.find(x => x.type === 'page'); if (p) ws = new WebSocket(p.webSocketDebuggerUrl); } catch {} if (!ws) await sleep(500); }
  await new Promise(r => ws.onopen = r);
  let id = 0; const pend = new Map(), logs = [];
  ws.onmessage = e => { const m = JSON.parse(e.data);
    if (m.method === 'Runtime.exceptionThrown') logs.push('EXC ' + (m.params.exceptionDetails.exception?.description || m.params.exceptionDetails.text).slice(0, 600));
    else if (m.method === 'Runtime.consoleAPICalled') { const s = m.params.args.map(a => a.value ?? a.description).join(' '); if (m.params.type === 'error' || /IXLOG/.test(s)) logs.push(s.slice(0, 400)); }
    if (m.id && pend.has(m.id)) { pend.get(m.id)(m.result || m); pend.delete(m.id); } };
  const send = (method, params = {}) => new Promise(r => { const i = ++id; pend.set(i, r); ws.send(JSON.stringify({ id: i, method, params })); });
  await send('Runtime.enable');
  const ev = async (expr) => { const r = await send('Runtime.evaluate', { expression: expr, returnByValue: true, awaitPromise: true }); if (r.exceptionDetails) throw new Error('eval: ' + (r.exceptionDetails.exception?.description || r.exceptionDetails.text)); return r.result?.value; };
  const shot = async (file) => { const r = await send('Page.captureScreenshot', { format: 'png' }); fs.writeFileSync(file, Buffer.from(r.data, 'base64')); };
  const close = async () => { try { ws.close(); } catch {} ch.kill(); await sleep(300); fs.rmSync(dir, { recursive: true, force: true }); };
  return { ev, shot, close, logs, sleep, send };
}
