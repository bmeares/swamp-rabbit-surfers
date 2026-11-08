#!/usr/bin/env python3
"""Two headless ENet peers verify local goal footage, with isolated profiles."""
import argparse
import hashlib
import json
import os
from pathlib import Path
import shutil
import socket
import subprocess
import tempfile

ROOT = Path(__file__).resolve().parents[1]
SOURCES = (
    "game/party/moments.gd", "game/party/moment_replay.gd",
    "game/party/team_games.gd", "game/party/competition.gd",
    "tools/check_b89_goal_replay.gd", "tools/check_b89_goal_replay.py",
)


def hashes():
    return {path: hashlib.sha256((ROOT / path).read_bytes()).hexdigest() for path in SOURCES}


def run(output: Path) -> bool:
    output.mkdir(parents=True, exist_ok=True)
    source_before = hashes()
    with socket.socket(socket.AF_INET, socket.SOCK_DGRAM) as probe:
        probe.bind(("127.0.0.1", 0))
        port = probe.getsockname()[1]
    with tempfile.TemporaryDirectory(prefix="srs-b89-goal-replay-") as temporary:
        processes, streams = [], []
        roles = ("host", "guest")
        try:
            for role in roles:
                stream = (output / (role + ".log")).open("w")
                streams.append(stream)
                env = dict(os.environ)
                for area in ("DATA", "CACHE", "CONFIG"):
                    env["XDG_" + area + "_HOME"] = str(Path(temporary) / role / area.lower())
                for key in ("TMUX", "TMUX_PANE", "SRS_ALLOW_DATA_WRITE"):
                    env.pop(key, None)
                command = [os.environ.get("GODOT", shutil.which("godot") or str(Path.home() / ".local/bin/godot")),
                           "--headless", "--audio-driver", "Dummy", "--path", str(ROOT / "game"),
                           "-s", "res://../tools/check_b89_goal_replay.gd", "--", "--role=" + role,
                           "--work=" + temporary, "--port=" + str(port)]
                processes.append(subprocess.Popen(command, cwd=ROOT, env=env, stdout=stream,
                                                  stderr=subprocess.STDOUT))
            codes = [process.wait(timeout=120) for process in processes]
            for stream in streams:
                stream.close()
            results = {}
            clean = codes == [0, 0]
            for role in roles:
                log = (output / (role + ".log")).read_text()
                for line in log.splitlines():
                    if line.startswith("GOAL_REPLAY89") or "ERROR:" in line:
                        print(line)
                clean &= "ERROR:" not in log and " FAIL " not in log and "GOAL_REPLAY89_RESULT" in log
                report = Path(temporary) / (role + ".json")
                results[role] = json.loads(report.read_text()) if report.exists() else {"incomplete": True}
            source_after = hashes()
            clean &= source_before == source_after
            summary = dict(passed=clean, transport="actual loopback ENet", renderer="headless",
                           audio="Dummy", isolated_xdg=True, exit_codes=codes,
                           source_sha256=source_before, source_unchanged=source_before == source_after,
                           peers=results, limits=["Deterministic ball positioning exercises the real goal detector; this does not prove player shot accuracy.",
                                                "Headless checks do not establish visual quality, controller hardware behavior, audio comfort, or human enjoyment."])
            (output / "review.json").write_text(json.dumps(summary, indent=2) + "\n")
            print("GOAL_REPLAY89_TRANSPORT", "PASS" if clean else "FAIL", codes, str(output))
            return clean
        finally:
            for process in processes:
                if process.poll() is None:
                    process.terminate()
            for process in processes:
                try:
                    process.wait(timeout=5)
                except subprocess.TimeoutExpired:
                    process.kill()
                    process.wait()
            for stream in streams:
                stream.close()


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("--out", type=Path, default=ROOT / "build/b89/goal-replay")
    args = parser.parse_args()
    raise SystemExit(0 if run(args.out) else 1)
