#!/usr/bin/env python3
"""Verify the deployed threaded Godot export, cross-origin isolation and audio.

Run:
    python3 tools/check_godot_https.py https://bmeares.com/greenville
Requires Playwright Chromium. Uses a fresh browser profile without secure-origin flags.
"""
import argparse
from pathlib import Path
ap = argparse.ArgumentParser()
ap.add_argument("origin", nargs="?", default="https://srs-b9.test", help="deployed HTTPS URL")
ap.add_argument("--evidence-dir", default="build/community-check")
ap.add_argument("--quality", choices=["Basic", "Low", "High", "Ultra"], default="Low")
a = ap.parse_args()
ROOT = Path(__file__).resolve().parents[1]
SHOTS = ROOT / a.evidence_dir
SHOTS.mkdir(parents=True, exist_ok=True)
from playwright.sync_api import sync_playwright
import time
with sync_playwright() as p:
 b=p.chromium.launch(args=['--use-gl=angle','--use-angle=swiftshader','--enable-unsafe-swiftshader','--ignore-gpu-blocklist','--no-proxy-server'])
 page=b.new_page(viewport={'width':1280,'height':720})
 logs=[];errors=[]
 def log(m):
  logs.append(m.text)
  
  if any(k in m.text for k in ['Godot Engine', 'CONTINUE', 'SCRIPT ERROR', 'RuntimeError']): print(m.text,flush=True)
 page.on('console',log);page.on('pageerror',lambda e:errors.append(str(e)))
 page.add_init_script("""
window.__srsAudio = [];
const OriginalContext = window.AudioContext;
window.AudioContext = new Proxy(OriginalContext, {
 construct(target, args) {
  const ctx = Reflect.construct(target, args);
  ctx.__srsAnalyser = ctx.createAnalyser();
  ctx.__srsWorklets = [];
  const add = ctx.audioWorklet.addModule.bind(ctx.audioWorklet);
  ctx.audioWorklet.addModule = function(url, ...args) {
   const promise = add(url, ...args);
   promise.then(() => ctx.__srsWorklets.push(url));
   return promise;
  };
  window.__srsAudio.push(ctx);
  return ctx;
 }
});
const originalConnect = AudioNode.prototype.connect;
AudioNode.prototype.connect = function(...args) {
 const result = originalConnect.apply(this, args);
 if (args[0] === this.context.destination && this.context.__srsAnalyser)
  originalConnect.call(this, this.context.__srsAnalyser);
 return result;
};
""")
 import mimetypes,urllib.parse
 def local_asset(route):
  name=urllib.parse.urlsplit(route.request.url).path.lstrip('/') or 'index.html'
  file=ROOT/'build/b9-web-godot'/name
  if not file.is_file():route.fulfill(status=404,body='Missing '+name);return
  route.fulfill(status=200,body=file.read_bytes(),headers={'Content-Type':mimetypes.guess_type(name)[0] or 'application/octet-stream','Cross-Origin-Opener-Policy':'same-origin','Cross-Origin-Embedder-Policy':'require-corp','Cross-Origin-Resource-Policy':'same-origin'})
 page.route(a.origin.rstrip('/')+'/**',local_asset)
 page.goto(a.origin.rstrip('/') + '/?args=--quality=' + a.quality,timeout=120000)
 print('HTTPS context:',page.evaluate('({secure:isSecureContext, isolated:crossOriginIsolated, threads:GODOT_THREADS_ENABLED})'),flush=True)
 assert page.evaluate('isSecureContext && crossOriginIsolated && GODOT_THREADS_ENABLED && typeof SharedArrayBuffer !== "undefined"')
 page.wait_for_function("!document.querySelector('#status')",timeout=120000)
 page.wait_for_timeout(8000)
 page.screenshot(path=str(SHOTS / 'godot-https-title.png'))
 page.mouse.click(240,390);page.wait_for_timeout(1500);page.mouse.click(625,292)
 deadline=time.monotonic()+180
 while time.monotonic()<deadline and not any('GAMEPLAY ready' in l for l in logs):
  page.wait_for_timeout(5000)
 assert any('GAMEPLAY ready' in l for l in logs),'Play did not finish loading'
 page.wait_for_timeout(6000)
 page.screenshot(path=str(SHOTS / 'godot-https-play.png'))
 assert not errors,errors
 assert any('PHYSICS tier=' + a.quality + ' ' in l for l in logs), 'Requested quality did not run'
 assert not any('SCRIPT ERROR' in l for l in logs)
 assert not any('Failed loading resource' in l or 'Resource file not found' in l for l in logs)
 (SHOTS / 'console.log').write_text('\n'.join(logs))
 audio = page.evaluate("""window.__srsAudio.map(ctx => {
 const samples = new Float32Array(ctx.__srsAnalyser.fftSize);
 ctx.__srsAnalyser.getFloatTimeDomainData(samples);
 return {state:ctx.state, rate:ctx.sampleRate, worklets:ctx.__srsWorklets,
         peak:Math.max(...samples.map(Math.abs))};
})""")
 print('Audio:',audio,flush=True)
 assert any(c['state']=='running' and c['worklets'] for c in audio),audio
 print('PASS: HTTPS gameplay, threaded engine, cross-origin isolation, running audio and loaded worklets.',flush=True)
 b.close()
