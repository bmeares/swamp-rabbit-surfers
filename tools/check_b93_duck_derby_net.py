#!/usr/bin/env python3
"""Complete the actual b93 Duck Derby toss, owner-driven race, finish order and victory split over ENet."""
import os
from pathlib import Path
import shutil
import socket
import subprocess
import tempfile

ROOT=Path(__file__).resolve().parents[1]
OUT=ROOT/'build/checks/b93-duck-derby-net'
OUT.mkdir(parents=True,exist_ok=True)
with socket.socket(socket.AF_INET,socket.SOCK_DGRAM) as probe:
    probe.bind(('127.0.0.1',0));port=probe.getsockname()[1]
with tempfile.TemporaryDirectory(prefix='srs-b93-duck-derby-net-') as temporary:
    processes=[];streams=[]
    try:
        for role in ('host','guest'):
            stream=(OUT/(role+'.log')).open('w');streams.append(stream)
            env=dict(os.environ,XDG_DATA_HOME=str(Path(temporary)/role))
            for key in ('TMUX','TMUX_PANE','SRS_ALLOW_DATA_WRITE'): env.pop(key,None)
            command=[os.environ.get('GODOT',shutil.which('godot') or str(Path.home()/'.local/bin/godot')),'--headless','--path',str(ROOT/'game'),'-s','res://../tools/check_b93_duck_derby_net.gd','--','--role='+role,'--work='+temporary,'--port='+str(port)]
            processes.append(subprocess.Popen(command,cwd=ROOT,env=env,stdout=stream,stderr=subprocess.STDOUT))
        codes=[process.wait(timeout=200) for process in processes]
        for stream in streams: stream.close()
        for role in ('host','guest'):
            log=(OUT/(role+'.log')).read_text()
            print('\n'.join(line for line in log.splitlines() if line.startswith('DUCK_NET93')))
            assert 'ERROR:' not in log and ' FAIL ' not in log,role
        assert codes==[0,0],codes
        print('DUCK93_TRANSPORT PASS',codes)
    finally:
        for process in processes:
            if process.poll() is None: process.terminate()
        for process in processes:
            try: process.wait(timeout=5)
            except subprocess.TimeoutExpired: process.kill();process.wait()
        for stream in streams: stream.close()
