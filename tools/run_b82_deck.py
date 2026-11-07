"""Run one owned Deck benchmark with isolated userdata and a real-profile guard."""
import argparse, fcntl, hashlib, json, os, pathlib, re, shutil, subprocess, time

parser = argparse.ArgumentParser()
parser.add_argument('label')
parser.add_argument('pack')
parser.add_argument('--quality', default='Ultra')
parser.add_argument('--resolution', default='Native')
parser.add_argument('--seed-cache', action='store_true')
parser.add_argument('--seed-from', help='Previous isolated case whose world/GPU caches to reuse')
parser.add_argument('--steam-managed', action='store_true')
args = parser.parse_args()
assert args.label.replace('-', '').replace('_', '').isalnum()
base = pathlib.Path.home() / 'srs-b82-review'
case = base / args.label
assert not case.exists(), case
case.mkdir(parents=True)
lock = open('/tmp/srs-deck.lock', 'a+')
fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
for item in pathlib.Path('/proc').iterdir():
    if not item.name.isdigit():
        continue
    try:
        argv = (item / 'cmdline').read_bytes().split(b'\0')
        if argv and any(word in pathlib.Path(os.fsdecode(argv[0])).name.lower() for word in ('swamp_rabbit', 'godot')):
            raise SystemExit('A game is already running: ' + item.name)
    except (FileNotFoundError, PermissionError, ProcessLookupError):
        pass
real = pathlib.Path.home() / '.local/share/godot/app_userdata/Swamp Rabbit Surfers'
before = {p.name: hashlib.sha256(p.read_bytes()).hexdigest() for p in real.glob('*.json')}
(case / 'player-before.json').write_text(json.dumps(before, indent=2))
user = case / 'xdg/godot/app_userdata/Swamp Rabbit Surfers'
user.mkdir(parents=True)
if (real / 'settings.json').exists():
    shutil.copy2(real / 'settings.json', user / 'settings.json')
if args.seed_from:
    source_case=base/args.seed_from
    source_user=source_case/'xdg/godot/app_userdata/Swamp Rabbit Surfers'
    assert source_case.is_dir() and source_case.parent==base
    for name in ('cache','shader_cache','vulkan'):
        if (source_user/name).exists():shutil.copytree(source_user/name,user/name)
    if (source_case/'mesa-cache').exists():shutil.copytree(source_case/'mesa-cache',case/'mesa-cache')
elif args.seed_cache:
    for name in ('cache', 'shader_cache', 'vulkan'):
        if (real / name).exists():
            shutil.copytree(real / name, user / name)
env = dict(os.environ, XDG_DATA_HOME=str(case / 'xdg'), XDG_CONFIG_HOME=str(case / 'config'),
           XDG_CACHE_HOME=str(case / 'cache'), XDG_STATE_HOME=str(case / 'state'),
           XDG_RUNTIME_DIR='/run/user/1000', DISPLAY=':1',
           MESA_SHADER_CACHE_DIR=str(case / 'mesa-cache'), SRS_GPU_PROFILE='1')
env.setdefault('SteamAppId','3952275896')
env.pop('TMUX', None)
env.pop('TMUX_PANE', None)
device = {'load_before': pathlib.Path('/proc/loadavg').read_text().strip(), 'kernel': os.uname().release}
for key, pattern in [('panel', 'sys/class/drm/card*-eDP-*/dpms'), ('battery', 'sys/class/power_supply/BAT*/status'), ('charge', 'sys/class/power_supply/BAT*/capacity')]:
    device[key] = [p.read_text().strip() for p in pathlib.Path('/').glob(pattern)]
