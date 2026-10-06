#!/usr/bin/env python3
"""b36 data guard: snapshot shipped data before a check run, compare after, restore on request.

Used by tools/with_data_guard.sh and tools/check_all.sh (docs/TESTING.md). Stdlib only.

  data_guard.py snapshot DIR              hash + reflink-copy the guarded files into DIR
  data_guard.py compare DIR [--write] [--ro=strict|import|none]
                                          list what changed since the snapshot; exit 1 if a guarded file changed
                                          and --write was not given
  data_guard.py restore DIR [--flagged | PATH...]
                                          copy files back from the snapshot (in place: hard links survive).
                                          --flagged restores only the files compare attributed to the run.

Guarded (hashed and copied): game/data/**, data/**, every game/**/*.import (not .godot, web_demo),
game/project.godot, game/export_presets.cfg, and the small json files in the player's real Linux user dir.
Watched (stat only): game/.godot/imported/** (an import-cache reset), and game/** when the run could write it.

--ro tells compare which areas the run could NOT write (tools/with_data_guard.sh mounts them read-only with bwrap):
a change there was made by someone else (another agent's live edit) and is never restored or blamed on the run.
"""
import hashlib
import json
import os
import shutil
import subprocess
import sys
import time

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))
GAME = os.path.join(ROOT, "game")
USERDATA = os.path.expanduser("~/.local/share/godot/app_userdata/Swamp Rabbit Surfers")
SKIP_DIRS = {".godot", "web_demo", "__pycache__", ".git"}


def _rel(p):
    return os.path.relpath(p, ROOT)


def _walk(top, want=lambda name: True, skip=SKIP_DIRS):
    for dp, dn, fn in os.walk(top):
        dn[:] = [d for d in dn if d not in skip]
        for f in fn:
            if want(f):
                yield os.path.join(dp, f)


def guarded_files():
    out = []
    for top in ("game/data", "data"):
        out += list(_walk(os.path.join(ROOT, top)))
    out += [p for p in _walk(GAME, lambda n: n.endswith(".import")) if not _rel(p).startswith("game/data/")]
    for f in ("game/project.godot", "game/export_presets.cfg"):
        if os.path.exists(os.path.join(ROOT, f)):
            out.append(os.path.join(ROOT, f))
    if os.path.isdir(USERDATA):  # saves / settings only (not the multi-GB caches)
        out += [os.path.join(USERDATA, f) for f in os.listdir(USERDATA)
                if f.endswith((".json", ".cfg")) and os.path.isfile(os.path.join(USERDATA, f))]
    return sorted(set(out))


def _key(p):  # snapshot key: repo-relative, or ~userdata/<name>
    return "~userdata/" + os.path.basename(p) if p.startswith(USERDATA + os.sep) else _rel(p)


def _path(k):
    return os.path.join(USERDATA, k[len("~userdata/"):]) if k.startswith("~userdata/") else os.path.join(ROOT, k)


def _md5(p):
    h = hashlib.md5()
    with open(p, "rb") as f:
        for b in iter(lambda: f.read(1 << 20), b""):
            h.update(b)
    return h.hexdigest()


def _stat_tree(top, skip=frozenset()):
    out = {}
    for p in _walk(top, skip=skip):
        try:
            st = os.stat(p)
        except OSError:
            continue
        out[_rel(p)] = [st.st_size, st.st_mtime_ns]
    return out


def _hashes():
    out = {}
    for p in guarded_files():
        try:
            out[_key(p)] = _md5(p)
        except OSError:
            pass
    return out


def snapshot(d):
    os.makedirs(os.path.join(d, "files"), exist_ok=True)
    t0 = time.time_ns()
    hashes = _hashes()
    repo = [k for k in hashes if not k.startswith("~userdata/")]
    ok = False
    if sys.platform.startswith("linux"):  # GNU cp: reflink copies on XFS / btrfs (instant), one process per 500 files
        ok = all(subprocess.run(["cp", "--reflink=auto", "-p", "--parents", "-t", os.path.join(d, "files")] + repo[i:i + 500],
                                cwd=ROOT).returncode == 0 for i in range(0, len(repo), 500))
    for k in hashes:
        dst = os.path.join(d, "files", k)
        if ok and not k.startswith("~userdata/"):
            continue
        os.makedirs(os.path.dirname(dst), exist_ok=True)
        shutil.copy2(_path(k), dst)
    man = {"t0": t0, "hashes": hashes,
           "imported": _stat_tree(os.path.join(GAME, ".godot/imported"), frozenset()),
           "game": _stat_tree(GAME, SKIP_DIRS)}
    with open(os.path.join(d, "manifest.json"), "w") as f:
        json.dump(man, f)
    print("data_guard: snapshot of %d guarded files in %s" % (len(hashes), _rel(d) if d.startswith(ROOT) else d))


def _import_sources(rel_imports):
    """.godot/imported artifact -> (its .import file, the source) for every .import file."""
    out = {}
    for rel in rel_imports:
        p = os.path.join(ROOT, rel)
        try:
            text = open(p, errors="replace").read()
        except OSError:
            continue
        for line in text.splitlines():
            if line.startswith("dest_files="):
                for item in json.loads(line[len("dest_files="):] or "[]"):
                    out["game/" + item[len("res://"):]] = (rel, rel[:-len(".import")])
    return out


