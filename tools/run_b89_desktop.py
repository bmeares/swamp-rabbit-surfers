#!/usr/bin/env python3
"""Run the controlled b89 fixture on an exclusively leased actual desktop."""
import argparse
import fcntl
import hashlib
import json
import os
from pathlib import Path
import subprocess
import time

parser = argparse.ArgumentParser()
parser.add_argument('label')
parser.add_argument('pack')
parser.add_argument('--engine', default='/tmp/srs-b88-display/godot')
parser.add_argument('--resolution', default='Auto')
parser.add_argument('--quality', default='Ultra', choices=['Ultra','High','Low'])
parser.add_argument('--views', type=int, default=4)
parser.add_argument('--diagnostic', default='none')
args = parser.parse_args()
assert args.label.replace('-', '').replace('_', '').isalnum()
base = Path.home() / 'srs-b89-review'
case = base / args.label
case.mkdir(parents=True, exist_ok=False)
lock = open('/tmp/srs-pop-gpu.lock', 'a+')
fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)

def digest(path):
    with path.open('rb') as handle:
        return hashlib.file_digest(handle, 'sha256').hexdigest()

def write(name, value):
    (case / name).write_text(json.dumps(value, indent=2) + '\n')

def player_hashes():
    real = Path.home() / '.local/share/godot/app_userdata/Swamp Rabbit Surfers'
    return {str(path.relative_to(real)): digest(path) for path in real.glob('*')
            if path.is_file() and path.suffix in ('.json', '.cfg')}

existing = []
for proc in Path('/proc').glob('[0-9]*'):
    try:
        executable = str((proc / 'exe').readlink())
        if any(word in Path(executable).name.lower() for word in ('godot', 'swamp_rabbit', 'streaming_client', 'wine64')) or '/steamapps/common/' in executable:
            existing.append({'pid': int(proc.name), 'executable': executable})
    except OSError:
        pass
write('preflight-processes.json', existing)
assert not existing, 'Leave the existing game/editor untouched'
before = player_hashes()
write('player-before.json', before)
pack = Path(args.pack).resolve()
engine = Path(args.engine)
fixture = base / 'profile_b89_party.gd'
identity = {'pack': str(pack), 'pack_sha256': digest(pack), 'engine': str(engine), 'engine_sha256': digest(engine), 'fixture_sha256': digest(fixture), 'display': ':1', 'cache_conditions': 'Fresh isolated XDG and shader cache; shipped geometry seed. Shared OS caches not flushed.'}
write('identity.json', identity)
(case / 'profile_executed.gd').write_bytes(fixture.read_bytes())
env = dict(os.environ, DISPLAY=':1', XDG_RUNTIME_DIR='/run/user/1000', XDG_DATA_HOME=str(case / 'xdg'), XDG_CONFIG_HOME=str(case / 'config'), XDG_CACHE_HOME=str(case / 'cache'), XDG_STATE_HOME=str(case / 'state'), SRS_GPU_PROFILE='1')
for key in ('TMUX', 'TMUX_PANE', 'SteamDeck', 'XAUTHORITY'):
    env.pop(key, None)
command = [str(engine), '--main-pack', str(pack), '--script', str(fixture), '--display-driver', 'x11', '--rendering-method', 'forward_plus' if args.quality == 'Ultra' else 'mobile', '--resolution', '1920x1080', '--windowed', '--max-fps', '60', '--audio-driver', 'Dummy', '--', '--perf', '--gpu-profile', '--no-opening', '--desktop', '--quality=' + args.quality, '--resolution-choice=' + args.resolution, '--views=' + str(args.views), '--diagnostic=' + args.diagnostic, '--out=' + str(case)]
write('command.json', command)
process = None
samples = []
error = None
began = time.monotonic()
try:
    with (case / 'stdout.log').open('w') as log:
        process = subprocess.Popen(command, cwd=base, env=env, stdout=log, stderr=subprocess.STDOUT)
        write('owned-processes.json', {'game': process.pid, 'started_monotonic': time.monotonic()})
        print('B89_DESKTOP_STARTED', args.label, process.pid, flush=True)
        while process.poll() is None:
            reading = subprocess.run(['nvidia-smi', '--query-gpu=utilization.gpu,memory.used,power.draw,clocks.gr,clocks.mem,temperature.gpu', '--format=csv,noheader'], capture_output=True, text=True, timeout=5)
            samples.append({'elapsed': time.monotonic() - began, 'gpu': reading.stdout})
            if time.monotonic() - began > 180:
                raise TimeoutError('Desktop fixture exceeded 180 seconds')
            try:
                process.wait(timeout=5)
            except subprocess.TimeoutExpired:
                pass
        runtime = (case / 'stdout.log').read_text(errors='replace')
        live = runtime.split('B82_PROFILE_COMPLETE', 1)[0]
        errors = [line for line in live.splitlines() if 'ERROR:' in line and not line.startswith('ERROR: ld.so:')]
        write('teardown-diagnostics.json', [line for line in runtime[len(live):].splitlines() if 'ERROR:' in line])
        assert not errors, str(errors[:10])
        report = json.loads((case / 'report.json').read_text())
        assert report.get('completed') and not report.get('failure'), report.get('failure', 'Incomplete fixture')
except BaseException as exc:
    error = repr(exc)
finally:
    if process and process.poll() is None:
        process.terminate()
        try:
            process.wait(timeout=10)
        except subprocess.TimeoutExpired:
            process.kill()
            process.wait()
    after = player_hashes()
    write('player-after.json', after)
    write('hardware-samples.json', samples)
    outcome = {'exit': process.returncode if process else None, 'error': error, 'player_data_unchanged': before == after, 'pack_unchanged': identity['pack_sha256'] == digest(pack), 'seconds': time.monotonic() - began}
    write('exit.json', outcome)
    print('B89_DESKTOP_EXIT', json.dumps(outcome), flush=True)
if error or not process or process.returncode or before != after:
    raise SystemExit(1)
