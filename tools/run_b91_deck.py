import argparse,fcntl,hashlib,json,os,pathlib,re,shutil,subprocess,time
from profile_data_guard import snapshot as protected_snapshot
ap=argparse.ArgumentParser();ap.add_argument('label');ap.add_argument('pack');ap.add_argument('--quality',default='High');ap.add_argument('--resolution',default='Auto');ap.add_argument('--kind',default='all');ap.add_argument('--reuse-xdg',default='');ap.add_argument('--no-items',action='store_true');ap.add_argument('--course',default='unity');ap.add_argument('--second',default='platform_climb');ap.add_argument('--engine',default=str(pathlib.Path.home()/'srs-b82-review/godot'));ap.add_argument('--steam-managed',action='store_true');ap.add_argument('--hud-ablation',action='store_true');ap.add_argument('--stream-ablation',action='store_true');ap.add_argument('--split-matrix',action='store_true');ap.add_argument('--views',type=int,default=4);ap.add_argument('--camera',default='split',choices=['split','shared']);ap.add_argument('--windows',type=int,default=2,choices=[1,2]);ap.add_argument('--diagnostic',default='none');ap.add_argument('--render-thread',default='safe',choices=['safe','separate']);args=ap.parse_args()
assert args.label.replace('-','').replace('_','').isalnum()
base=pathlib.Path.home()/'srs-b91-review';case=base/args.label;assert not case.exists();case.mkdir(parents=True)
lock=open('/tmp/srs-deck.lock','a+');fcntl.flock(lock,fcntl.LOCK_EX|fcntl.LOCK_NB)
for p in pathlib.Path('/proc').iterdir():
 if not p.name.isdigit():continue
 try:
  argv=(p/'cmdline').read_bytes().split(b'\0');name=pathlib.Path(os.fsdecode(argv[0])).name if argv else ''
  if any(word in name.lower() for word in ['swamp','godot','wine','proton']):raise SystemExit('Existing game: '+p.name+' '+name)
 except (FileNotFoundError,PermissionError,ProcessLookupError):pass
real=pathlib.Path.home()/'.local/share/godot/app_userdata/Swamp Rabbit Surfers'
def guard():return {p.name:hashlib.sha256(p.read_bytes()).hexdigest() for p in list(real.glob('*.json'))+list(real.glob('*.cfg'))}
before=guard();(case/'player-before.json').write_text(json.dumps(before,indent=2))
protected_before=protected_snapshot();(case/'protected-before.json').write_text(json.dumps(protected_before,indent=2))
private=pathlib.Path(args.reuse_xdg).resolve() if args.reuse_xdg else case
assert private.parent==base.resolve() and (not args.reuse_xdg or (private/'xdg').is_dir()),'Reuse must name an existing owned review case'
user=private/'xdg/godot/app_userdata/Swamp Rabbit Surfers'
if not args.reuse_xdg:
 user.mkdir(parents=True)
 if (real/'settings.json').exists():shutil.copy2(real/'settings.json',user/'settings.json')
 for name in ['cache','shader_cache','vulkan']:
  if (real/name).is_dir():shutil.copytree(real/name,user/name)
