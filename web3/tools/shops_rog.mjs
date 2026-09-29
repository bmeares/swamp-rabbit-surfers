// Runs ON rog (GPU Chromium over CDP): screenshots of the shops layer in the live game: Cafe stand + shop card, BCycle station + rental, museum visit, food truck, storefront signs on Main St (day + dusk).
// usage: node shops_rog.mjs <base url> <outdir>      (see tools/rog_shops.sh, which builds, locks rog, rsyncs, runs this and copies the pngs back)
import { spawn } from 'child_process'; import fs from 'fs';
const [base, out] = process.argv.slice(2); fs.mkdirSync(out, { recursive: true });
const port = 9700 + Math.floor(Math.random() * 200), dir = '/tmp/cdp-shops-' + port;
const size = process.env.SIZE || '1600,900';
const ch = spawn('chromium', ['--ozone-platform=wayland', '--enable-gpu-rasterization', '--ignore-gpu-blocklist', '--remote-debugging-port=' + port, '--user-data-dir=' + dir, '--no-first-run', '--window-size=' + size, base + '/index.html?shot=1&notitle=1&at=-1088,-736,0&mode=walk&hour=10&pr=1' + (process.env.TOUCH ? '&touch=1' : '')], { stdio: 'ignore' });
const sleep = ms => new Promise(r => setTimeout(r, ms));
let ws; for (let i = 0; i < 60; i++) { try { const t = await (await fetch(`http://127.0.0.1:${port}/json`)).json(); const p = t.find(x => x.type === 'page'); if (p) { ws = new WebSocket(p.webSocketDebuggerUrl); break; } } catch {} await sleep(500); }
await new Promise(r => ws.onopen = r);
let id = 0; const pend = new Map(), logs = [];
ws.onmessage = e => { const m = JSON.parse(e.data); if (m.method === 'Runtime.exceptionThrown') logs.push('EXC ' + (m.params.exceptionDetails.exception?.description || m.params.exceptionDetails.text).slice(0, 300)); if (m.id && pend.has(m.id)) { pend.get(m.id)(m.result || m); pend.delete(m.id); } };
const send = (method, params = {}) => new Promise(r => { const i = ++id; pend.set(i, r); ws.send(JSON.stringify({ id: i, method, params })); });
const ev = async (expr) => { const r = await send('Runtime.evaluate', { expression: expr, returnByValue: true, awaitPromise: true }); return r.result?.value; };
const until = async (expr, ms = 60000) => { const t = Date.now(); while (Date.now() - t < ms) { if (await ev(expr)) return true; await sleep(300); } return false; };
const shot = async (name) => { const r = await send('Page.captureScreenshot', { format: 'png' }); fs.writeFileSync(`${out}/${name}.png`, Buffer.from(r.data, 'base64')); console.log('shot', name); };
const key = async (code, k) => { for (const type of ['keyDown', 'keyUp']) await send('Input.dispatchKeyEvent', { type, code, key: k || code.replace('Key', '').toLowerCase(), windowsVirtualKeyCode: code.startsWith('Key') ? code.charCodeAt(3) : code.startsWith('Digit') ? 48 + +code[5] : 0, text: type === 'keyDown' ? (k || '') : undefined }); };
const look = async (x, z, dist, ang, pitch = 0.16, wait = 2200) => { await ev(`(()=>{const s=__srs,px=${x}+Math.cos(${ang})*${dist},pz=${z}+Math.sin(${ang})*${dist};s.interact.teleport(px,pz);s.setCam(Math.atan2(${x}-px,-(${z}-pz)),${pitch});})()`); await sleep(wait); };
await ev("(()=>{__srs.env.hour = 11;})()");

// Cafe trail stand + shop card
await look(-1768, -2242, 9, 0.6, 0.2, 5000); await shot('shops_01_cafe_stand');
await ev('__save.data.progress.bucks=700; __save.addBucks(0)');
await ev("(()=>{const c=__srs.story.shops.cafePoint();__srs.interact.teleport(c.x+1.5,c.z);__srs.setCam(1.6,0.3);})()"); await until("/Shop at the/.test(__srs.story.prompt)", 10000); await sleep(500);
await ev("__srs.interact.press('KeyF')"); await until('__srs.story.shops.menu.isOpen', 6000); await sleep(600); await shot('shops_02_cafe_card');
await key('Digit1', '1'); await sleep(700); await shot('shops_03_bike_bought'); await key('Escape', 'Escape'); await sleep(500);

// BCycle station + rental
const st = await ev("__srs.story.shops.bcycle.list.find(b=>b.name=='City Hall')");
await look(st.x, st.z, 7, st.yaw, 0.18, 4500); await shot('shops_04_bcycle_station');
await ev("(()=>{__srs.story.save.data.progress.owned.length=0;__srs.story.shops.gating.armed=true;})()");
await ev(`(()=>{__srs.interact.teleport(${st.x}+2,${st.z});})()`); await until("/Rent a BCycle/.test(__srs.story.prompt)", 10000); await ev("__srs.interact.press('KeyF')"); await sleep(1800); await shot('shops_05_bcycle_rented');
await ev("(()=>{const s=__srs.story.shops; s.until=s.time+0.1; s.gating.armed=false;})()"); await sleep(800);

// museum
const v = await ev("__srs.story.shops.data.visits.find(x=>x.id=='upcountry_history_museum')");
await look(v.x, v.z, 12, 0.8, 0.14, 4500); await shot('shops_06_museum');
await ev(`(()=>{__srs.interact.teleport(${v.x}+2,${v.z});})()`); await until("/Visit Upcountry/.test(__srs.story.prompt)", 10000); await ev("__srs.interact.press('KeyF')"); await sleep(1200); await shot('shops_07_museum_visit');

// food truck at Unity Park
await ev("(()=>{__srs.interact.teleport(-1063,-705);})()"); await until("__srs.story.shops.vendors.trucks.some(t=>t.placed)", 60000);
const tk = await ev("__srs.story.shops.vendors.trucks.find(t=>t.placed)"); await look(tk.x2, tk.z2, 9, 0.9, 0.14, 4000); await shot('shops_08_food_truck');
await ev(`(()=>{__srs.interact.teleport(${tk.cx},${tk.cz});})()`); await until("/^Buy from/.test(__srs.story.prompt)", 10000); await ev("__srs.interact.press('KeyF')"); await sleep(900); await shot('shops_09_truck_menu'); await key('Escape', 'Escape'); await sleep(400);

// storefront signs on Main St, day and dusk
await look(142.83, -405.73, 13, 3.3, 0.14, 5000); await shot('shops_10_signs_day');
await look(125, -650, 22, 1.1, 0.1, 3000); await shot('shops_11_signs_street');
await ev("__srs.env.hour = 19.6"); await look(142.83, -405.73, 13, 3.3, 0.14, 4500); await shot('shops_12_signs_dusk');
console.log('signs drawn', await ev('__srs.story.shops.signs.drawn'), 'painted', await ev('__srs.story.shops.signs.stat.painted'), 'errors', JSON.stringify(logs));
process.exit(0);
