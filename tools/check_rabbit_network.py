#!/usr/bin/env python3
"""Real ENet purchase/pickup/restart regression; isolated saves and UDP port."""
import json
import os
from pathlib import Path
import shutil
import socket
import subprocess
import tempfile

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / "build/b27-qa/rabbit-network"

def main():
    OUT.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(prefix="srs-rabbit-network-") as temporary:
        work = Path(temporary)
        with socket.socket(socket.AF_INET, socket.SOCK_DGRAM) as probe:
            probe.bind(("127.0.0.1", 0))
            port = probe.getsockname()[1]
        if port == 7777 or port >= 65535:
            raise RuntimeError("Unsuitable ephemeral UDP port; retry")
        godot = shutil.which("godot") or str(Path.home() / ".local/bin/godot")
        processes = []
        logs = []

        def start(role):
            userdata = work / ("host-user" if role == "host" else "client-user")
            environment = dict(os.environ, XDG_DATA_HOME=str(userdata), XDG_CONFIG_HOME=str(userdata / "config"))
            log = (OUT / f"{role}.log").open("w")
            logs.append(log)
            proc = subprocess.Popen([godot, "--headless", "--path", str(ROOT / "game"), "--script", "../tools/check_rabbit_network.gd", "--", "--build-cache", f"--role={role}", f"--port={port}", f"--work={work}"], cwd=ROOT, env=environment, stdout=log, stderr=subprocess.STDOUT)
            processes.append(proc)
            return proc

        results = {}
        try:
            host = start("host")
            results["client"] = start("client").wait(timeout=240)
            if results["client"] == 0:
                results["reload"] = start("reload").wait(timeout=240)
                results["host"] = host.wait(timeout=30)
        finally:
            for proc in processes:
                if proc.poll() is None:
                    proc.terminate()
                    try:
                        proc.wait(timeout=10)
                    except subprocess.TimeoutExpired:
                        proc.kill(); proc.wait()
            for log in logs:
                log.close()
        for role in ["host", "client", "reload"]:
            path = OUT / f"{role}.log"
            if path.exists():
                for line in path.read_text().splitlines():
                    if line.startswith("RABBIT_NET") or "SCRIPT ERROR" in line:
                        print(line)
        passed = set(results) == {"host", "client", "reload"} and not any(results.values())
        for role in results:
            text = (OUT / f"{role}.log").read_text()
            passed = passed and "COMPLETE failures=0" in text and "SCRIPT ERROR" not in text
        report = {"passed":passed,"udp_port":port,"process_exit_codes":results,"isolated_userdata":True,"fresh_process_reload":results.get("reload") == 0}
        (OUT / "result.json").write_text(json.dumps(report, indent=2) + "\n")
        print(json.dumps(report))
        return 0 if passed else 1

if __name__ == "__main__":
    raise SystemExit(main())