env=dict(os.environ,XDG_DATA_HOME=str(private/'xdg'),XDG_CONFIG_HOME=str(private/'config'),XDG_CACHE_HOME=str(private/'cache'),XDG_STATE_HOME=str(private/'state'),XDG_RUNTIME_DIR='/run/user/1000',DISPLAY=':1',SteamAppId='3952275896',SRS_GPU_PROFILE='1')
env.pop('TMUX',None);env.pop('TMUX_PANE',None)
installed=pathlib.Path.home()/'Games/SwampRabbitSurfers';binary=pathlib.Path(args.engine);pack=pathlib.Path(args.pack).resolve();assert binary.is_file() and pack.is_file()
identity={'runtime':'exact-pack three-event ordinary Player._act movement/look/action probe; separate staged item captures and installed retail proof','pack':str(pack),'pack_bytes':pack.stat().st_size,'pack_sha256':hashlib.sha256(pack.read_bytes()).hexdigest(),'binary':str(binary),'binary_sha256':hashlib.sha256(binary.read_bytes()).hexdigest(),'cache_conditions':'fresh isolated XDG; copied real world/shader/vulkan caches, matching shipped seeder; shared OS caches not flushed','power':{},'panel':{}}
identity['reused_private_xdg']=str(private) if args.reuse_xdg else None
if args.reuse_xdg:identity['cache_conditions']='Same existing owned private XDG/data/config/cache/state directories reused without flushing; shader/world/OS caches warm from the prior exact-pack run'
def hardware_sample():
 row={'time':time.time(),'temperatures':{},'cpu_khz':[]}
 for d in pathlib.Path('/sys/class/hwmon').glob('hwmon*'):
  name=(d/'name').read_text().strip() if (d/'name').exists() else d.name
  for p in d.glob('temp*_input'):
   try:row['temperatures'][name+'/'+p.name]=int(p.read_text())/1000
   except (OSError,ValueError):pass
 for p in pathlib.Path('/sys/devices/system/cpu').glob('cpu[0-9]*/cpufreq/scaling_cur_freq'):
  try:row['cpu_khz'].append(int(p.read_text()))
  except (OSError,ValueError):pass
 return row
hardware=[hardware_sample()]
for d in pathlib.Path('/sys/class/power_supply').glob('*'):
 identity['power'][d.name]={p.name:p.read_text().strip() for p in d.iterdir() if p.name in ['type','status','capacity','online','current_now','voltage_now']}
for p in pathlib.Path('/sys/class/drm').glob('card*-eDP-*/dpms'):identity['panel'][str(p)]=p.read_text().strip()
assert 'On' in identity['panel'].values(),'Panel must be on'
if args.diagnostic=='fixed_ground':
 identity['ground_override_sha256']=hashlib.sha256((base/'ground_shootout.gd').read_bytes()).hexdigest()
 shutil.copy2(base/'ground_shootout.gd',case/'ground_executed.gd')
