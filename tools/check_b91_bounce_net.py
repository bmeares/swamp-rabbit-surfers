#!/usr/bin/env python3
"""Bounded two-peer Bounce contact and presentation regressions, private data."""
import json
import os
from pathlib import Path
import shutil
import socket
import subprocess
import tempfile

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / 'build/b91/bounce/network'
OUT.mkdir(parents=True, exist_ok=True)
results = []
for script in ('check_b88_bounce_net.gd', 'check_b91_bounce_net.gd'):
    with socket.socket(socket.AF_INET, socket.SOCK_DGRAM) as probe:
        probe.bind(('127.0.0.1', 0))
        port = probe.getsockname()[1]
    processes, streams = [], []
    with tempfile.TemporaryDirectory(prefix='srs-b91-bounce-net-') as temporary:
        try:
            for role in ('host', 'guest'):
                log = OUT / (Path(script).stem + '-' + role + '.log')
                stream = log.open('w')
                streams.append(stream)
                env = dict(os.environ, XDG_DATA_HOME=str(Path(temporary) / role / 'data'),
                           XDG_CACHE_HOME=str(Path(temporary) / role / 'cache'))
                for key in ('TMUX', 'TMUX_PANE', 'SRS_ALLOW_DATA_WRITE'):
                    env.pop(key, None)
                command = [os.environ.get('GODOT', shutil.which('godot') or str(Path.home() / '.local/bin/godot')),
                           '--headless', '--audio-driver', 'Dummy', '--path', str(ROOT / 'game'),
                           '-s', 'res://../tools/' + script, '--', '--role=' + role,
                           '--work=' + temporary, '--port=' + str(port)]
                processes.append(subprocess.Popen(command, cwd=ROOT, env=env, stdout=stream, stderr=subprocess.STDOUT))
            codes = [process.wait(timeout=75) for process in processes]
            for stream in streams:
                stream.close()
            for role in ('host', 'guest'):
                log = (OUT / (Path(script).stem + '-' + role + '.log')).read_text()
                print('\n'.join(line for line in log.splitlines() if 'BOUNCE' in line and (' FAIL ' in line or '_RESULT' in line)))
                assert 'ERROR:' not in log and ' FAIL ' not in log, (script, role)
            assert codes == [0, 0], (script, codes)
            results.append({'script': script, 'exit_codes': codes, 'pass': True})
        finally:
            for process in processes:
                if process.poll() is None:
                    process.terminate()
            for process in processes:
                try:
                    process.wait(timeout=5)
                except subprocess.TimeoutExpired:
                    process.kill()
                    process.wait()
            for stream in streams:
                stream.close()
(OUT / 'result.json').write_text(json.dumps({'cases': results, 'pass': True}, indent=2))
print('BOUNCE91_TRANSPORT PASS')
