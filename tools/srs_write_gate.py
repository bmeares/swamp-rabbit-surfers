"""b36 write gate for generators that rewrite shipped data (game/, data/, launch caches, .import settings).

A real data build is explicit: the generator runs only with --write on its command line or SRS_ALLOW_DATA_WRITE=1
(tools/with_data_guard.sh --write exports it). Without either it refuses before touching anything and says how to
dry-run it. With it, the files it changed under game/ and data/ are listed when it exits (docs/TESTING.md).

    import srs_write_gate; srs_write_gate.require("game/data/world.json + heightmaps")

`require` removes --write from sys.argv (so argparse never sees it) and exports SRS_ALLOW_DATA_WRITE=1 for the
generator's own subprocesses (bake_launch_cache.py -> compact_launch_cache.gd).
"""
import atexit
import os
import sys

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))
WATCH = ("game/data", "data", "game/assets", "game/world")


def _state(paths):
    out = {}
    for top in paths:
        for dp, dn, fn in os.walk(os.path.join(ROOT, top)):
            dn[:] = [d for d in dn if d not in (".godot", "__pycache__")]
            for f in fn:
                p = os.path.join(dp, f)
                try:
                    st = os.stat(p)
                except OSError:
                    continue
                out[p] = (st.st_size, st.st_mtime_ns)
    return out


def allowed():
    return "--write" in sys.argv[1:] or os.environ.get("SRS_ALLOW_DATA_WRITE") == "1"


# b93: the old story generators (build_b27_activities, build_b30_games, build_b32_lore, build_world_missions) write the
# data/ mirrors AND game/data/content. The mirrors have been stale since 2.57, so a write from them would revert the
# shipped quests / dialogue. require(..., mirrors=True) refuses until every mirror matches its shipped file.
MIRRORS = ("npc/npcs", "npc/dialogue", "activities/quests", "activities/cutscenes", "activities/lore")


def stale_mirrors():
    out = []
    for m in MIRRORS:
        a = os.path.join(ROOT, "data", m + ".json")
        b = os.path.join(ROOT, "game/data/content", m.split("/")[1] + ".json")
        try:
            same = open(a, "rb").read() == open(b, "rb").read()
        except OSError:
            same = False
        if not same:
            out.append("data/%s.json" % m)
    return out


def require(what, watch=WATCH, mirrors=False):
    prog = os.path.relpath(os.path.abspath(sys.argv[0]), ROOT)
    stale = stale_mirrors() if mirrors else []
    if stale:
        sys.stderr.write(
            "%s: refusing to run: it rebuilds game/data/content from the data/ mirrors, and these differ from the shipped\n"
            "  files, so it would revert shipped story content: %s.\n"
            "  game/data/content is the source of truth (tools/check_content.py). Copy each shipped file over its mirror\n"
            "  (and review the diff) before using this generator.\n" % (prog, ", ".join(stale)))
        sys.exit(3)
    if not allowed():
        sys.stderr.write(
            "%s: refusing to run: it rewrites shipped data (%s).\n"
            "  A real data build:  python3 %s --write ...   (or SRS_ALLOW_DATA_WRITE=1, or tools/with_data_guard.sh --write ...)\n"
            "  A dry run:          tools/dry_run_build.sh %s ...   (runs on a scratch copy, lists what would change)\n"
            "  See docs/TESTING.md.\n" % (prog, what, prog, prog))
        sys.exit(3)
    while "--write" in sys.argv:
        sys.argv.remove("--write")
    os.environ["SRS_ALLOW_DATA_WRITE"] = "1"
    before = _state(watch)

    def report():
        after = _state(watch)
        changed = [p for p in after if p in before and after[p] != before[p]]
        added = [p for p in after if p not in before]
        removed = [p for p in before if p not in after]
        if not (changed or added or removed):
            print("%s --write: no files under %s changed" % (prog, ", ".join(watch)))
            return
        print("%s --write: %d rewritten, %d added, %d removed:" % (prog, len(changed), len(added), len(removed)))
        for tag, ps in (("rewrote", changed), ("added", added), ("removed", removed)):
            for p in sorted(ps)[:60]:
                print("    %-8s %s" % (tag, os.path.relpath(p, ROOT)))
    atexit.register(report)
