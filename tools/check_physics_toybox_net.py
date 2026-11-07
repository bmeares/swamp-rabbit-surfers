#!/usr/bin/env python3
"""Real two-process ENet ownership and physics toybox checks, with isolated saves."""
import os
from pathlib import Path
import shutil
import socket
import subprocess
import tempfile

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / 'build/checks/physics-toybox-net'
OUT.mkdir(parents=True, exist_ok=True)
with socket.socket(socket.AF_INET, socket.SOCK_DGRAM) as probe:
    probe.bind(('127.0.0.1', 0))
    port = probe.getsockname()[1]
with tempfile.TemporaryDirectory(prefix='srs-toybox-net-') as temporary:
    processes, streams = [], []
    try:
        for role in ('host', 'guest'):
            stream = (OUT / (role + '.log')).open('w')
            streams.append(stream)
            env = dict(os.environ, XDG_DATA_HOME=str(Path(temporary) / role))
            env.pop('TMUX', None)
            env.pop('TMUX_PANE', None)
            processes.append(subprocess.Popen([
                shutil.which('godot') or str(Path.home() / '.local/bin/godot'),
                '--headless', '--path', str(ROOT / 'game'), '--script',
                '../tools/check_physics_toybox_net.gd', '--', '--role=' + role,
                '--work=' + temporary, '--port=' + str(port),
            ], cwd=ROOT, env=env, stdout=stream, stderr=subprocess.STDOUT))
        codes = [process.wait(timeout=65) for process in processes]
        for stream in streams:
            stream.close()
        for role in ('host', 'guest'):
            log = (OUT / (role + '.log')).read_text()
            print('\n'.join(line for line in log.splitlines() if line.startswith('TOYBOX_NET')))
            assert 'ERROR:' not in log and 'FAIL' not in log, role
        assert codes == [0, 0], codes
        print('TOYBOX_TRANSPORT PASS', codes)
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
