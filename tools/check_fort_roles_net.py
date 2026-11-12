#!/usr/bin/env python3
"""b93 Fort Fight over real ENet: host + guest Godot processes, isolated data dirs.
Usage: python3 tools/check_fort_roles_net.py [script.gd PREFIX]   (logs in build/b93/fort-fight/network/)
Defaults to check_fort_roles_net.gd; also runs the older two-peer fort checks, e.g.
  python3 tools/check_fort_roles_net.py check_fort_fight_net.gd FORT_NET"""
import os
from pathlib import Path
import shutil
import socket
import subprocess
import sys
import tempfile

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / 'build/b93/fort-fight/network'
SCRIPT = sys.argv[1] if len(sys.argv) > 2 else 'check_fort_roles_net.gd'
PREFIX = sys.argv[2] if len(sys.argv) > 2 else 'FORT_NET93'


def main() -> int:
    OUT.mkdir(parents=True, exist_ok=True)
    with socket.socket(socket.AF_INET, socket.SOCK_DGRAM) as probe:
        probe.bind(('127.0.0.1', 0))
        port = probe.getsockname()[1]
    godot = os.environ.get('GODOT', shutil.which('godot') or str(Path.home() / '.local/bin/godot'))
    with tempfile.TemporaryDirectory(prefix='srs-b93-fort-net-') as temporary:
        processes, streams = [], []
        try:
            for role in ('host', 'guest'):
                stream = (OUT / (SCRIPT.removesuffix('.gd') + '-' + role + '.log')).open('w')
                streams.append(stream)
                env = dict(os.environ, XDG_DATA_HOME=str(Path(temporary) / role / 'data'),
                           XDG_CACHE_HOME=str(Path(temporary) / role / 'cache'))
                for key in ('TMUX', 'TMUX_PANE', 'SRS_ALLOW_DATA_WRITE'):
                    env.pop(key, None)
                command = [godot, '--headless', '--audio-driver', 'Dummy', '--path', str(ROOT / 'game'),
                           '-s', 'res://../tools/' + SCRIPT, '--', '--role=' + role,
                           '--work=' + temporary, '--port=' + str(port)]
                processes.append(subprocess.Popen(command, cwd=ROOT, env=env, stdout=stream, stderr=subprocess.STDOUT))
            codes = [process.wait(timeout=240) for process in processes]
        finally:
            for process in processes:
                if process.poll() is None:
                    process.terminate()
                    try:
                        process.wait(timeout=5)
                    except subprocess.TimeoutExpired:
                        process.kill()
            for stream in streams:
                stream.close()
    ok = codes == [0, 0]
    for role in ('host', 'guest'):
        log = (OUT / (SCRIPT.removesuffix('.gd') + '-' + role + '.log')).read_text()
        print('\n'.join(line for line in log.splitlines() if line.startswith(PREFIX)))
        if 'SCRIPT ERROR' in log or ' FAIL ' in log or '_RESULT ' not in log:
            ok = False
    print(PREFIX, SCRIPT, 'PASS' if ok else 'FAIL', codes)
    return 0 if ok else 1


if __name__ == '__main__':
    sys.exit(main())
