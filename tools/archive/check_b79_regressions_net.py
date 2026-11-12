#!/usr/bin/env python3
# ARCHIVED b93: archived with its peer; see check_b93_party_net.py
"""Real ENet bumper action/replication and flight-boundary regression; isolated saves."""
import os
from pathlib import Path
import shutil
import socket
import subprocess
import tempfile

ROOT=Path(__file__).resolve().parents[1]
OUT=ROOT/'build/b79-qa/regressions-net'
OUT.mkdir(parents=True,exist_ok=True)
with socket.socket(socket.AF_INET,socket.SOCK_DGRAM) as probe:
    probe.bind(('127.0.0.1',0))
    port=probe.getsockname()[1]
with tempfile.TemporaryDirectory(prefix='srs-b79-regression-net-') as temporary:
    processes=[]
    streams=[]
    try:
        for role in ('host','guest'):
            stream=(OUT/(role+'.log')).open('w')
            streams.append(stream)
            env=dict(os.environ,XDG_DATA_HOME=str(Path(temporary)/role))
            processes.append(subprocess.Popen([shutil.which('godot') or str(Path.home()/'.local/bin/godot'),'--headless','--path',str(ROOT/'game'),'--script','../tools/check_b79_regressions_net.gd','--','--role='+role,'--work='+temporary,'--port='+str(port)],cwd=ROOT,env=env,stdout=stream,stderr=subprocess.STDOUT))
        codes=[process.wait(timeout=70) for process in processes]
        for stream in streams: stream.close()
        for role in ('host','guest'):
            text=(OUT/(role+'.log')).read_text()
            print('\n'.join(line for line in text.splitlines() if line.startswith(('PASS ','FAIL ','B79_REGRESSION_NET'))))
            assert 'SCRIPT ERROR' not in text and 'FAIL' not in text,role
        assert codes==[0,0],codes
        print('B79_REGRESSIONS_TRANSPORT PASS',codes)
    finally:
        for process in processes:
            if process.poll() is None: process.terminate()
        for process in processes:
            try: process.wait(timeout=5)
            except subprocess.TimeoutExpired: process.kill();process.wait()
        for stream in streams: stream.close()
