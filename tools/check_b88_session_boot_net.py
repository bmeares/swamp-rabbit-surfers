#!/usr/bin/env python3
"""Two real city sessions verify lazy Party/Story boot through Net's ENet auth."""
import os
from pathlib import Path
import shutil
import socket
import subprocess
import tempfile

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / "build/b88/performance/session-net"
OUT.mkdir(parents=True, exist_ok=True)
with socket.socket(socket.AF_INET, socket.SOCK_DGRAM) as probe:
    probe.bind(("127.0.0.1", 0))
    port = probe.getsockname()[1]
with tempfile.TemporaryDirectory(prefix="srs-b88-session-net-") as temporary:
    processes, streams = [], []
    try:
        for role in ("host", "guest"):
            stream = (OUT / (role + ".log")).open("w")
            streams.append(stream)
            env = dict(os.environ, XDG_DATA_HOME=str(Path(temporary) / role))
            for key in ("TMUX", "TMUX_PANE", "SRS_ALLOW_DATA_WRITE"):
                env.pop(key, None)
            command = [os.environ.get("GODOT", shutil.which("godot") or "godot"),
                       "--headless", "--audio-driver", "Dummy", "--path", str(ROOT / "game"),
                       "-s", "res://../tools/check_b88_session_boot_net.gd", "--", "--build-cache",
                       "--role=" + role, "--work=" + temporary, "--port=" + str(port)]
            processes.append(subprocess.Popen(command, cwd=ROOT, env=env, stdout=stream,
                                              stderr=subprocess.STDOUT))
        codes = [process.wait(timeout=240) for process in processes]
        for stream in streams:
            stream.close()
        for role in ("host", "guest"):
            log = (OUT / (role + ".log")).read_text()
            print("\n".join(line for line in log.splitlines() if line.startswith("B88_SESSION_NET")))
            # Dummy renderer teardown reports allocations after a full city exit.
            # Any runtime error before the result, or any script error, fails.
            runtime = log.split("B88_SESSION_NET_RESULT", 1)[0]
            assert "ERROR:" not in runtime and "SCRIPT ERROR" not in log and " FAIL " not in log, role
            assert "B88_SESSION_NET_RESULT" in log, (role, "missing result")
        assert codes == [0, 0], codes
        print("B88_SESSION_NET_TRANSPORT PASS", codes)
    finally:
        for process in processes:
            if process.poll() is None:
                process.terminate()
        for process in processes:
            try:
                process.wait(timeout=5)
            except subprocess.TimeoutExpired:
                process.kill(); process.wait()
        for stream in streams:
            stream.close()
