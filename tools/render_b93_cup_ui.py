#!/usr/bin/env python3
"""Software-rendered Cup UI captures (b93). Usage:
  python3 tools/render_b93_cup_ui.py <driver.gd> <out dir> [--display=:193] [--resolution=1280x800] [-- extra godot user args]
Starts the extracted Xvfb from build/b91/test-display (read-only bind) on an isolated display and a /tmp
XDG_DATA_HOME, runs Godot's Compatibility renderer under Mesa llvmpipe. UI/model evidence only, never FPS evidence."""
from pathlib import Path
import os, subprocess, time, json, signal, sys, tempfile
root = Path(__file__).resolve().parent.parent
args = sys.argv[1:]
extra = []
if '--' in args:
    i = args.index('--'); extra = args[i+1:]; args = args[:i]
display = ':193'; resolution = '1280x800'
pos = []
for a in args:
    if a.startswith('--display='): display = a.split('=', 1)[1]
    elif a.startswith('--resolution='): resolution = a.split('=', 1)[1]
    else: pos.append(a)
driver, out = pos[0], Path(pos[1]).resolve()
out.mkdir(parents=True, exist_ok=True)
xroot = root/'build/b91/test-display/root'
data = tempfile.mkdtemp(prefix='srs-b93-cupui-', dir='/tmp')
env = dict(os.environ, LD_LIBRARY_PATH=str(xroot/'usr/lib64'), DISPLAY=display, XDG_DATA_HOME=data,
           XDG_CACHE_HOME=data+'-cache', LIBGL_ALWAYS_SOFTWARE='1')
for k in ('TMUX', 'TMUX_PANE'): env.pop(k, None)
server = game = None
code = None
try:
    server = subprocess.Popen(['bwrap', '--bind', '/', '/', '--ro-bind', str(xroot/'usr/bin'), '/usr/bin', str(xroot/'usr/bin/Xvfb'),
                               display, '-screen', '0', '1920x1080x24', '-nolisten', 'tcp', '-ac'], start_new_session=True, env=env,
                              stdout=open(out/'display.log', 'w'), stderr=subprocess.STDOUT)
    time.sleep(1.2)
    assert server.poll() is None, 'Virtual display failed'
    cmd = ['godot', '--path', 'game', '--display-driver', 'x11', '--rendering-method', 'gl_compatibility', '--audio-driver', 'Dummy',
           '--windowed', '--resolution', resolution, '--max-fps', '30', '-s', 'res://../tools/'+Path(driver).name, '--', '--out='+str(out)] + extra
    game = subprocess.Popen(cmd, cwd=root, env=env, stdout=open(out/'render.log', 'w'), stderr=subprocess.STDOUT)
    code = game.wait(timeout=int(os.environ.get('B93_TIMEOUT', '900')))
    (out/'execution.json').write_text(json.dumps({'exit_code': code, 'command': cmd, 'renderer': 'Mesa llvmpipe software; UI/model visualization only, not hardware performance evidence'}, indent=2))
    print('visual complete', code, out, flush=True)
finally:
    if server is not None:
        try: os.killpg(server.pid, signal.SIGTERM)
        except ProcessLookupError: pass
    for p in (game, server):
        if p is not None and p.poll() is None:
            p.terminate()
            try: p.wait(timeout=8)
            except subprocess.TimeoutExpired: p.kill(); p.wait()
sys.exit(0 if code == 0 else 1)
