#!/usr/bin/env python3
"""Run the Greenville Cup racing-series production RPCs over isolated ENet peers (Bounce Blasters half removed in b93)."""
import os
from pathlib import Path
import shutil
import socket
import subprocess
import tempfile

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / 'build/b85-qa/network'
OUT.mkdir(parents=True, exist_ok=True)
with socket.socket(socket.AF_INET, socket.SOCK_DGRAM) as probe:
    probe.bind(('127.0.0.1', 0))
    port = probe.getsockname()[1]
with tempfile.TemporaryDirectory(prefix='srs-b85-party-net-') as temporary:
    processes, streams = [], []
    try:
        for role in ('host', 'guest'):
            stream = (OUT / (role + '.log')).open('w')
            streams.append(stream)
            env = dict(os.environ, XDG_DATA_HOME=str(Path(temporary) / role / 'data'),
                       XDG_CACHE_HOME=str(Path(temporary) / role / 'cache'))
            for key in ('TMUX', 'TMUX_PANE', 'SRS_ALLOW_DATA_WRITE'):
                env.pop(key, None)
            command = [os.environ.get('GODOT', shutil.which('godot') or str(Path.home() / '.local/bin/godot')),
                       '--headless', '--audio-driver', 'Dummy', '--path', str(ROOT / 'game'),
                       '-s', 'res://../tools/check_b85_party_net.gd', '--', '--role=' + role,
                       '--work=' + temporary, '--port=' + str(port)]
            processes.append(subprocess.Popen(command, cwd=ROOT, env=env, stdout=stream,
                                              stderr=subprocess.STDOUT))
        codes = [process.wait(timeout=110) for process in processes]
        for stream in streams:
            stream.close()
        for role in ('host', 'guest'):
            log = (OUT / (role + '.log')).read_text()
            print('\n'.join(line for line in log.splitlines() if line.startswith('PARTY_NET85')))
            assert 'ERROR:' not in log and ' FAIL ' not in log, role
        assert codes == [0, 0], codes
        print('PARTY85_TRANSPORT PASS', codes)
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