def compare(d, write=False, ro="none"):
    man = json.load(open(os.path.join(d, "manifest.json")))
    t0 = man["t0"]
    before, after = man["hashes"], _hashes()
    changed = sorted(k for k in before if k in after and before[k] != after[k])
    removed = sorted(k for k in before if k not in after)
    added = sorted(k for k in after if k not in before)

    def ro_area(k):  # the run could not have written k (bwrap read-only mount)
        if k.startswith("~userdata/") or k.startswith("data/") or k.startswith("game/data/"):
            return ro in ("strict", "import")
        if k in ("game/project.godot", "game/export_presets.cfg"):
            return ro in ("strict", "import")
        return ro == "strict"  # .import files elsewhere in game/

    run, external = [], []
    for kind, ks in (("changed", changed), ("removed", removed), ("added", added)):
        for k in ks:
            (external if ro_area(k) else run).append((kind, k))
    # a new .import for a brand-new source is what an import does; a rewritten one is a settings reset
    benign = [(kind, k) for kind, k in run if kind == "added" and k.endswith(".import")]
    run = [r for r in run if r not in benign]

    # import cache: an artifact rewritten or removed although neither its .import nor its source changed
    imp_before = man["imported"]
    imp_after = _stat_tree(os.path.join(GAME, ".godot/imported"), frozenset())
    touched = [k for k in imp_before if imp_after.get(k) != imp_before[k]]
    owners = _import_sources([k for k in after if k.endswith(".import")]) if touched else {}
    resets = []
    for k in touched:
        imp, src = owners.get(k, (None, None))
        if imp is None:
            continue  # artifact of a source that no longer exists: Godot's own cleanup
        newer = False
        for f in (imp, src):
            try:
                newer |= os.stat(os.path.join(ROOT, f)).st_mtime_ns >= t0
            except OSError:
                newer = True
        if not newer:
            resets.append(k)

    game_after = _stat_tree(GAME, SKIP_DIRS)
    game_touched = sorted(k for k, v in game_after.items() if man["game"].get(k) != v
                          and not k.endswith((".import", ".uid")) and not k.startswith("game/data/"))
    game_gone = sorted(k for k in man["game"] if k not in game_after and not k.startswith("game/data/"))

    with open(os.path.join(d, "flagged.txt"), "w") as f:
        f.write("".join(k + "\n" for _, k in run))
    status = 0
    label = "this run" if ro != "none" else "this run or another agent (no read-only mounts: cannot tell)"
    if external:
        print("data_guard: NOTE %d guarded file(s) changed OUTSIDE this run (read-only here, so another agent's live edit;"
              " not restored):" % len(external))
        for kind, k in external[:40]:
            print("    %-8s %s" % (kind, k))
    if benign:
        print("data_guard: note %d new .import file(s) (first import of new sources): %s" % (
            len(benign), " ".join(k for _, k in benign[:6])))
    if game_touched or game_gone:
        print("data_guard: note %d game/ file(s) modified and %d removed while the run was writable (%s):" % (
            len(game_touched), len(game_gone), label))
        for k in (game_touched + game_gone)[:20]:
            print("    " + k)
    if run:
        word = "wrote (--write)" if write else "FAIL: changed shipped data"
        print("data_guard: %s: %d file(s), %s:" % (word, len(run), label))
        for kind, k in run[:80]:
            print("    %-8s %s" % (kind, k))
        if len(run) > 80:
            print("    ... %d more in %s" % (len(run) - 80, os.path.join(d, "flagged.txt")))
        if not write:
            status = 1
            print("data_guard: restore them (in place) with:\n    python3 tools/data_guard.py restore %s --flagged" % d)
    if resets:
        status = 1
        print("data_guard: FAIL: the import cache was reset: %d artifact(s) in game/.godot/imported were rewritten or"
              " removed although their .import and source did not change, e.g.:" % len(resets))
        for k in resets[:10]:
            print("    " + k)
        print("data_guard: restore any reset .import files (above), then reimport by hand: cd game && godot --headless --import")
    if status == 0:
        print("data_guard: PASS (game/data, data, .import, project.godot, export_presets.cfg, user saves%s)" % (
            "; changes listed above were made with --write" if run else " unchanged by this run"))
    return status


def restore(d, items):
    if items == ["--flagged"]:
        items = [l.strip() for l in open(os.path.join(d, "flagged.txt")) if l.strip()]
    n = 0
    for k in items:
        src = os.path.join(d, "files", k)
        dst = _path(k)
        if os.path.exists(src):
            os.makedirs(os.path.dirname(dst), exist_ok=True)
            with open(src, "rb") as a, open(dst, "wb") as b:  # in place: hard links (data/ <-> game/data/content) survive
                shutil.copyfileobj(a, b)
            shutil.copystat(src, dst)
            print("restored " + k)
            n += 1
        elif os.path.exists(dst):
            print("not restored (added by the run, not in the snapshot; delete it by hand if unwanted): " + k)
    print("data_guard: restored %d file(s)" % n)


def main(argv):
    if len(argv) < 2 or argv[0] not in ("snapshot", "compare", "restore"):
        print(__doc__)
        return 2
    cmd, d, rest = argv[0], os.path.abspath(argv[1]), argv[2:]
    if cmd == "snapshot":
        snapshot(d)
        return 0
    if cmd == "compare":
        ro = next((a.split("=", 1)[1] for a in rest if a.startswith("--ro=")), "none")
        return compare(d, write="--write" in rest, ro=ro)
    restore(d, rest)
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