identity['fixture_parent_sha256']=hashlib.sha256((base/'profile_b90_shootout.gd').read_bytes()).hexdigest()
shutil.copy2(base/'profile_b90_shootout.gd',case/'fixture_parent_executed.gd')
identity['fixture_sha256']=hashlib.sha256((base/'profile_b91_party.gd').read_bytes()).hexdigest()
shutil.copy2(base/'profile_b91_party.gd',case/'profile_executed.gd')
(case/'identity.json').write_text(json.dumps(identity,indent=2))
seed=subprocess.run(['python3',str(installed/'Steam/seed_pipelines.py'),'--game-dir',str(installed),'--renderer','forward_plus'],env=env,capture_output=True,text=True,timeout=8)
(case/'seed.log').write_text(seed.stdout+seed.stderr)
def prop(display,*argv):return subprocess.run(['xprop',*argv],env=dict(env,DISPLAY=display),capture_output=True,text=True,check=True).stdout
appid='GAMESCOPECTRL_BASELAYER_APPID';windowprop='GAMESCOPECTRL_BASELAYER_WINDOW'
old_apps=prop(':0','-root',appid).split('=',1)[1].strip();old_window=prop(':0','-root',windowprop).split('=',1)[1].strip()
cmd=[str(binary),'--main-pack',str(pack),'--script',str(base/'profile_b91_party.gd'),'--display-driver','x11','--resolution','1280x800','--fullscreen','--max-fps','60','--rendering-method','forward_plus' if args.quality=='Ultra' else 'mobile','--audio-driver','Dummy','--','--perf','--steam-deck','--no-opening','--gpu-profile','--quality='+args.quality,'--resolution-choice='+args.resolution,'--kind='+args.kind,'--course='+args.course,'--second='+args.second,'--out='+str(case)]
cmd[1:1]=['--render-thread',args.render_thread]
cmd += ['--views='+str(args.views),'--diagnostic='+args.diagnostic,'--camera='+args.camera,'--windows='+str(args.windows)]
if args.no_items:cmd.append('--no-items')
if args.hud_ablation:cmd.append('--hud-ablation')
if args.stream_ablation:cmd.append('--stream-ablation')
if args.split_matrix:cmd.append('--split-matrix')
(case/'command.json').write_text(json.dumps(cmd,indent=2));process=None;result=-1
try:
 with (case/'stdout.log').open('w') as log:
  process=subprocess.Popen(cmd,cwd=base,env=env,stdout=log,stderr=subprocess.STDOUT)
  window=None
  for attempt in range(200):
   tree=subprocess.check_output(['xwininfo','-root','-tree'],env=env,text=True)
   for xid in re.findall(r'^\s+(0x[0-9a-f]+) ',tree,re.M):
    if prop(':1','-id',xid,'_NET_WM_PID').strip().endswith('= '+str(process.pid)):window=xid;break
   if window:break
   assert process.poll() is None,'Exited before window creation';time.sleep(.1)
  assert window,'No owned benchmark window'
  prop(':1','-id',window,'-f','STEAM_GAME','32c','-set','STEAM_GAME','3952275896')
  if not args.steam_managed:
   ids=[v.strip() for v in old_apps.split(',') if v.strip()!='3952275896'];ids.insert(0,'3952275896')
   prop(':0','-root','-f',appid,'32c','-set',appid,', '.join(ids));prop(':0','-root','-f',windowprop,'32c','-set',windowprop,str(int(window,16)))
  focused=''
  for attempt in range(100):
   focused=prop(':0','-root','GAMESCOPE_FOCUSED_APP')
   if focused.strip().endswith('= 3952275896'):break
   time.sleep(.1)
  (case/'focus.txt').write_text(focused+prop(':0','-root','GAMESCOPE_FOCUSABLE_APPS','GAMESCOPE_FOCUSED_WINDOW')+prop(':1','-id',window,'STEAM_GAME','_NET_WM_PID'));assert focused.strip().endswith('= 3952275896'),focused
  (case/'focus-ready').touch();print('B91_DECK_STARTED',args.label,'pid',process.pid,flush=True)
  deadline=time.monotonic()+600;next_hardware=0.0
  while process.poll() is None and time.monotonic()<deadline:
   if time.monotonic()>=next_hardware:hardware.append(hardware_sample());next_hardware=time.monotonic()+5
   time.sleep(.25)
  if process.poll() is None:raise subprocess.TimeoutExpired(cmd,600)
  result=process.returncode
  runtime_log=(case/'stdout.log').read_text(errors='replace')
  live_log=runtime_log.split('B91_PROFILE_COMPLETE',1)[0]
  engine_errors=[line for line in live_log.splitlines() if 'ERROR:' in line and not line.startswith('ERROR: ld.so:')]
  (case/'teardown-diagnostics.json').write_text(json.dumps([line for line in runtime_log[len(live_log):].splitlines() if 'ERROR:' in line],indent=2))
  assert 'SCRIPT ERROR' not in runtime_log and not engine_errors,'Runtime error invalidates measurement: '+str(engine_errors[:5])
  report=json.loads((case/'report.json').read_text())
  assert report.get('completed') and not report.get('failure'),report.get('failure','Incomplete runtime report')
finally:
 if process is not None and process.poll() is None:
  process.terminate()
  try:process.wait(timeout=8)
  except subprocess.TimeoutExpired:process.kill();process.wait()
 if not args.steam_managed:prop(':0','-root','-f',appid,'32c','-set',appid,old_apps);prop(':0','-root','-f',windowprop,'32c','-set',windowprop,old_window)
 after=guard();(case/'player-after.json').write_text(json.dumps(after,indent=2));assert after==before,'Real player JSON changed'
 protected_after=protected_snapshot();(case/'protected-after.json').write_text(json.dumps(protected_after,indent=2));assert protected_after==protected_before,'Protected player/Steam/launcher data changed'
 (case/'hardware-samples.json').write_text(json.dumps(hardware,indent=2))
 (case/'exit.json').write_text(json.dumps({'exit':result,'player_json_unchanged':after==before}))
print('B91_DECK_EXIT',args.label,result,flush=True)
raise SystemExit(result)
