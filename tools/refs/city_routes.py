"""Check Greenville rider views and emit a Godot --look value or a Markdown review list."""

import argparse
import json
import math
import re
from collections import Counter, defaultdict
from pathlib import Path

HERE = Path(__file__).resolve()
DATA = HERE.parents[2] / "game/data"


def distance(point, lines):
    """Horizontal distance in metres to the closest point on any segment."""
    x, z = point
    best = math.inf
    for line in lines:
        for (a, b), (c, d) in zip(line, line[1:]):
            dx, dz = c - a, d - b
            length2 = dx * dx + dz * dz
            t = ((x - a) * dx + (z - b) * dz) / length2 if length2 else 0
            t = max(0, min(1, t))
            best = min(best, math.hypot(x - a - dx * t, z - b - dz * t))
    return best


def reference(sources, ref):
    key, sep, page = ref.partition(":")
    source = sources[key]
    title, url = source["title"], source["url"]
    if not url.startswith("https://") or not title:
        raise ValueError(f"invalid reference {key}")
    if sep:
        if not page.isdecimal() or int(page) < 1:
            raise ValueError(f"invalid page {ref}")
        title += f" PDF p. {page}"
        url += f"#page={page}"
    return f"[{title}](<{url}>)"


def check(data):
    world = json.loads((DATA / "world.json").read_text())
    index = json.loads((DATA / "search_index.json").read_text())
    if not world["scale_1to1"] or index["coordinate_system"] != "world_xz_m":
        raise ValueError("expected 1:1 world metres")
    roads = defaultdict(list)
    for road in world["roads"]:
        roads[road["name"]].append(road["pts"])
    roads["SRT"] = [world["trail"][i] for i in world["srt"]]
    # The public walks through the plazas and the west shelf in Falls Park
    # are authored in Godot and absent from the highway layer.
    for name, paths in data.get("walks", {}).items():
        roads[name].extend(paths)
    anchors = defaultdict(list)
    for entry in index["entries"]:
        anchors[entry["name"]].append(entry["xz"])
    # The address of a large campus can be more than a block from the facade.
    for name, feature in data.get("features", {}).items():
        reference(data["sources"], feature["ref"])
        anchors[name].append(feature["xz"])

    views = {}
    for v in data["views"]:
        name = v["id"]
        if name in views or not re.fullmatch("[a-z][a-z0-9_]*", name) or name.startswith("loc_"):
            raise ValueError(f"duplicate or invalid view id {name}")
        views[name] = v
        reference(data["sources"], v["ref"])
        for key in v.get("photos", []):
            reference(data["sources"], key)
        if not v["cue"] or v["scope"] not in ("site", "street", "junction", "context", "map", "historical"):
            raise ValueError(f"{name} needs an observation and reference scope")
        x, y, z = v["eye"]
        tx, ty, tz = v["target"]
        # A close study of a statue needs a different sight line from a street view.
        if v.get("detail", False) and v["scope"] != "site":
            raise ValueError(f"{name} needs a site reference for a detail view")
        min_range = 2 if v.get("detail", False) else 10
        if not (1.4 <= y <= 1.9 and 1 <= ty <= 8 and 30 <= v["fov"] <= 70
                and min_range <= math.hypot(tx - x, tz - z) <= 150):
            raise ValueError(f"{name} has an invalid rider pose")
        lines = roads[v["road"]]
        offset = distance((x, z), lines)
        if offset > (2 if v["road"] == "SRT" else 8):
            raise ValueError(f"{name} eye is {offset:.1f} m from {v['road']}")
        if "anchor" in v:
            if not any(math.dist((tx, tz), p) <= 1 for p in anchors[v["anchor"]]):
                raise ValueError(f"{name} target misses {v['anchor']}")
        elif distance((tx, tz), lines) > 20:
            raise ValueError(f"{name} target is outside the street corridor")
    quick = data["quick"]
    if len(set(quick)) != len(quick) or set(quick) - views.keys():
        raise ValueError("duplicate or unknown quick view")
    eyes = [views[name]["eye"] for name in quick]
    if len({(x > 0, z > 0) for x, _, z in eyes}) != 4 or not any(
        views[name]["road"] == "SRT" and views[name]["eye"][2] < -8000 for name in quick
    ) or not any(z < -13000 for _, _, z in eyes):
        raise ValueError("quick pass must cover all four quadrants, north trail and Travelers Rest")
    return views


def look(v):
    eye = ",".join(map(str, v["eye"]))
    target = ",".join(map(str, v["target"]))
    return f"{v['id']}:{eye}:{target}:{v['fov']}:summer:14"


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("ids", nargs="*", help="view IDs in capture order (default all)")
    parser.add_argument("--quick", action="store_true", help="representative subset")
    mode = parser.add_mutually_exclusive_group()
    mode.add_argument("--check", action="store_true", help="validate and print summary")
    mode.add_argument("--list", action="store_true", help="print linked Markdown checklist")
    args = parser.parse_args()
    if args.quick and args.ids:
        parser.error("choose --quick or individual IDs")
    try:
        data = json.loads(HERE.with_suffix(".json").read_text())
        views = check(data)
        ids = data["quick"] if args.quick else args.ids or list(views)
        if len(ids) != len(set(ids)):
            parser.error("duplicate selection would overwrite a still")
        selected = [views[name] for name in ids]
    except (KeyError, OSError, TypeError, ValueError) as exc:
        parser.error(f"invalid data or selection ({exc})")
    if args.check:
        print(f"{len(views)} checked, {len(selected)} selected, "
              f"{sum('anchor' in v for v in selected)} indexed targets")
        print(dict(Counter(v["scope"] for v in selected)))
    elif args.list:
        for v in selected:
            link = " · ".join(reference(data["sources"], key)
                              for key in [v["ref"], *v.get("photos", [])])
            print(f"- [ ] `look_{v['id']}.png` — {v['road']} ({v['scope']}) · {link} — {v['cue']}")
    else:
        print(";".join(map(look, selected)))


if __name__ == "__main__":
    main()
