#!/usr/bin/env python3
"""Real host and guest lobby test on a temporary relay; no player userdata touched."""
import os, pathlib, socket, subprocess, tempfile, time
root=pathlib.Path(__file__).resolve().parents[1]
with socket.socket() as sock:
 sock.bind(('127.0.0.1',0)); port=sock.getsockname()[1]
out=root/'build/checks/lobby-online';out.mkdir(parents=True,exist_ok=True)
processes=[]
try:
 with (out/'relay.log').open('w') as log:
  relay=subprocess.Popen(['python3','server/relay/relay.py','--port',str(port)],cwd=root,stdout=log,stderr=subprocess.STDOUT)
 processes.append(relay)
 time.sleep(0.5)
 with tempfile.TemporaryDirectory(prefix='srs-lobby-') as folder:
  peers=[]
  for role in ['host','guest']:
   data=pathlib.Path(folder)/role; data.mkdir()
   env=dict(os.environ,XDG_DATA_HOME=str(data),SRS_RELAY_URL=f'ws://127.0.0.1:{port}/')
   with (out/f'{role}.log').open('w') as log:
    peer=subprocess.Popen(['godot','--headless','--path','game','-s','res://../tools/check_party_lobby_online.gd','--',f'--role={role}',f'--dir={folder}','--no-opening'],cwd=root,env=env,stdout=log,stderr=subprocess.STDOUT)
   peers.append(peer);processes.append(peer)
  for peer in peers:
   assert peer.wait(timeout=300)==0, f'Peer failed: {out}'
 for role in ['host','guest']:
  log=(out/f'{role}.log').read_text()
  print('\n'.join(line for line in log.splitlines() if line.startswith('LOBBY_ONLINE')))
  assert 'SCRIPT ERROR' not in log and 'DONE bad=0' in log, str(out/f'{role}.log')
 print('LOBBY_ONLINE PASS')
finally:
 for process in processes:
  if process.poll() is None: process.terminate()
 for process in processes:
  try: process.wait(timeout=5)
  except subprocess.TimeoutExpired: process.kill();process.wait()
