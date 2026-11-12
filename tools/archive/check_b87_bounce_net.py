#!/usr/bin/env python3
# ARCHIVED b93: Bounce Bump has no blaster since b88 (Use = Return; darts, balloons and AIR TAG scoring removed); see check_b88_competition_net.py --suite=bounce (check_b88_bounce_net.gd), check_b91_bounce_net.py
"""Run Bounce aim/feedback production RPCs over isolated ENet peers."""
import os
from pathlib import Path
import shutil
import socket
import subprocess
import tempfile

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / 'build/b87-qa/bounce-network'
OUT.mkdir(parents=True, exist_ok=True)
with socket.socket(socket.AF_INET, socket.SOCK_DGRAM) as probe:
    probe.bind(('127.0.0.1', 0))
    port = probe.getsockname()[1]
with tempfile.TemporaryDirectory(prefix='srs-b87-bounce-net-') as temporary:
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
                       '-s', 'res://../tools/check_b87_bounce_net.gd', '--', '--role=' + role,
                       '--work=' + temporary, '--port=' + str(port)]
            processes.append(subprocess.Popen(command, cwd=ROOT, env=env, stdout=stream,
                                              stderr=subprocess.STDOUT))
        codes = [process.wait(timeout=180) for process in processes]
        for stream in streams:
            stream.close()
        for role in ('host', 'guest'):
            log = (OUT / (role + '.log')).read_text()
            print('\n'.join(line for line in log.splitlines() if line.startswith('BOUNCE87_NET')))
            assert 'ERROR:' not in log and ' FAIL ' not in log, role
        assert codes == [0, 0], codes
        print('BOUNCE87_TRANSPORT PASS', codes)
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
