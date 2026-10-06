#!/usr/bin/env python3
"""Verify the single-thread Godot export on an ordinary HTTP LAN origin.

Start serve.py with --bind 0.0.0.0, then run:
    python3 tools/check_godot_http.py http://<server-LAN-IP>:8060
Requires Playwright Chromium. Uses a fresh browser profile without secure-origin flags.
"""
import argparse
from pathlib import Path
ap = argparse.ArgumentParser()
ap.add_argument("origin", help="plain HTTP LAN origin; localhost would mask secure-context failures")
a = ap.parse_args()
ROOT = Path(__file__).resolve().parents[1]
SHOTS = ROOT / "build/community-check"
SHOTS.mkdir(parents=True, exist_ok=True)
from playwright.sync_api import sync_playwright
import time
with sync_playwright() as p:
 b=p.chromium.launch(args=['--use-gl=angle','--use-angle=swiftshader','--enable-unsafe-swiftshader','--ignore-gpu-blocklist','--no-proxy-server'])
 page=b.new_page(viewport={'width':1280,'height':720},extra_http_headers={'Accept-Encoding':'identity'})
 logs=[];errors=[]
 def log(m):
  logs.append(m.text)
  
  if any(k in m.text for k in ['Godot Engine', 'CONTINUE', 'SCRIPT ERROR', 'RuntimeError']): print(m.text,flush=True)
 page.on('console',log);page.on('pageerror',lambda e:errors.append(str(e)))
 page.goto(a.origin.rstrip('/') + '/?args=--quality=Low',timeout=120000)
 print('HTTP context:',page.evaluate('({secure:isSecureContext, isolated:crossOriginIsolated, threads:GODOT_THREADS_ENABLED})'),flush=True)
 assert page.evaluate('!isSecureContext && !GODOT_THREADS_ENABLED')
 page.wait_for_function("!document.querySelector('#status')",timeout=120000)
 page.wait_for_timeout(8000)
 page.screenshot(path=str(SHOTS / 'godot-http-title.png'))
 page.mouse.click(240,390);page.wait_for_timeout(1500);page.mouse.click(625,292)
 deadline=time.monotonic()+180
 while time.monotonic()<deadline and not any('CONTINUE ready' in l for l in logs):
  page.wait_for_timeout(5000)
 assert any('CONTINUE ready' in l for l in logs),'Play did not finish loading'
 page.wait_for_timeout(6000)
 page.screenshot(path=str(SHOTS / 'godot-http-play.png'))
 assert not errors,errors
 assert not any('SCRIPT ERROR' in l for l in logs)
 print('PASS: plain LAN HTTP entered play without secure-context exception or script errors.',flush=True)
 b.close()
