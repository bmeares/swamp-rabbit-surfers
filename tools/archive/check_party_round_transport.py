#!/usr/bin/env python3
# ARCHIVED b93: runner of check_party_round_transport.gd (hot_potato / cart_race Moon venue handoff); see check_b93_party_net.py, check_party_lobby_online.py
"""Run central Party RPC actions against actual physics games over real ENet."""
import os
from pathlib import Path
import shutil
import socket
import subprocess
import tempfile

root=Path(__file__).resolve().parents[1]
out=root/'build/b79-qa/round-transport'
out.mkdir(parents=True,exist_ok=True)
with socket.socket(socket.AF_INET,socket.SOCK_DGRAM) as probe:
    probe.bind(('127.0.0.1',0))
    port=probe.getsockname()[1]
with tempfile.TemporaryDirectory(prefix='srs-round-net-') as temporary:
    processes=[]
    streams=[]
    try:
        for role in ('host','guest'):
            stream=(out/(role+'.log')).open('w');streams.append(stream)
            env=dict(os.environ,XDG_DATA_HOME=str(Path(temporary)/role))
            env.pop('SRS_ALLOW_DATA_WRITE',None)
            command=[os.environ.get('GODOT',shutil.which('godot') or str(Path.home()/'.local/bin/godot')),'--headless','--path',str(root/'game'),'-s','res://../tools/check_party_round_transport.gd','--','--role='+role,'--work='+temporary,'--port='+str(port)]
            processes.append(subprocess.Popen(command,cwd=root,env=env,stdout=stream,stderr=subprocess.STDOUT))
        codes=[process.wait(timeout=65) for process in processes]
        for stream in streams: stream.close()
        failed=codes!=[0,0]
        for role in ('host','guest'):
            log=(out/(role+'.log')).read_text()
            print(log)
            failed|='SCRIPT ERROR' in log or ' FAIL ' in log
        raise SystemExit(1 if failed else 0)
    finally:
        for process in processes:
            if process.poll() is None: process.terminate()
        for process in processes:
            try: process.wait(timeout=3)
            except subprocess.TimeoutExpired: process.kill();process.wait()
        for stream in streams: stream.close()
