// Runs ON rog (GPU Chromium over CDP): screenshots of the story layer in the live game: dialogue, quest tracker + beacon, journal tabs, restaurant menu, lore plaque, mice, postcards.
// usage: node story_rog.mjs <base url> <outdir>      (see tools/rog_story.sh, which builds, locks rog, rsyncs, runs this and copies the pngs back)
import { spawn } from 'child_process'; import fs from 'fs';
const [base, out] = process.argv.slice(2); fs.mkdirSync(out, { recursive: true });
const port = 9700 + Math.floor(Math.random() * 200), dir = '/tmp/cdp-story-' + port;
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
const tp = async (x, z, h = 0) => { await ev(`(()=>{__srs.player.place(${x},${z},${h});__srs.fcam.snap();})()`); await sleep(1200); };
await send('Runtime.enable');
if (!await until('window.__srs && window.__srs.ready && window.__srs.story && window.__srs.story.ready', 180000)) { console.log('never ready', logs); process.exit(2); }
await ev('localStorage.clear()'); await sleep(1500);
console.log('gpu', await ev(`(()=>{const gl=__srs.renderer.getContext();const e=gl.getExtension('WEBGL_debug_renderer_info');return e?gl.getParameter(e.UNMASKED_RENDERER_WEBGL):'?'})()`));

// dialogue with the nearest resident at Unity Park
await until("__srs.crowd.npcs.has('gus_petrakis')", 90000);
await ev("(()=>{const a=__srs.crowd.npcs.get('gus_petrakis');__srs.player.place(a.x-1.6,a.z+0.4,Math.PI/2);__srs.fcam.snap();})()"); await sleep(1800);
await ev("__srs.crowd.npcs.get('gus_petrakis') && (window.__gus = __srs.crowd.npcs.get('gus_petrakis'))");
await shot('story_01_talk_prompt');
await ev("__srs.interact.press('KeyF')"); await until('__srs.story.dialogue.isOpen', 8000); await sleep(600); await shot('story_02_dialogue');
await key('Digit1', '1'); await sleep(500); await shot('story_03_dialogue_next');
for (let i = 0; i < 6 && await ev('__srs.story.dialogue.isOpen'); i++) { await key('Digit1', '1'); await sleep(200); }
await ev("__srs.story.dialogue.isOpen && __srs.story.dialogue.close()"); await sleep(400);

// quest tracker, minimap diamond and the beacon over the goal
await ev("__srs.story.quests.start('q_courier_sprint'); __srs.story.quests.track='q_courier_sprint'"); const hy = await ev("__srs.story.data.place('hyatt_regency')");
await tp(hy.x + 6, hy.z + 70, 0); await sleep(1500); await shot('story_04_quest_beacon');

// restaurant
const ca = await ev("__srs.story.data.rest.carolina_ale_house"); await ev('__save.data.progress.bucks=60; __save.addBucks(0)');
await tp(ca.x, ca.z + 3.5, 0); await until("/^Eat at/.test(__srs.story.prompt)", 20000); await sleep(600); await shot('story_05_restaurant_prompt');
await ev("__srs.interact.press('KeyF')"); await until('__srs.story.eat.isOpen', 8000); await sleep(500); await shot('story_06_menu');
await key('Digit2', '2'); await sleep(900); await shot('story_07_after_meal');

// lore plaque at the falls + a real postcard
await tp(0, 100, Math.PI); await until("/^Read:/.test(__srs.story.prompt)", 20000); await ev("__srs.interact.press('KeyF')"); await sleep(1500); await shot('story_08_lore_plaque');
await ev("__srs.story.lore.el.classList.remove('show')");
const postcard = async () => { await ev("(async () => { const p = __srs.interact.photo; p.enter(); await new Promise(r => setTimeout(r, 900)); await p.snap(); await new Promise(r => setTimeout(r, 400)); p.exit(); })()"); await sleep(1200); };
await tp(-70, 150, Math.PI * 0.6); await postcard();
await tp(-1088, -700, Math.PI); await postcard();

// the mice
await ev("__srs.story.minigames.select('mice_on_main')"); const m0 = await ev("__srs.story.minigames.mice[2]");
await tp(m0.x, m0.z + 2.6, 0); await ev('__srs.fcam.pitch=0.55'); await sleep(1200); await shot('story_09_mouse');

// journal
await ev("__srs.story.journal.open('quests')"); await sleep(700); await shot('story_10_journal_quests');
for (const tab of ['activities', 'field', 'lore', 'postcards', 'stats']) { await ev(`document.querySelector('[data-tab=${tab}]').click()`); await sleep(tab === 'postcards' ? 1400 : 500); await shot('story_11_journal_' + tab); }
await ev("document.querySelector('[data-tab=postcards]').click()"); await sleep(500); await ev("document.querySelector('.jr-pc') && document.querySelector('.jr-pc').click()"); await sleep(700); await shot('story_12_postcard_large');
await ev("__srs.story.journal.close()"); await sleep(500);
console.log('story ms/frame', await ev('(__srs.story.stat.ms / Math.max(1, __srs.story.stat.frames)).toFixed(3)'), 'errors', JSON.stringify(logs));
ch.kill(); await sleep(500); fs.rmSync(dir, { recursive: true, force: true }); process.exit(0);
