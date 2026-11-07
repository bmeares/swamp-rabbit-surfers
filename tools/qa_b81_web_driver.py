import json,sys
from pathlib import Path
from playwright.sync_api import sync_playwright
out=Path(sys.argv[2]);out.mkdir(parents=True,exist_ok=True)
backend=sys.argv[3] if len(sys.argv)>3 else 'vulkan'
with sync_playwright() as p:
 args=['--mute-audio','--ignore-gpu-blocklist','--no-proxy-server','--use-gl=angle','--use-angle='+backend]
 if backend=='vulkan':args+=['--enable-features=Vulkan,DefaultANGLEVulkan,VulkanFromANGLE']
 browser=p.chromium.launch(headless=False,args=args)
 page=browser.new_page(viewport={'width':1280,'height':800});logs=[]
 def log(message):
  logs.append(message.text);(out/'console.log').write_text('\n'.join(logs))
  if any(key in message.text for key in ['DIAG','SCRIPT ERROR','Godot Engine']):print(message.text,flush=True)
 page.on('console',log);page.on('pageerror',lambda error:print('PAGE_ERROR',error,flush=True))
 page.goto(sys.argv[1],timeout=120000)
 page.wait_for_function('window.diagReady',timeout=180000)
 page.screenshot(path=str(out/'initial.png'));print('READY '+str(page.evaluate('window.diagReady')),flush=True)
 for line in sys.stdin:
  cmd=json.loads(line)
  if 'command' in cmd:page.evaluate('(name)=>window.qa(name)',cmd['command'])
  if 'wait_ready' in cmd:page.wait_for_function('(label)=>window.diagReady===label',arg=cmd['wait_ready'],timeout=180000)
  page.wait_for_timeout(cmd.get('wait',500))
  if 'shot' in cmd:page.screenshot(path=str(out/cmd['shot']))
  if cmd.get('quit'):break
  print('OK '+str(page.evaluate('window.diagReady')),flush=True)
 browser.close()
