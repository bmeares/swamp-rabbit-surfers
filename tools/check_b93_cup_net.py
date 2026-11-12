#!/usr/bin/env python3
"""b93 review A1: a guest at 38 m/s through a 250 ms late-sample burst and a 250 ms host frame, over ENet.

SRS_GAME_DIR=<other tree>/game runs the same check against another checkout (the pre-fix baseline)."""
import os
from pathlib import Path
import shutil
import socket
import subprocess
import sys
import tempfile

ROOT=Path(__file__).resolve().parents[1]
GAME=Path(os.environ.get('SRS_GAME_DIR',ROOT/'game')).resolve()
OUT=ROOT/'build/checks/b93-cup-net'
OUT.mkdir(parents=True,exist_ok=True)
with socket.socket(socket.AF_INET,socket.SOCK_DGRAM) as probe:
    probe.bind(('127.0.0.1',0));port=probe.getsockname()[1]
with tempfile.TemporaryDirectory(prefix='srs-b93-cup-net-') as temporary:
    processes=[];streams=[]
    try:
        for role in ('host','guest'):
            stream=(OUT/(role+'.log')).open('w');streams.append(stream)
            env=dict(os.environ,XDG_DATA_HOME=str(Path(temporary)/role))
            for key in ('TMUX','TMUX_PANE','SRS_ALLOW_DATA_WRITE'): env.pop(key,None)
            command=[os.environ.get('GODOT',shutil.which('godot') or str(Path.home()/'.local/bin/godot')),'--headless','--audio-driver','Dummy','--path',str(GAME),'-s',str(ROOT/'tools/check_b93_cup_net.gd'),'--','--role='+role,'--work='+temporary,'--port='+str(port)]+sys.argv[1:]
            processes.append(subprocess.Popen(command,cwd=GAME.parent,env=env,stdout=stream,stderr=subprocess.STDOUT))
        codes=[process.wait(timeout=160) for process in processes]
        for stream in streams: stream.close()
        bad=False
        for role in ('host','guest'):
            log=(OUT/(role+'.log')).read_text()
            print('\n'.join(line for line in log.splitlines() if line.startswith('CUP93_NET')))
            bad=bad or 'ERROR:' in log or ' FAIL ' in log
        assert not bad and codes==[0,0],codes
        print('CUP93_TRANSPORT PASS',codes)
    finally:
        for process in processes:
            if process.poll() is None: process.terminate()
        for process in processes:
            try: process.wait(timeout=5)
            except subprocess.TimeoutExpired: process.kill();process.wait()
        for stream in streams: stream.close()
