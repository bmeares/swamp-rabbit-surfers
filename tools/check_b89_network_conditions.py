#!/usr/bin/env python3
"""Seeded localhost UDP impairments around actual 30 Hz Godot ENet peers.

Profiles are test conditions, not claims about the public Internet. No root,
traffic-control changes, real saves, release evidence overwrite or tmux usage.
"""
import argparse
import asyncio
import hashlib
import heapq
import json
import math
import os
from pathlib import Path
import random
import select
import shutil
import socket
import subprocess
import tempfile
import threading
import time

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / "build/b89/gameplay/network"
PROFILES = {"local": (0, 0, 0), "delayed": (40, 10, .01), "stressed": (80, 20, .02),
            "edge250": (125, 25, .02)}


class Proxy:
    def __init__(self, server_port, profile):
        self.sock = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
        self.sock.bind(("127.0.0.1", 0))
        self.port = self.sock.getsockname()[1]
        self.server = ("127.0.0.1", server_port)
        self.client = None
        self.delay, self.jitter, self.loss = PROFILES[profile]
        self.random = random.Random(8901)
        self.queue = []
        self.sequence = 0
        self.stopped = threading.Event()
        self.stats = {"received": 0, "dropped": 0, "forwarded": 0, "peak_queue": 0}
        self.thread = threading.Thread(target=self.run, daemon=True)

    def run(self):
        while not self.stopped.is_set():
            readable, _, _ = select.select([self.sock], [], [], .004)
            if readable:
                data, sender = self.sock.recvfrom(65535)
                if sender == self.server:
                    target = self.client
                else:
                    self.client = sender
                    target = self.server
                if target is not None:
                    self.stats["received"] += 1
                    if self.random.random() < self.loss:
                        self.stats["dropped"] += 1
                    else:
                        delay = max(0, self.delay + self.random.uniform(-self.jitter, self.jitter)) / 1000
                        self.sequence += 1
                        heapq.heappush(self.queue, (time.monotonic() + delay, self.sequence, target, data))
                        self.stats["peak_queue"] = max(self.stats["peak_queue"], len(self.queue))
            while self.queue and self.queue[0][0] <= time.monotonic():
                _, _, target, data = heapq.heappop(self.queue)
                self.sock.sendto(data, target)
                self.stats["forwarded"] += 1

    def close(self):
        self.stopped.set()
        self.thread.join(timeout=2)
        self.sock.close()


class StreamProxy:
    """Delay ordered TCP chunks, including framed WebSocket traffic.

    Each peer's connection is one leg of the relay path, so use half the
    requested peer-to-peer delay on each leg. A stall holds subsequent chunks
    in order; bytes are never dropped, reordered or interpreted as datagrams.
    """
    def __init__(self, server_port, profile):
        self.sock = socket.socket(socket.AF_INET, socket.SOCK_STREAM)
        self.sock.bind(("127.0.0.1", 0))
        self.sock.listen()
        self.sock.setblocking(False)
        self.port = self.sock.getsockname()[1]
        self.server_port = server_port
        self.delay, self.jitter, _ = PROFILES[profile]
        self.loss = 0
        self.stall = .16 if profile in ("stressed", "edge250") else 0
        self.random = random.Random(8901)
        self.stopped = threading.Event()
        self.stats = {"bytes_forwarded": 0, "stream_stalls": 0, "connections": 0}
        self.thread = threading.Thread(target=lambda: asyncio.run(self.run()), daemon=True)

    async def pump(self, reader, writer):
        queue = asyncio.Queue()
        last_due = 0
        began = time.monotonic()
        last_stall = -1

        async def deliver():
            while True:
                item = await queue.get()
                if item is None:
                    break
                due, data = item
                await asyncio.sleep(max(0, due - time.monotonic()))
                writer.write(data)
                await writer.drain()
                self.stats["bytes_forwarded"] += len(data)
        delivery = asyncio.create_task(deliver())
        try:
            while data := await reader.read(65536):
                now = time.monotonic()
                delay = max(0, self.delay + self.random.uniform(-self.jitter, self.jitter)) / 2000
                interval = int((now - began) / 2.5)
                if self.stall and interval > last_stall and now - began > 1:
                    delay += self.stall
                    last_stall = interval
                    self.stats["stream_stalls"] += 1
                last_due = max(last_due, now + delay)
                await queue.put((last_due, data))
            await queue.put(None)
            await delivery
        finally:
            delivery.cancel()
            writer.close()

    async def bridge(self, reader, writer):
        self.stats["connections"] += 1
        remote_reader, remote_writer = await asyncio.open_connection("127.0.0.1", self.server_port)
        await asyncio.gather(self.pump(reader, remote_writer), self.pump(remote_reader, writer), return_exceptions=True)

    async def run(self):
        async with await asyncio.start_server(self.bridge, sock=self.sock):
            while not self.stopped.is_set():
                await asyncio.sleep(.02)

    def close(self):
        self.stopped.set()
        self.thread.join(timeout=2)