assert not device['panel'] or 'On' in device['panel'], 'Wake the Deck display before benchmarking'
(case / 'device.json').write_text(json.dumps(device, indent=2))
pack = pathlib.Path(args.pack).resolve()
(case / 'pack.json').write_text(json.dumps({'pack': str(pack), 'sha256': hashlib.sha256(pack.read_bytes()).hexdigest()}))
cmd = [str(base / 'godot'), '--main-pack', str(pack), '--script', str(base / 'profile_b82_party.gd'),
       '--resolution', '1280x800', '--fullscreen', '--max-fps', '60', '--rendering-method',
       'forward_plus' if args.quality == 'Ultra' else 'mobile', '--audio-driver', 'Dummy', '--',
       '--perf', '--steam-deck', '--no-opening', '--gpu-profile', '--quality=' + args.quality,
       '--resolution-choice=' + args.resolution, '--out=' + str(case)]
print('B82_DECK_RUN', args.label, device, flush=True)
def xprop(display, *arguments):
    return subprocess.run(['xprop', *arguments], env=dict(env, DISPLAY=display), capture_output=True, text=True, check=True).stdout
focus_property = 'GAMESCOPECTRL_BASELAYER_APPID'
old_focus = xprop(':0', '-root', focus_property)
assert '=' in old_focus, old_focus
old_ids = old_focus.split('=', 1)[1].strip()
window_property = 'GAMESCOPECTRL_BASELAYER_WINDOW'
old_window = xprop(':0', '-root', window_property).split('=', 1)[1].strip()
process = None
try:
    with (case / 'stdout.log').open('w') as log:
        process = subprocess.Popen(cmd, cwd=base, env=env, stdout=log, stderr=subprocess.STDOUT)
        window = None
        for attempt in range(100):
            tree = subprocess.check_output(['xwininfo', '-root', '-tree'], env=env, text=True)
            for xid in re.findall(r'^\s+(0x[0-9a-f]+) ', tree, re.M):
                owner = xprop(':1', '-id', xid, '_NET_WM_PID')
                if owner.strip().endswith('= ' + str(process.pid)):
                    window = xid
                    break
            if window:
                break
            assert process.poll() is None, 'Benchmark quit before window creation'
            time.sleep(.1)
        assert window, 'Could not locate the owned benchmark window'
        xprop(':1', '-id', window, '-f', 'STEAM_GAME', '32c', '-set', 'STEAM_GAME', '3952275896')
        if not args.steam_managed:
            ids = [x.strip() for x in old_ids.split(',') if x.strip() != '3952275896']
            ids.insert(0, '3952275896')
            xprop(':0', '-root', '-f', focus_property, '32c', '-set', focus_property, ', '.join(ids))
            xprop(':0', '-root', '-f', window_property, '32c', '-set', window_property, str(int(window,16)))
        focused = ''
        for attempt in range(50):
            focused = xprop(':0', '-root', 'GAMESCOPE_FOCUSED_APP')
            if focused.strip().endswith('= 3952275896'):
                break
            time.sleep(.1)
        (case/'focus-debug.txt').write_text(xprop(':0','-root',focus_property,window_property,'GAMESCOPE_FOCUSABLE_APPS','GAMESCOPE_FOCUSED_APP') + xprop(':1','-id',window,'STEAM_GAME','_NET_WM_PID') + subprocess.check_output(['xwininfo','-id',window],env=env,text=True))
        assert focused.strip().endswith('= 3952275896'), focused
        (case/'gamescope-focus.txt').write_text(focused)
        (case/'focus-ready').touch()
        result = process.wait(timeout=720)
finally:
    if process is not None and process.poll() is None:
        process.terminate()
        try:
            process.wait(timeout=8)
        except subprocess.TimeoutExpired:
            process.kill();process.wait()
    if not args.steam_managed:
        xprop(':0', '-root', '-f', focus_property, '32c', '-set', focus_property, old_ids)
        xprop(':0', '-root', '-f', window_property, '32c', '-set', window_property, old_window)
    after = {p.name: hashlib.sha256(p.read_bytes()).hexdigest() for p in real.glob('*.json')}
    (case / 'player-after.json').write_text(json.dumps(after, indent=2))
    assert before == after, 'Real player files changed'
print('B82_DECK_EXIT', result, flush=True)
raise SystemExit(result)
