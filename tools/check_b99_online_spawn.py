#!/usr/bin/env python3
"""Real two-process ENet check of authoritative Story join placement."""
import os
from pathlib import Path
import shutil
import socket
import subprocess
import tempfile
import time
root=Path(__file__).resolve().parents[1]
out=root/'build/b99/online-spawn'
out.mkdir(parents=True,exist_ok=True)
with socket.socket(socket.AF_INET,socket.SOCK_DGRAM) as sock:
    sock.bind(('127.0.0.1',0));port=sock.getsockname()[1]
processes=[]
with tempfile.TemporaryDirectory(prefix='srs-b99-online-') as work:
    try:
        for role in ('host','client'):
            data=Path(work)/role;data.mkdir()
            env=dict(os.environ,XDG_DATA_HOME=str(data));env.pop('SRS_ALLOW_DATA_WRITE',None)
            env.pop('TMUX',None);env.pop('TMUX_PANE',None)
            handle=(out/f'{role}.log').open('w')
            command=[os.environ.get('GODOT',shutil.which('godot')),'--headless','--path',str(root/'game'),'-s','res://../tools/check_b99_online_spawn.gd','--',f'--role={role}',f'--work={work}',f'--port={port}']
            process=subprocess.Popen(command,cwd=root,env=env,stdout=handle,stderr=subprocess.STDOUT)
            processes.append((role,process,handle))
            if role=='host':
                end=time.monotonic()+45  # a busy computer needs 10-20 s to start the host
                while time.monotonic()<end and not (Path(work)/'host-ready').exists():
                    if process.poll() is not None:raise RuntimeError('host exited before listening')
                    time.sleep(.05)
                assert (Path(work)/'host-ready').exists(),'host failed to listen'
        failed=False
        for role,process,handle in processes:
            code=process.wait(timeout=60);handle.close()
            log=(out/f'{role}.log').read_text()
            print(log)
            failed |= code!=0 or ' FAIL ' in log or 'SCRIPT ERROR' in log or 'ERROR:' in log
        raise SystemExit(1 if failed else 0)
    finally:
        for _,process,handle in processes:
            if process.poll() is None:
                process.terminate()
                try:process.wait(timeout=3)
                except subprocess.TimeoutExpired:process.kill();process.wait()
            if not handle.closed:handle.close()
