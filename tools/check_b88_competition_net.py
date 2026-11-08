#!/usr/bin/env python3
"""Run real ENet Party competition with isolated profiles and bounded cleanup."""
import argparse
import json
import math
import os
from pathlib import Path
import shutil
import socket
import subprocess
import tempfile

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / 'build/b88/competition/network'


def run(suite: str, script: str, prefix: str) -> None:
    output = OUT / suite
    output.mkdir(parents=True, exist_ok=True)
    with socket.socket(socket.AF_INET, socket.SOCK_DGRAM) as probe:
        probe.bind(('127.0.0.1', 0))
        port = probe.getsockname()[1]
    with tempfile.TemporaryDirectory(prefix='srs-b88-competition-') as temporary:
        processes, streams = [], []
        try:
            for role in ('host', 'guest'):
                stream = (output / (role + '.log')).open('w')
                streams.append(stream)
                env = dict(os.environ, XDG_DATA_HOME=str(Path(temporary) / role / 'data'),
                           XDG_CACHE_HOME=str(Path(temporary) / role / 'cache'))
                for key in ('TMUX', 'TMUX_PANE', 'SRS_ALLOW_DATA_WRITE'):
                    env.pop(key, None)
                command = [os.environ.get('GODOT', shutil.which('godot') or str(Path.home() / '.local/bin/godot')),
                           '--headless', '--audio-driver', 'Dummy', '--path', str(ROOT / 'game'),
                           '-s', 'res://../tools/' + script, '--', '--role=' + role,
                           '--work=' + temporary, '--port=' + str(port)]
                processes.append(subprocess.Popen(command, cwd=ROOT, env=env, stdout=stream,
                                                  stderr=subprocess.STDOUT))
            codes = [process.wait(timeout=180) for process in processes]
            for stream in streams:
                stream.close()
            for role in ('host', 'guest'):
                log = (output / (role + '.log')).read_text()
                print('\n'.join(line for line in log.splitlines() if line.startswith(prefix)))
                assert 'ERROR:' not in log and ' FAIL ' not in log, (suite, role)
                assert '_RESULT ' in log, (suite, role, 'incomplete result')
            assert codes == [0, 0], (suite, codes)
            if suite == 'physical-bat':
                evidence = ROOT / 'build/b88/ragdoll/network'
                host = json.loads((evidence / 'host.json').read_text())
                guest = json.loads((evidence / 'guest.json').read_text())
                comparisons = []
                for hit in host['contacts']:
                    sent = next(row for row in guest['owned_sent']
                                if row['seq'] == hit['seq'] and abs(row['at'] - hit['at']) < 1e-6)
                    shaft_error = max(math.dist(sent['base'], hit['shaft'][0]),
                                      math.dist(sent['tip'], hit['shaft'][1]))
                    lo, hi = hit['history_bracket']
                    weight = (hit['at'] - lo) / (hi - lo)
                    history_bag = [a + (b - a) * weight
                                   for a, b in zip(*hit['history_bags'])]
                    history_error = math.dist(history_bag, hit['bag_at'])
                    assert shaft_error < 1e-5 and history_error < 1e-5
                    assert hit['distance'] <= .62 and 0 < hit['received_at'] - hit['at'] <= .28
                    comparisons.append(dict(seq=hit['seq'], sample_at=hit['at'],
                                            sender_shaft_error_m=shaft_error,
                                            authoritative_history_error_m=history_error,
                                            receipt_delay_seconds=hit['received_at'] - hit['at'],
                                            bag_travel_since_sample_m=math.dist(hit['bag_now'], hit['bag_at']),
                                            contact_distance_m=hit['distance']))
                assert comparisons, 'No owned physical contact was compared'
                assert max(row['bag_travel_since_sample_m'] for row in comparisons) > 1e-5
                (evidence / 'owned-shaft-review.json').write_text(json.dumps(dict(
                    physics_hz=host['physics_hz'], source_sha256=host['source_sha256'],
                    accepted_samples=host['owned_received'], contacts=comparisons), indent=2) + '\n')
                print('PHYSICAL_BAT_NET88 PASS exact sender shafts and corresponding authoritative bag history')
            print('COMPETITION88_TRANSPORT PASS', suite, codes)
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


if __name__ == '__main__':
    parser = argparse.ArgumentParser()
    parser.add_argument('--suite', choices=('racing', 'soccer', 'bounce', 'shootout', 'physical-bat', 'all'), default='racing')
    args = parser.parse_args()
    if args.suite in ('racing', 'all'):
        run('racing', 'check_b87_racing_net.gd', 'RACING87_NET')
    if args.suite in ('soccer', 'all'):
        run('soccer', 'check_b88_soccer_net.gd', 'SOCCER_NET88')
    if args.suite in ('bounce', 'all'):
        run('bounce', 'check_b88_bounce_net.gd', 'BOUNCE_NET88')

    if args.suite in ('shootout', 'all'):
        run('shootout', 'check_b88_shootout_net.gd', 'SHOOTOUT_NET88')
    if args.suite in ('physical-bat', 'all'):
        run('physical-bat', 'check_b88_physical_bat_net.gd', 'PHYSICAL_BAT_NET88')
