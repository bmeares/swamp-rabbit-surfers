#!/usr/bin/env python3
"""Two isolated Godot processes exercise the real StoryCoop ENet RPC contract."""
import os
from pathlib import Path
import shutil
import socket
import subprocess
import tempfile
import time

root = Path(__file__).resolve().parents[1]
out = root / "build" / "story-coop-qa"
out.mkdir(parents=True, exist_ok=True)
godot = os.environ.get("GODOT", shutil.which("godot") or str(Path.home()/".local/bin/godot"))
with socket.socket(socket.AF_INET, socket.SOCK_DGRAM) as sock:
    sock.bind(("127.0.0.1", 0))
    port = sock.getsockname()[1]
processes = []
temporary = []
try:
    for role in ("host", "client"):
        directory = tempfile.TemporaryDirectory(prefix=f"srs-story-{role}-")
        temporary.append(directory)
        env = dict(os.environ, XDG_DATA_HOME=directory.name)
        env.pop("SRS_ALLOW_DATA_WRITE", None)
        handle = (out / f"{role}.log").open("w")
        command = [godot,"--headless","--path",str(root/"game"),"-s","res://../tools/check_story_coop_transport.gd","--",f"--role={role}",f"--port={port}"]
        process = subprocess.Popen(command, cwd=root, env=env, stdout=handle, stderr=subprocess.STDOUT)
        processes.append((role, process, handle))
        if role == "host":
            deadline = time.monotonic()+8
            while time.monotonic()<deadline and "STORY_COOP_HOST_READY" not in (out/"host.log").read_text():
                if process.poll() is not None:
                    raise RuntimeError("host exited before listening")
                time.sleep(.05)
    failed = False
    for role, process, handle in processes:
        code = process.wait(timeout=45)
        handle.close()
        log = (out/f"{role}.log").read_text()
        print(log)
        failed |= code != 0 or " FAIL " in log or "SCRIPT ERROR" in log
    raise SystemExit(1 if failed else 0)
finally:
    for _, process, handle in processes:
        if process.poll() is None:
            process.terminate()
            try:
                process.wait(timeout=3)
            except subprocess.TimeoutExpired:
                process.kill()
                process.wait()
        if not handle.closed:
            handle.close()
    for directory in temporary:
        directory.cleanup()
