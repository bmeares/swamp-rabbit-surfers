#!/usr/bin/env python3
"""Run the Party check list (tools/party_checks.txt) through tools/run_check.sh and write a truth table.

  python3 tools/run_party_checks.py                       # all, 4 at a time, table to build/party-checks-<stamp>.tsv
  python3 tools/run_party_checks.py -j 2 --out=build/b93/party-night/truth-after-cleanup.tsv
  python3 tools/run_party_checks.py --only=check_b93_cup_lobby,check_fort_fight_matches

Each check gets run_check.sh's own temp XDG_DATA_HOME, timeout (600 s unless the list line says otherwise) and log
under build/checks/. A listed file whose first 15 lines carry "SRS-CHECK: peer", "SRS-CHECK: fixture" or
"SRS-CHECK: input" is not run: it is reported as SKIP with the text after the marker as the reason (a peer is driven by
its .py runner, a fixture is extended by other checks, an input check needs files from a run it verifies). Columns: check, status (PASS / FAIL / TIMEOUT / SKIP), exit code, PASS lines, FAIL lines,
SCRIPT ERROR lines, seconds, log or skip reason. Exit 0 only when every row is PASS or SKIP.
Launches are staggered by 2 s because run_check.sh names logs to the second. Read-only: writes only build/.
"""
import argparse
import concurrent.futures as cf
import os
import re
import subprocess
import sys
import threading
import time

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
MARK = re.compile(r"SRS-CHECK:\s*(peer|fixture|input)\b[\s:;,.-]*(.*)", re.I)
PASS_RE = re.compile(r"(^| )PASS( |$|:)")
FAIL_RE = re.compile(r"(^| )FAIL( |$|:)")


def read_list(path):
	rows = []
	for line in open(path, encoding="utf-8"):
		line = line.split("#", 1)[0].strip() if line.lstrip().startswith("#") else line.strip()
		if not line:
			continue
		parts = line.split()
		rows.append((parts[0], parts[1:]))
	return rows


def marker(name):
	path = os.path.join(ROOT, "tools", name)
	try:
		with open(path, encoding="utf-8") as f:
			for _ in range(15):
				m = MARK.search(f.readline())
				if m:
					return m.group(1).lower(), m.group(2).strip()
	except OSError:
		return None
	return None


_launch_lock = threading.Lock()
_last_launch = [0.0]


def run_one(name, opts):
	mk = marker(name)
	if mk:
		return (name, "SKIP", "-", "-", "-", "-", "0", "%s: %s" % mk)
	if not any(o.startswith("--timeout=") for o in opts):
		opts = ["--timeout=600"] + opts
	with _launch_lock:
		wait = _last_launch[0] + 2.0 - time.time()
		if wait > 0:
			time.sleep(wait)
		_last_launch[0] = time.time()
	t0 = time.time()
	p = subprocess.run([os.path.join(ROOT, "tools", "run_check.sh")] + opts + [name], cwd=ROOT,
		stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True, errors="replace")
	dt = int(time.time() - t0)
	m = re.search(r"log (\S+?)\)", p.stdout)
	log = m.group(1) if m else ""
	passes = fails = errors = 0
	if log and os.path.exists(log):
		for line in open(log, encoding="utf-8", errors="replace"):
			passes += bool(PASS_RE.search(line))
			fails += bool(FAIL_RE.search(line))
			errors += "SCRIPT ERROR" in line
	rc = p.returncode
	status = "PASS" if rc == 0 else ("TIMEOUT" if rc == 124 else "FAIL")
	return (name, status, str(rc), str(passes), str(fails), str(errors), str(dt), log)


def main():
	ap = argparse.ArgumentParser()
	ap.add_argument("-j", type=int, default=4)
	ap.add_argument("--list", default=os.path.join(ROOT, "tools", "party_checks.txt"))
	ap.add_argument("--out", default=os.path.join(ROOT, "build", "party-checks-%s.tsv" % time.strftime("%Y%m%d-%H%M%S")))
	ap.add_argument("--only", default="")
	a = ap.parse_args()
	rows = read_list(a.list)
	if a.only:
		want = {n if "." in n else n + ".gd" for n in a.only.split(",")} | set(a.only.split(","))
		rows = [r for r in rows if r[0] in want]
	os.makedirs(os.path.dirname(os.path.abspath(a.out)), exist_ok=True)
	results = []
	with open(a.out, "w", encoding="utf-8") as out:
		out.write("check\tstatus\trc\tpass\tfail\tscript_errors\tseconds\tlog_or_reason\n")
		with cf.ThreadPoolExecutor(max_workers=max(1, a.j)) as ex:
			futs = [ex.submit(run_one, n, o) for n, o in rows]
			for fut in cf.as_completed(futs):
				r = fut.result()
				results.append(r)
				out.write("\t".join(r) + "\n")
				out.flush()
				print("%-44s %-7s %s" % (r[0], r[1], r[7] if r[1] == "SKIP" else "%s pass / %s fail, %s s" % (r[3], r[4], r[6])), flush=True)
	count = {}
	for r in results:
		count[r[1]] = count.get(r[1], 0) + 1
	print("PARTY CHECKS: %d listed, %s (table %s)" % (len(results), ", ".join("%s %d" % kv for kv in sorted(count.items())), a.out))
	return 0 if all(r[1] in ("PASS", "SKIP") for r in results) else 1


if __name__ == "__main__":
	sys.exit(main())