def compare_shafts(output):
    host = json.loads((output / "host.json").read_text())
    guest = json.loads((output / "guest.json").read_text())
    compared = []
    for hit in host["contacts"]:
        sample = next(row for row in guest["owned_sent"]
                      if row["seq"] == hit["seq"] and abs(row["at"] - hit["at"]) < 1e-6)
        shaft_error = max(math.dist(sample["base"], hit["shaft"][0]), math.dist(sample["tip"], hit["shaft"][1]))
        lower, upper = hit["history_bracket"]
        weight = (hit["at"] - lower) / (upper - lower)
        historical = [a + (b - a) * weight for a, b in zip(*hit["history_bags"])]
        history_error = math.dist(historical, hit["bag_at"])
        assert shaft_error < 1e-5 and history_error < 1e-5
        assert hit["distance"] <= .62 and 0 <= hit["received_at"] - hit["at"] <= .28
        compared.append({"seq": hit["seq"], "shaft_error_m": shaft_error,
                         "history_error_m": history_error, "receipt_age_s": hit["received_at"] - hit["at"]})
    assert compared, "No physical owner-shaft contact survived this network condition"
    return {"contacts": compared, "accepted_samples": host["owned_received"], "predictions": guest["predictions"]}


def run(profile, suite, transport="enet", shaft_delivery="early"):
    output = OUT / (profile if transport == "enet" else "relay-" + profile) / suite
    output.mkdir(parents=True, exist_ok=True)
    script = "check_b89_physical_bat_net.gd" if suite == "batting" else "check_b89_racing_conditions.gd"
    with socket.socket(socket.AF_INET, socket.SOCK_DGRAM if transport == "enet" else socket.SOCK_STREAM) as probe:
        probe.bind(("127.0.0.1", 0))
        host_port = probe.getsockname()[1]
    proxy = Proxy(host_port, profile) if transport == "enet" else StreamProxy(host_port, profile)
    processes, streams = [], []
    relay_process = None
    began = time.monotonic()
    report = {"profile": profile, "suite": suite, "transport_kind": transport, "seed": 8901, "physics_hz": 30,
              "one_way_delay_ms": proxy.delay, "jitter_ms": proxy.jitter, "packet_loss": proxy.loss,
              "movement": "physical wrists" if suite == "batting" else "fixture-authored owned route positions"}
    source_paths = [ROOT / "game/party" / name for name in ("bat_chaos.gd", "competition.gd", "greenville_racing.gd", "physical_ragdoll.gd")]
    source_paths.extend([Path(__file__).resolve(), ROOT / "tools" / script,
                         ROOT / "tools" / ("check_b88_physical_bat_net.gd" if suite == "batting" else "check_b87_racing_net.gd")])
    if suite == "batting":
        source_paths.append(ROOT / "tools/b89_bat_contact_diagnostic.gd")
        report["shaft_delivery"] = shaft_delivery
    if transport == "relay":source_paths.extend([ROOT / "game/net/relay_peer.gd", ROOT / "server/relay/relay.py"])
    report["source_sha256"] = {str(path.relative_to(ROOT)): hashlib.sha256(path.read_bytes()).hexdigest() for path in source_paths}
    if transport == "relay":report.update(packet_loss=0, stream_stall_seconds=proxy.stall, delay_per_connection_leg_ms=proxy.delay / 2)
    print("NETWORK89 BEGIN", transport, profile, suite, flush=True)
    with tempfile.TemporaryDirectory(prefix="srs-b89-network-") as temporary:
        try:
            if transport == "relay":
                stream = (output / "relay.log").open("w");streams.append(stream)
                relay_process = subprocess.Popen(["python3", str(ROOT / "server/relay/relay.py"), "--port", str(host_port)],
                                                 cwd=ROOT, stdout=stream, stderr=subprocess.STDOUT)
                deadline = time.monotonic() + 5
                while time.monotonic() < deadline:
                    try:
                        with socket.create_connection(("127.0.0.1", host_port), timeout=.1):break
                    except OSError:time.sleep(.05)
                assert relay_process.poll() is None, "Private relay did not start"
            proxy.thread.start()
            for role in ("host", "guest"):
                stream = (output / (role + ".log")).open("w")
                streams.append(stream)
                env = dict(os.environ, XDG_DATA_HOME=str(Path(temporary) / role / "data"),
                           XDG_CACHE_HOME=str(Path(temporary) / role / "cache"))
                for key in ("TMUX", "TMUX_PANE", "SRS_ALLOW_DATA_WRITE"):
                    env.pop(key, None)
                env["SRS_B89_SHAFT_DELIVERY"] = shaft_delivery
                if transport == "relay":env["SRS_CONDITION_RELAY_URL"] = "ws://127.0.0.1:" + str(proxy.port)
                command = [os.environ.get("GODOT", shutil.which("godot") or str(Path.home() / ".local/bin/godot")),
                           "--headless", "--audio-driver", "Dummy", "--path", str(ROOT / "game"),
                           "-s", "res://../tools/" + script, "--", "--role=" + role,
                           "--work=" + temporary, "--port=" + str(host_port if role == "host" else proxy.port)]
                processes.append(subprocess.Popen(command, cwd=ROOT, env=env, stdout=stream, stderr=subprocess.STDOUT))
            # b93 races are 3-4 laps (~8 km over the three courses); the real-time 30 Hz fixture drives them at
            # 16 m/s, about 500 s of driving alone, so the b89 cap of 480 s no longer fits the racing suite.
            codes = [process.wait(timeout=900 if suite == "racing" else 120) for process in processes]
            for stream in streams:
                stream.close()
            for role in ("host", "guest"):
                log = (output / (role + ".log")).read_text()
                assert "SCRIPT ERROR" not in log and " FAIL " not in log and "_RESULT " in log, (role, "see log")
            assert codes == [0, 0], codes
            report["ok"] = True
        except (AssertionError, subprocess.TimeoutExpired) as error:
            report.update(ok=False, error=str(error))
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
            proxy.close()
            if relay_process is not None:
                relay_process.terminate()
                try:relay_process.wait(timeout=5)
                except subprocess.TimeoutExpired:relay_process.kill();relay_process.wait()
            for source in (Path(temporary) / "reports").glob("*.json"):
                shutil.copy2(source, output / source.name)
        if report.get("ok") and suite == "batting":
            try:
                report.update(compare_shafts(output))
            except (AssertionError, StopIteration) as error:
                report.update(ok=False, error=str(error))
    report.update(transport=proxy.stats, elapsed_s=round(time.monotonic() - began, 3))
    report["source_changed_during_run"] = [str(path.relative_to(ROOT)) for path in source_paths
                                           if report["source_sha256"][str(path.relative_to(ROOT))] != hashlib.sha256(path.read_bytes()).hexdigest()]
    (output / "report.json").write_text(json.dumps(report, indent=2) + "\n")
    print("NETWORK89", "PASS" if report["ok"] else "FAIL", transport, profile, suite, report.get("error", ""), proxy.stats, flush=True)
    return report["ok"]


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("--profile", choices=(*PROFILES, "all"), default="delayed")
    parser.add_argument("--suite", choices=("batting", "racing", "all"), default="all")
    parser.add_argument("--transport", choices=("enet", "relay"), default="enet")
    parser.add_argument("--out", type=Path, help="Separate evidence directory; preserve earlier conditions")
    parser.add_argument("--shaft-delivery", choices=("early", "ack"), default="early",
                        help="Test-only matched comparison of predicted sends versus waiting for acknowledgment")
    args = parser.parse_args()
    if args.out is not None: OUT = args.out.resolve()
    outcomes = [run(profile, suite, args.transport, args.shaft_delivery) for profile in (PROFILES if args.profile == "all" else [args.profile])
                for suite in (["batting", "racing"] if args.suite == "all" else [args.suite])]
    raise SystemExit(0 if all(outcomes) else 1)
