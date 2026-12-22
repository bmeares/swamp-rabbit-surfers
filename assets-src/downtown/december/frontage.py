#!/usr/bin/env python3
"""The frontage kit: one plain City building becomes a complete December building.

    frontage.py plan  dt_p0130_m0501         what stands there: walls, streets, pavement, roofs (table + picture)
    frontage.py build dt_p0130_m0501 ...     near and far model from its row
    frontage.py look  dt_p0130_m0501 ...     pictures from the bike, across the street and the air
    frontage.py check dt_p0130_m0501 ...     doors against pavement, roofs against the City block, triangles
    frontage.py all                          build and check everything that has a row

Rows live in rows/<stretch>.py (or .json): ROWS = {"dt_...": {...}}. An empty row is
dressed automatically. frontage_styles.py holds the styles and recipes, frontage_parts.py
the parts, frontage_site.py reads the City block and the street in front of it.

Models go to build/round-2026-12-21/models/frontage/: <slug>.glb, <slug>_lod1.glb and
<slug>.json (triangles, doors, things on the pavement, the catalogue row).
"""
import argparse
import importlib.util
import json
import math
import subprocess
import sys
from pathlib import Path

import numpy as np
import shapely
from shapely.geometry import LineString, Point, Polygon, box
from shapely.geometry.polygon import orient

HERE = Path(__file__).resolve().parent
for p in (HERE, HERE.parent):
    if str(p) not in sys.path:
        sys.path.insert(0, str(p))

import glb                                                          # noqa: E402
import frontage_site as fs                                          # noqa: E402
from frontage_parts import (FLUTE, LAMP, PAINT, PICTURES, Front, Hole, hexa, mix, seed_of, tone)  # noqa: E402,F401
from frontage_styles import CLOTHS, CROWNS, PICTURE_OF, RECIPES, STYLES, WORDS, Spec  # noqa: E402

OUT = fs.ROOT / "build/round-2026-12-21/models/frontage"
ROWS_DIR = HERE / "rows"
# How far the parapet of a recipe stands above the roof deck when a row does not say so.
TOPS = dict(front=None, arcade=.5, deco=.8, cafe=.55, hall=.42, loft=.62, office=.8, glass=.55, deck=.95, plain=.42)
LARGE = ("loft", "office", "glass", "deck")
WHOLE = LARGE + ("hall", "cafe")      # recipes that take a whole wall instead of a 6 to 9 m front
NAMES = HERE / "frontage_names.json"  # the real businesses in these buildings (frontage.py names)
# City entries on Main Street that are no shop building: road bridges, a walkway, two slivers of survey, the Falls
# Cottage and two churches; ONE has a model of its own.
NOT_SHOPS = ("dt_m0053_m0095", "dt_m0025_m0046", "dt_m0114_p0018", "dt_m0089_m0001", "dt_p0160_m0441", "dt_m0325_p0089",
             "dt_m0113_p0098", "dt_m0787_p0241", "dt_m0964_p0364", "dt_p0167_m0649")


class Mesh:
    """Vertex lists of the one surface (same shape as the December kit's own Mesh)."""

    def __init__(self):
        self.pos, self.nrm, self.col, self.uv, self.uv2, self.idx = [], [], [], [], [], []

    @property
    def triangles(self):
        return len(self.idx) // 3

    def glb_mesh(self, name):
        f = np.float32
        return dict(name=name, pos=np.array(self.pos, f), nrm=np.array(self.nrm, f), col=np.array(self.col, f), uv=np.array(self.uv, f),
                    uv2=np.array(self.uv2, f), idx=np.array(self.idx, np.uint32))


class Piece:
    """One front (or one stretch of plain wall): where it is and its settings."""

    def __init__(self, facade, x0, x1, spec):
        self.facade, self.x0, self.x1, self.spec = facade, x0, x1, spec
        self.width = x1 - x0
        self.key = ""

    @property
    def top(self):
        return self.spec.roof + self.spec.get_("parapet", .42)


def rows_from(path):
    path = Path(path)
    if path.suffix == ".json":
        return json.load(open(path))
    spec = importlib.util.spec_from_file_location("rows_" + path.stem, path)
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module.ROWS


def all_rows(only=None):
    out = {}
    for path in [Path(only)] if only else sorted(ROWS_DIR.glob("*.*")):
        if path.suffix in (".py", ".json"):
            for slug, row in rows_from(path).items():
                if slug in out:
                    raise SystemExit(f"{slug} has two rows, the second one in {path}")
                out[slug] = row
    return out


# --- the building ----------------------------------------------------------------------------

# --- names --------------------------------------------------------------------------------------------

# Boards hold a short name; None leaves a place off.
SHORT = {"Courtyard by Marriott Greenville Downtown": "COURTYARD", "New Realm Brewing Company": "NEW REALM BREWING", "Kilpatrick's Public House": "KILPATRICK'S",
         "Rick Erwin's West End Grille": "RICK ERWIN'S", "Blueberry Frog fro yo": "BLUEBERRY FROG", "Sassafras Southern Bistro": "SASSAFRAS",
         "Southern Pressed Juicery": "SOUTHERN PRESSED", "Neat bourbon bar": "NEAT", "Christopher Park Gallery": "CHRISTOPHER PARK", "Windy City Burgers": "WINDY CITY",
         "Roger C. Peace Outpatient Rehabilitation": None, "Stone Cottage": None}
PICTURE_FOR = (("coffee", "cup"), ("bean", "cup"), ("tea", "cup"), ("qahwah", "cup"), ("cafe", "cup"), ("bun", "loaf"), ("biscuit", "loaf"), ("pizza", "loaf"),
               ("sandwich", "loaf"), ("theatre", "note"))


def write_names(slugs):
    """Every business of the game's search list (OpenStreetMap and the restaurants file) that stands in one of the buildings."""
    from shapely.ops import unary_union
    from shapely.strtree import STRtree
    entries = [b for b in fs.catalogue().values() if b["kind"] in ("building", "elevated")]
    feet = [unary_union([Polygon(r).buffer(0) for r in b["footprint"] if len(r) > 2] or [Point(b["position"][0], b["position"][2])]) for b in entries]
    tree = STRtree(feet)
    out = {}
    for e in json.loads((fs.ROOT / "game/data/search_index.json").read_text())["entries"]:
        name = SHORT.get(e["name"], e["name"]) if e["kind"] == "business" else None
        if name is None:
            continue
        p = Point(e["xz"])
        i = int(tree.nearest(p))
        slug = entries[i]["slug"]
        if feet[i].distance(p) < 8. and slug in slugs and slug not in NOT_SHOPS:
            out.setdefault(slug, []).append(dict(name=name.upper().replace("\u2019", "'"), at=e["xz"], source=e["source"]))
    NAMES.write_text(json.dumps({k: out[k] for k in sorted(out)}, indent=1, ensure_ascii=False) + "\n")
    print(f"{sum(map(len, out.values()))} names in {len(out)} buildings -> {NAMES.relative_to(fs.ROOT)}")


_names = None


def names_of(slug):
    global _names
    if _names is None:
        _names = json.loads(NAMES.read_text()) if NAMES.exists() else {}
    out = []
    for e in _names.get(slug, ()):
        low = e["name"].lower()
        out.append((e["name"], *e["at"], next((q for word, q in PICTURE_FOR if word in low), None)))
    return out


class Building:
    def __init__(self, slug, row=None):
        self.slug = slug
        self.row = dict(row or {})
        self.seed = self.row.get("seed", 1)
        self.site = fs.Site(slug, cells=self.row.get("cells"), smooth=self.row.get("smooth"))
        self._coarse, self.join = None, 1
        self.budget = self.row.get("budget", 7000)
        self.thrift = 0
        self.solids, self.doors, self.notes = [], [], []
        self.names = {}
        self.plan()
        self.names = self._name_fronts()
        if self.names:                      # dress again, now with the real names on the boards
            self.plan()

    # choosing ------------------------------------------------------------------------
    def chance(self, *key):
        return seed_of(self.slug, self.seed, *key)

    def pick(self, options, key, avoid=()):
        """One of the options: by the seed, but not one that stands right next to it."""
        order = sorted(range(len(options)), key=lambda i: self.chance(*key, i))
        for i in order:
            if options[i] not in avoid:
                return options[i]
        return options[order[0]]

    @property
    def kind(self):
        """What sort of building the street walls are when the row does not say: shops, loft, office ..."""
        if self.row.get("kind"):
            return self.row["kind"]
        streets = [f for f in self.site.facades if f.street and f.width > 5.]
        if not streets:
            return "shops"
        high = max(f.roof(f.width / 2.) - f.pavement(f.width / 2.) for f in streets)
        if high > 13.5:
            return "loft" if self.chance("kind") < .7 else "office"
        # A gable or an eave towards the street: a West End hall.
        for f in streets:
            line = [y for _, y in self._profile(f, 0., f.width)]
            if high < 12. and (self._fall(f, 0., f.width) > .17 or max(line) - min(line) > .8 and not f.steps()):
                return "hall"
        return "shops"

    # layout ----------------------------------------------------------------------------
    def plan(self):
        site = self.site
        self.pieces = {}
        self.used = dict(wall=[], cloth=[], picture=[], word=[], style=[])
        self.schemes = {}
        walls = self.row.get("walls", {})
        unknown = set(walls) - {f.name for f in site.facades}
        if unknown:
            self.notes.append(f"no such wall: {', '.join(sorted(unknown))} (there are {', '.join(f.name for f in site.facades)})")
        self.building_kind = self.kind
        self.side = self.row.get("side") or self.pick(["clay", "umber", "rose", "tan", "rust"], ("side",))
        order = sorted(site.facades, key=lambda f: (0 if f.main else 1 if f.street else 2, -round(f.width, 1), f.name))
        late = []
        for f in order:
            given = walls.get(f.name)
            if isinstance(given, (str, dict)):
                given = [given]
            if given and any(isinstance(g, dict) and g.get("like") and self._source(g["like"]) is None for g in given):
                late.append((f, given))
                continue
            self._lay_out(f, given)
        for f, given in late:
            self._lay_out(f, given)
        for f in order:
            self._join(f)

    def _name_fronts(self):
        """Which front each real business gets: {"E1.0": [(x along the front, NAME, picture)]}. The nearest one on a
        street, Main Street first; a front of its own for every name, only the large walls take several."""
        out, fronts = {}, []
        for f in self.site.facades:
            for p in self.pieces[f.name]:
                if f.street and p.spec.do != "plain" and not p.spec.get("like") and p.width > 3.:
                    a, b = f.at(p.x0), f.at(p.x1)
                    fronts.append((p, a, b, 0. if f.main else 7.))
        pairs = []
        for i, (name, x, z, picture) in enumerate(names_of(self.slug)):
            for p, a, b, late in fronts:
                n = max(1, int(p.width / 6.)) if p.spec.do in WHOLE else 1
                L = p.width
                t = max(0., min(L, ((x - a[0]) * (b[0] - a[0]) + (z - a[1]) * (b[1] - a[1])) / L))
                d = math.hypot(a[0] + (b[0] - a[0]) * t / L - x, a[1] + (b[1] - a[1]) * t / L - z)
                pairs.append((d + late, i, name, picture, p, t, n))
        done = set()
        for d, i, name, picture, p, t, n in sorted(pairs, key=lambda q: (q[0], q[1])):
            if i in done or len(out.get(p.key, ())) >= n:
                continue
            done.add(i)
            out.setdefault(p.key, []).append((t, name, picture))
        return out

    def _source(self, name):
        """The piece another front copies: "E1.0" is the first front of wall E1, "E1.-1" its last."""
        wall, _, k = name.partition(".")
        pieces = self.pieces.get(wall)
        return pieces[int(k or 0)] if pieces else None

    def _lay_out(self, f, given):
        level = 3 if f.main else 2 if f.street else 1
        out = []
        if given:
            for x0, x1, entry in self._share(f, given):
                out.append(self._piece(f, x0, x1, dict(entry), entry.get("level", level), len(out), given=True))
        else:
            for x0, x1, cover in self._sections(f):
                roof = max(f.roof(x0 + .05), f.roof((x0 + x1) / 2.), f.roof(x1 - .05))
                if cover is not None and cover > roof - .4:
                    out.append(self._piece(f, x0, x1, dict(style="plain", hidden=True), 1, len(out)))
                elif cover is not None:
                    out.append(self._piece(f, x0, x1, dict(style="plain", from_=cover), 1, len(out)))
                elif level == 1 or x1 - x0 < 2.6:
                    for a, b, e in self._quiet(f, x0, x1, level):
                        out.append(self._piece(f, a, b, e, 1 if level == 1 else 2, len(out)))
                else:
                    for a, b, e in self._street(f, x0, x1, level, out):
                        out.append(self._piece(f, a, b, e, level, len(out)))
        self.pieces[f.name] = out

    def _sections(self, f):
        """Stretches between roof steps and neighbours: (x0, x1, height of the neighbour in front or None)."""
        cuts = [0., *f.steps(), *[v for a, b, _ in f.behind if b - a > 1.2 for v in (a, b)], f.width]
        cuts = sorted(cuts)
        steady = [cuts[0]]
        for c in cuts[1:]:
            if c - steady[-1] > .7:
                steady.append(c)
            elif c == f.width:
                steady[-1] = c
        if steady[0] != 0.:
            steady[0] = 0.
        return [(a, b, f.covered((a + b) / 2.)) for a, b in zip(steady, steady[1:])]

    def _share(self, f, entries):
        """Front widths: given ones stay, the others share the rest, joints move onto the roof steps."""
        entries = [dict(style=e) if isinstance(e, str) else dict(e) for e in entries]
        fixed = sum(e.get("w", 0.) for e in entries)
        free = [e for e in entries if not e.get("w")]
        if free:
            each = (f.width - fixed) / len(free)
            if each < 1.:
                self.notes.append(f"{f.name}: fronts are wider than the wall ({fixed:.1f} of {f.width:.1f} m)")
                each = 1.
            for e in free:
                e["w"] = each
        k = f.width / sum(e["w"] for e in entries)
        if free or abs(k - 1.) > .15:
            pass
        xs = [0.]
        for e in entries:
            xs.append(xs[-1] + e["w"] * k)
        xs[-1] = f.width
        for step in f.steps():
            i = min(range(len(xs)), key=lambda i: abs(xs[i] - step))
            if abs(xs[i] - step) < 1.7 and 0 < i < len(xs) - 1:
                xs[i] = step
        out = []
        for e, a, b in zip(entries, xs, xs[1:]):
            inner = [s for s in f.steps() if a + .8 < s < b - .8]
            if inner and e.get("style") not in WHOLE and not e.get("across"):
                self.notes.append(f"{f.name}: the roof steps at {', '.join('%.1f' % s for s in inner)} m, inside a front ({a:.1f} to {b:.1f} m): split there")
            parts = [a, *inner, b] if not e.get("across") else [a, b]
            wide = max(range(len(parts) - 1), key=lambda i: parts[i + 1] - parts[i])
            for i, (p, q) in enumerate(zip(parts, parts[1:])):
                e2 = dict(e)
                if i != wide and e.get("style") not in LARGE:
                    e2.update(door=False, sign=None, blade=None, bench=None)
                out.append((p, q, e2))
        return out

    def _quiet(self, f, x0, x1, level):
        """Sides and backs. Modern buildings keep their own face all round."""
        w = x1 - x0
        k = self.building_kind
        if k in ("loft", "office", "glass", "deck") and w > 5.:
            return [(x0, x1, dict(self.row.get("fronts", {}), style=k, **self.row.get("back", {})))]
        if k == "hall" and w > 5. and level > 1:
            return [(x0, x1, dict(style="hall"))]
        e = dict(style="plain", **self.row.get("back", {}))
        if k in WHOLE:
            e.setdefault("scheme_of", k)
        if w < 2.6:
            e["windows"] = False
        else:
            e.setdefault("service", self.chance(f.name, x0, "service") < .55 and level == 1)
            if self.chance(f.name, x0, "vine") < .3 and w > 6.:
                e.setdefault("vine", True)
        return [(x0, x1, e)]

    def _street(self, f, x0, x1, level, before):
        """Splits a street wall into fronts."""
        L = x1 - x0
        k = self.building_kind
        common = dict(self.row.get("fronts", {}))
        if k in WHOLE:
            return [(x0, x1, dict(common, style=k))]
        n = max(1, int(round(L / 7.3)))
        while n > 1 and L / n < 5.1:
            n -= 1
        shares = [1. + .28 * (self.chance(f.name, x0, "w", i) - .5) for i in range(n)]
        xs = [x0]
        for s in shares:
            xs.append(xs[-1] + L * s / sum(shares))
        xs[-1] = x1
        out = []
        for i, (a, b) in enumerate(zip(xs, xs[1:])):
            e = dict(common)
            corner = None
            if a < .1:
                corner = self._round_the_corner(f, left=True)
            elif b > f.width - .1 and (n > 1 or x0 > .1):
                corner = self._round_the_corner(f, left=False)
            if corner and "style" not in e:
                e["like"] = corner
                e["door"] = False
                e["blade"] = e["bench"] = False
            out.append((a, b, e))
        return out

    def _round_the_corner(self, f, left):
        """A shop on a street corner has one face on both streets."""
        turn, other = (f.turn_left, f.left) if left else (f.turn_right, f.right)
        if turn < math.radians(20) or other is None or other.name not in self.pieces or not other.street:
            return None
        pieces = self.pieces[other.name]
        if not pieces:
            return None
        k = -1 if left else 0
        p = pieces[k]
        if p.spec.do == "plain" or p.spec.do in WHOLE:
            return None
        return f"{other.name}.{k}"

    # settings ----------------------------------------------------------------------------
    def _piece(self, f, x0, x1, entry, level, i, given=False):
        key = (f.name, i)
        w = x1 - x0
        if entry.get("like"):
            src = self._source(entry["like"])
            if src is None:
                raise SystemExit(f"{self.slug} {f.name}: nothing to copy at {entry['like']!r}")
            base = {k: v for k, v in src.spec.items() if k not in PLACE}
            base.update({k: v for k, v in entry.items() if k != "like"})
            base["family"] = src.spec.get("family") or src.key
            entry = base
        profile = self._profile(f, x0, x1)
        roof = max(y for _, y in profile)
        ground = f.pavement(min(f.width, max(0., (x0 + x1) / 2.)))
        high = roof - ground
        if not entry.get("style"):
            entry["style"] = self._style(f, w, high, key)
        style = entry["style"]
        if style == "plain":
            for k, v in self.schemes.get(entry.get("scheme_of"), {}).items():
                if k in ("wall", "trim", "finish"):
                    entry.setdefault(k, v)
            entry.setdefault("wall", self.side)
        scheme = self.schemes.setdefault(style, {}) if style in LARGE or style == "hall" else {}
        for k, v in scheme.items():
            entry.setdefault(k, v)
        if style not in STYLES:
            raise SystemExit(f"{self.slug} {f.name}: no style {style!r}. There are: {', '.join(sorted(STYLES))}")
        base = {**STYLES[style], **entry}
        s = Spec()
        near = self._near(f)
        for k, v in base.items():
            if isinstance(v, list):
                avoid = near.get(k, ())
                v = self.pick(v, (*key, k), avoid)
            s[k] = v
        if style in LARGE or style == "hall":
            # A large building has one face all round: the first wall decides.
            for k in ("wall", "trim", "wood", "metal", "leaf", "rail", "finish"):
                if s.get(k) is not None:
                    scheme.setdefault(k, s[k])
        if f"{f.name}.{i}" in self.row.get("no_door", ()):
            s.door = False
        s.level = level
        s.profile, s.roof = profile, roof
        lowest = f.lowest(x0, x1)
        s.foot = lowest - .7
        self._place(f, x0, x1, s, x0 + w * (.5 if s.door in (None, False) else s.door))
        s.fall = self._fall(f, x0, x1)
        if s.crown:
            s.setdefault("parapet", CROWNS[s.crown][1])
            if style == entry.get("style") and "parapet" not in entry and s.do == "front":
                s.parapet = round(s.parapet + .42 * self.chance(*key, "parapet"), 2)
        else:
            s.setdefault("parapet", TOPS.get(s.do) or .5)
        if s.do == "front":
            self._numbers(s, w)
        if s.do != "plain":
            self._dress(f, s, w, key, level, given)
        p = Piece(f, x0, x1, s)
        p.key = f"{f.name}.{i}"
        s.setdefault("family", p.key if s.do != "plain" and style not in LARGE else f"{style} {s.wall}")
        self.used["wall"].append(s.wall)
        self.used["style"].append(style)
        if s.cloth:
            self.used["cloth"].append(s.cloth)
        return p

    def _place(self, f, x0, x1, s, x):
        """Puts the shop floor on the pavement at x along the wall."""
        near = [f.pavement(min(f.width, max(0., x + d)), .55) for d in (-.5, 0., .5)]
        s.y0 = max(near) + .03

    def _profile(self, f, x0, x1):
        """The roof line behind a front: corner points (x, y) from left to right."""
        pts = []
        for w, j, k in zip(f.walls, f.joints, f.joints[1:]):
            a, b = max(j, x0), min(k, x1)
            if b - a < .02:
                continue
            for x in (a, b):
                pts.append((round(x - x0, 3), round(w.roof(min(max(x - j, 0.), w.width)), 3)))
        clean = [pts[0]]
        for p in pts[1:]:
            if abs(p[0] - clean[-1][0]) > .02 or abs(p[1] - clean[-1][1]) > .02:
                clean.append(p)
        clean[0], clean[-1] = (0., clean[0][1]), (x1 - x0, clean[-1][1])
        return clean

    def _fall(self, f, x0, x1):
        """How steeply the roof drops towards the wall (metres per metre), 0 for flat roofs."""
        c = f.cell((x0 + x1) / 2.)
        x, z = f.at((x0 + x1) / 2.)
        return round(c.height(x, z) - c.height(x + f.nx, z + f.nz), 4)

    def _near(self, f):
        """What the fronts next door already have."""
        used = self.used
        return dict(wall=used["wall"][-3:], wood=used.setdefault("wood", [])[-1:], cloth=used["cloth"][-3:], crown=used.setdefault("crown", [])[-1:])

    def _style(self, f, w, high, key):
        """A style for a front that has none: never the one next door, rarely one twice."""
        last = self.used["style"]
        if high < 6.2:
            options = ["painted", "white", "segment", "lintel", "cafe"]
        else:
            options = ["lintel", "hood", "painted", "segment", "stucco", "buff", "white"]
            if w > 6.4:
                options += ["stone20s"]
            if w > 5.8 and high > 8.8:
                options += ["arcade"]
            if w > 6. and 8. < high < 12.:
                options += ["deco"]
        twice = {s for s in last if last.count(s) > 1 or s in ("arcade", "deco", "cafe")}
        return self.pick(options, (*key, "style"), set(last[-2:]) | twice)

    def _numbers(self, s, w):
        """Storeys and heights of an everyday front."""
        H = s.roof - s.y0
        down = CROWNS[s.crown][0]
        if s.floors is None:
            if H < 6.2:
                s.floors = 1
            else:
                U = H - down - 4.18
                n = 1 if s.tall and U < 5.6 else max(1, int(round(U / (3.7 if s.tall else 3.4))))
                s.floors = n + 1
        if s.floors == 1:
            s.setdefault("belt_h", .8)
            s.setdefault("shop_h", max(2.55, min(3.5, H - down - s.belt_h - .1)))
        elif H < 7.4:
            s.setdefault("belt_h", .85)
            s.setdefault("shop_h", 2.9)
        if s.group and s.win and w < 5.6:
            s.group = min(s.group, 2)
        if w < 4.2 and s.do == "front":
            s.group = 1

    def _dress(self, f, s, w, key, level, given):
        """Fills in the small friendly things a row does not mention."""
        c = lambda *k: self.chance(*key, *k)  # noqa: E731
        used = self.used
        if s.awning and s.awning != "steel" and s.cloth is None:
            s.cloth = self.pick(CLOTHS, (*key, "cloth"), used["cloth"][-3:])
        used.setdefault("wood", []).append(s.wood)
        used.setdefault("crown", []).append(s.crown)
        if level < 2:
            return
        called = self.names.get(f"{key[0]}.{key[1]}")
        if called:
            s.names = [(t, name) for t, name, _ in called]
            if s.do not in LARGE:
                s.sign, s.sign_on = called[0][1], "board" if s.do == "front" else "wall"
                food = [q for q in ("cup", "loaf", "rabbit", "bicycle", "note", "flower") if q not in used["picture"][-3:]]
                s.blade = called[0][2] or self.pick(food, (*key, "blade"))
                used["picture"].append(s.blade)
        elif s.do in ("front", "arcade", "deco", "cafe") and not s.like_:
            if s.sign is None and s.blade is None and c("sign") < .42 and w > 4.5:
                left = [q for q in WORDS if q not in used["word"]]
                if left:
                    s.sign = self.pick(left, (*key, "word"))
            if s.sign:
                used["word"].append(s.sign)
                s.setdefault("sign_on", "board" if s.do in ("front",) else "wall")
            if s.blade is None and c("blade") < (.8 if level == 3 else .5):
                hint = PICTURE_OF.get(s.sign)
                s.blade = hint or self.pick([p for p in PICTURES if p not in used["picture"]] or list(PICTURES), (*key, "blade"))
            if s.blade:
                used["picture"].append(s.blade)
        if s.plants is None:
            q = c("plants")
            s.plants = "topiary" if q < .28 else ("box",) if q < .5 else ("pot", "tub") if q < .8 else False
        if s.lamps is None:
            s.lamps = "goose" if s.shop in ("brick", "steel") and s.sign else "lantern" if c("lamps") < .6 else "none"
        if s.flowers is None and s.do == "front":
            s.flowers = 2 if c("flowers") < .45 else False
        if s.shutters is None and s.style in ("segment", "lintel", "white") and not (s.group and s.group > 1) and s.do == "front":
            s.shutters = self.pick(["petrol", "forest", "oxblood", "plum"], (*key, "shutters")) if c("shut") < .4 else False
        if s.bench is None and level == 3:
            s.bench = c("bench") < .3
        if s.course is None and s.style in ("hood", "lintel"):
            s.course = "spring" if s.style == "hood" and c("course") < .6 else "sill" if c("course") < .5 else False

    # joints ----------------------------------------------------------------------------------
    def _join(self, f):
        """Decides for both ends of every piece whether mouldings run round the corner."""
        pieces = self.pieces[f.name]
        for i, p in enumerate(pieces):
            p.mitre, p.butt = [0., 0.], [False, False]
            for side in (0, 1):
                inner = pieces[i - 1] if side == 0 and i else pieces[i + 1] if side == 1 and i + 1 < len(pieces) else None
                if inner:
                    p.butt[side] = inner.top >= p.top - .011
                    continue
                turn, other = (f.turn_left, f.left) if side == 0 else (f.turn_right, f.right)
                if other is None or not self.pieces.get(other.name):
                    continue
                q = self.pieces[other.name][-1 if side == 0 else 0]
                if turn > .03 and abs(p.top - q.top) < .02 and p.spec.family == q.spec.family:
                    p.mitre[side] = math.tan(min(turn, 1.9) / 2.)
                elif turn < -.03:
                    p.butt[side] = True
                else:
                    p.butt[side] = q.top > p.top + .01 or (abs(q.top - p.top) <= .01 and (q.key > p.key))

    # drawing -----------------------------------------------------------------------------------
    def piece_thrift(self, s):
        """How much detail a front leaves out: 0 all of it, 3 most. Main Street keeps real window reveals (at most 2)."""
        t = self.thrift + (3 - s.level) + s.get_("thrift", 0)
        return max(0, min(2 if s.level == 3 else 3, t))

    def front(self, mesh, piece, low):
        f, x0 = piece.facade, piece.x0
        return Front(mesh, f.at(piece.x1), f.at(piece.x0), self.site.pos, low=low, ground=lambda x: f.pavement(min(f.width, max(0., x0 + x)), .5),
                     mitre=tuple(piece.mitre), butt=tuple(piece.butt), key=f"{self.slug}|{self.seed}|{piece.key}",
                     thrift=self.piece_thrift(piece.spec))

    def draw(self, low=False):
        mesh = Mesh()
        self.solids, self.doors, self.parts = [], [], []
        for f in self.site.facades:
            for p in self.pieces[f.name]:
                s = p.spec
                if s.skip:
                    continue
                at = mesh.triangles
                # The floor of a front follows its real door: draw once on a scratch mesh, then move the floor there.
                if s.do != "plain" and not s.fixed_floor:
                    trial = self.front(Mesh(), p, True)
                    RECIPES[s.do](trial, Spec(s))
                    if trial.doors and s.do not in LARGE and not s.like_y:
                        self._place(f, p.x0, p.x1, s, p.x0 + trial.doors[0][0])
                front = self.front(mesh, p, low)
                front.join = self.join
                RECIPES[s.do](front, Spec(s))
                front.finish()
                for x, y in front.doors:
                    wx, wz = f.at(p.x0 + x, .55)
                    self.doors.append((p.key, wx, y, wz, y - f.pavement(p.x0 + x, .55)))
                for a, b, out, h in front.solids:
                    self.solids.append(self._solid(f, p.x0 + a, p.x0 + b, out, h))
                self.parts.append((p.key, s.style, mesh.triangles - at))
        at = mesh.triangles
        self._steps(mesh, low)
        self.parts.append(("steps", "", mesh.triangles - at))
        at = mesh.triangles
        self._roofs(mesh, low)
        self.parts.append(("roofs", "", mesh.triangles - at))
        return mesh

    def _solid(self, f, a, b, out, h):
        """A box for the collision hull: centre, half sizes and turn in degrees, local to the model."""
        x, z = f.at((a + b) / 2., out / 2.)
        y = f.pavement(min(f.width, max(0., (a + b) / 2.)), .5)
        r = lambda v: round(float(v), 2)  # noqa: E731
        return dict(at=[r(x - self.site.pos[0]), r(y + h / 2.), r(z - self.site.pos[2])], size=[r(b - a), r(h), r(out)], turn=r(-math.degrees(math.atan2(f.dz, f.dx))))

    # roofs ------------------------------------------------------------------------------------------
    @property
    def coarse(self):
        """The same block with its small roofs left out, for the far model."""
        if self._coarse is None:
            big = len(self.site.cells) > 5 and not self.row.get("cells")
            self._coarse = fs.Site(self.slug, smooth=self.row.get("smooth"), least=max(60., .035 * self.site.foot.area)) if big else self.site
        return self._coarse

    def _steps(self, mesh, low):
        """Walls between a higher and a lower roof of the same block."""
        for k, w in enumerate((self.coarse if low else self.site).steps):
            m = w.at(w.width / 2.)
            mine = [w.cell.height(*w.at(x)) for x in (0., w.width)]
            theirs = [w.lower.height(*w.at(x)) for x in (0., w.width)]
            up = sum(mine) / 2. - sum(theirs) / 2.
            if up < .06 or w.width < .15 or low and up < .5:
                continue
            wall = self.row.get("step") or self.side
            if not w.cell.flat and (not w.lower.flat or up < .8):
                front = Front(mesh, w.a, w.b, self.site.pos, low=low, key=f"{self.slug}|step|{k}")
                front.poly(((0., theirs[0] - .05, 0.), (w.width, theirs[1] - .05, 0.), (w.width, mine[1], 0.), (0., mine[0], 0.)), wall if up > 1. else self.roof_tile, light=.85)
                continue
            s = Spec(STYLES["plain"], do="plain", style="plain", wall=wall, trim=self.pick(["stone", "bisque"], ("steptrim",)), level=1, roof=max(mine), profile=[(0., mine[0]), (w.width, mine[1])],
                     y0=min(theirs), foot=min(theirs), from_=min(theirs), parapet=.3 if up > .5 else .16, windows=up > 3.1 and w.width > 4., step=True, fall=0.)
            front = Front(mesh, w.a, w.b, self.site.pos, low=low, ground=lambda x: -99., mitre=(0., 0.), butt=(True, True), key=f"{self.slug}|step|{k}", thrift=3)
            front.join = self.join
            RECIPES["plain"](front, s)
            front.finish()

    @property
    def roof_tile(self):
        """What pitched roofs are covered with: tin, slate or tile."""
        return self.row.get("roof", {}).get("tile") or self.pick(["tin", "slate", "tin", "tile"], ("tile",))

    def _roof_colour(self, i, cell):
        options = self.row.get("roof", {}).get("colours") or ["roof", "roof_warm", "roof_rose", "roof_moss"]
        return self.pick(options, ("roof", i), self.roof_used[-1:])

    def _roofs(self, mesh, low):
        site, self.roof_used = self.coarse if low else self.site, []
        roof = self.row.get("roof", {})
        for i, cell in enumerate(site.cells):
            colour = self._roof_colour(i, cell)
            self.roof_used.append(colour)
            slope = math.hypot(cell.plane[0], cell.plane[1])
            if slope > .17:
                self._slope(mesh, cell, self.roof_tile, low)
                continue
            self._deck(mesh, cell, colour, low)
        self._units(mesh, low)

    def _deck(self, mesh, cell, colour, low):
        """A flat roof: soft shade along its edges, large ones laid in fields of two tones with low seams."""
        poly = cell.poly
        x0, y0, z0 = self.site.pos
        t = self.site.turn
        c, s = math.cos(t), math.sin(t)
        away = lambda p, back=False: shapely.transform(p, lambda q: np.column_stack([q[:, 0] * c + q[:, 1] * s, -q[:, 0] * s + q[:, 1] * c] if not back else [q[:, 0] * c - q[:, 1] * s, q[:, 0] * s + q[:, 1] * c]))  # noqa: E731
        inner = poly.buffer(-1.1, join_style="mitre")
        areas = [(poly, None, colour)]
        if not low and not inner.is_empty and inner.area > 12.:
            inner = inner.simplify(.3)
            areas = [(shapely.set_precision(poly.difference(inner), .001), poly, colour), (inner, None, colour)]
            b = away(poly).bounds
            long = 0 if b[2] - b[0] >= b[3] - b[1] else 1
            n = int(round((b[2 + long] - b[long]) / 15.))
            if n > 1 and cell.flat:
                areas.pop()
                other = mix(colour, "trim", .22)
                for i in range(n):
                    lo, hi = (b[long] + (b[2 + long] - b[long]) * k / n for k in (i, i + 1))
                    strip = away(box(lo, b[1], hi, b[3]) if long == 0 else box(b[0], lo, b[2], hi), True)
                    areas.append((inner.intersection(strip), None, other if i % 2 else colour))
                    if i:
                        seam = away(LineString([(lo, b[1]), (lo, b[3])] if long == 0 else [(b[0], lo), (b[2], lo)]), True).intersection(poly.buffer(-.4))
                        for q in getattr(seam, "geoms", [seam]):
                            if q.length > 2.:
                                self._seam(mesh, *q.coords[0], *q.coords[-1], cell.height(*q.coords[0]), mix(colour, "recess", .3))
        for area, edge, tint in areas:
            for tri in flat_triangles(area):
                pts = []
                for x, z in tri:
                    light = 1.03
                    if edge is not None and edge.exterior.distance(Point(x, z)) < .3:
                        light = .76
                    pts.append(((x - x0, cell.height(x, z), z - z0), light))
                face(mesh, [p for p, _ in pts], tint, lights=[l for _, l in pts], up=True)

    def _seam(self, mesh, xa, za, xb, zb, y, colour, w=.16, h=.13):
        """A low rounded ridge across a roof."""
        L = math.hypot(xb - xa, zb - za)
        nx, nz = -(zb - za) / L * w, (xb - xa) / L * w
        x0, _, z0 = self.site.pos
        a, b = (xa - x0, y + h, za - z0), (xb - x0, y + h, zb - z0)
        for k in (-1, 1):
            c, d = (a[0] + nx * k, y, a[2] + nz * k), (b[0] + nx * k, y, b[2] + nz * k)
            face(mesh, [a, b, d], colour, lights=[1.1, 1.1, .8], up=True)
            face(mesh, [a, d, c], colour, lights=[1.1, .8, .8], up=True)

    def _slope(self, mesh, cell, tile, low):
        """A pitched roof with standing seams or tiles."""
        a, b, _ = cell.plane
        g = math.hypot(a, b)
        d = (a / g, b / g)
        x0, y0, z0 = self.site.pos
        pitch = .52 if tile == "tin" else .3
        for tri in flat_triangles(cell.poly):
            pts = [(x - x0, cell.height(x, z), z - z0) for x, z in tri]
            uv = [((-x * d[1] + z * d[0]) / pitch, (x * d[0] + z * d[1]) / 3.) for x, z in tri]
            face(mesh, pts, tile, kind=FLUTE, uv=uv, lights=[1.05] * 3, up=True)

    def _units(self, mesh, low):
        """Machines, stair rooms and skylights: where the City block has bumps, and a few more."""
        site = self.site
        roof = self.row.get("roof", {})
        spots = []
        for wx, wz, w, d, h in site.units:
            cell = next((c for c in site.cells if c.poly.contains(Point(wx, wz))), None)
            if cell is not None and cell.flat:
                spots.append((wx, wz, min(w, 6.), min(d, 6.), min(max(h, 1.), 3.4), "stair" if w * d > 7. and h > 1.7 else "unit", cell))
        want = roof.get("units", 1.)
        flat = [c for c in site.cells if c.flat]
        for i, cell in enumerate(flat):
            room = cell.poly.buffer(-2.)
            if room.is_empty:
                continue
            have = sum(1 for s in spots if s[6] is cell)
            n = min(int(round(want * min(4., cell.poly.area / 150.))) - have, int(12 * want) - len(spots))
            n = max(n, 1 - have if want and cell.poly.area > 60. else 0)
            b = room.bounds
            for k in range(n):
                for attempt in range(40):
                    x = b[0] + (b[2] - b[0]) * self.chance("unit", i, k, attempt, "x")
                    z = b[1] + (b[3] - b[1]) * self.chance("unit", i, k, attempt, "z")
                    kind = ["unit", "skylight", "unit", "vent"][int(self.chance("unit", i, k, "kind") * 4)]
                    w, d, h = dict(unit=(2.3, 1.7, 1.25), skylight=(2.6, 1.7, .55), vent=(.8, .8, .9))[kind]
                    q = 1. + .25 * (self.chance("unit", i, k, "size") - .5)
                    if room.contains(Point(x, z)) and all(math.hypot(x - s[0], z - s[1]) > (s[2] + s[3]) / 2. + 2. for s in spots):
                        spots.append((x, z, w * q, d * q, h * q, kind, cell))
                        break
        for n, (x, z, w, d, h, kind, cell) in enumerate(spots):
            self._unit(mesh, low, n, x, z, w, d, cell.height(x, z), h, kind)
        for g in roof.get("terraces", []):
            self._terrace(mesh, low, g)

    def sides(self, mesh, x, z, w, d, low, key, turn=None):
        """Four fronts round a rectangle on a roof: south-ish, east-ish, north-ish, west-ish."""
        t = self.site.turn if turn is None else turn
        c, s = math.cos(t), math.sin(t)
        at = lambda u, v: (x + u * c - v * s, z + u * s + v * c)  # noqa: E731
        ring = [at(-w / 2., -d / 2.), at(w / 2., -d / 2.), at(w / 2., d / 2.), at(-w / 2., d / 2.)]
        return [Front(mesh, a, b, self.site.pos, low=low, mitre=(1., 1.), key=f"{self.slug}|{key}|{i}") for i, (a, b) in enumerate(zip(ring, ring[1:] + ring[:1]))]

    def lid(self, mesh, x, z, w, d, y, colour, light=1.05, turn=None):
        t = self.site.turn if turn is None else turn
        c, s = math.cos(t), math.sin(t)
        x0, _, z0 = self.site.pos
        pts = [(x + u * c - v * s - x0, y, z + u * s + v * c - z0) for u, v in ((-w / 2., -d / 2.), (w / 2., -d / 2.), (w / 2., d / 2.), (-w / 2., d / 2.))]
        face(mesh, pts[:3], colour, lights=[light] * 3, up=True)
        face(mesh, [pts[0], pts[2], pts[3]], colour, lights=[light] * 3, up=True)

    def _unit(self, mesh, low, n, x, z, w, d, y, h, kind):
        if low and kind in ("vent", "skylight"):
            return
        fronts = self.sides(mesh, x, z, w, d, low, f"unit{n}")
        if kind == "stair":
            wall = self.row.get("step") or self.side
            for i, f in enumerate(fronts):
                f.ground = lambda _: y
                f.sheet(0., f.width, y - .1, y + h, 0., wall, 2)
                f.moulding(0., f.width, [(0., y + h - .1), (.1, y + h - .1), (.1, y + h + .06), (0., y + h + .1)], "stone", crease=10.)
                if i == 0 and f.width > 1.4 and not low:
                    f.door(f.width / 2., 1., y, 2.1, .02, "petrol", glass=False, key="stair")
                    f.gooseneck(f.width / 2., y + 2.4, out=.4)
            self.lid(mesh, x, z, w, d, y + h + .1, "roof_warm")
        elif kind == "skylight":
            for f in fronts:
                f.sheet(0., f.width, y - .05, y + h * .6, 0., "stone")
            t = self.site.turn
            c, s = math.cos(t), math.sin(t)
            x0, _, z0 = self.site.pos
            q = lambda u, v, yy: (x + u * c - v * s - x0, yy, z + u * s + v * c - z0)  # noqa: E731
            top, mid = y + h * .6, y + h * 1.7
            ends = (q(-w / 2., 0., mid), q(w / 2., 0., mid))
            for v in (-1, 1):
                a, b = q(-w / 2., v * d / 2., top), q(w / 2., v * d / 2., top)
                face(mesh, [a, b, ends[1]], "amber", kind=4, uv=[(0., .46), (1., .46), (1., .05)], room=.3, up=True)
                face(mesh, [a, ends[1], ends[0]], "amber", kind=4, uv=[(0., .46), (1., .05), (0., .05)], room=.3, up=True)
            for u, e in ((-1, ends[0]), (1, ends[1])):
                face(mesh, [q(u * w / 2., -d / 2., top), q(u * w / 2., d / 2., top), e], "stone", up=False)
        elif kind == "vent":
            f = fronts[0]
            f.tube(f.width / 2., -d / 2., y - .05, y + h * .7, .2, .2, "tin", 7)
            f.cone(f.width / 2., y + h * .7 + .22, -d / 2., .04, .34, -.22, "tin", 7)
        else:
            for i, f in enumerate(fronts):
                f.ground = lambda _: y
                if low:
                    f.sheet(0., f.width, y - .05, y + h, 0., "unit")
                    continue
                f.moulding(0., f.width, [(.0, y - .05), (.0, y + h - .1), (-.07, y + h)], "unit", crease=70., caps=False)
                k = (h - .4) / .16
                f.poly(((.16, y + .2, .015), (f.width - .16, y + .2, .015), (f.width - .16, y + h - .22, .015), (.16, y + h - .22, .015)), "unit_dark" if i % 2 else "unit",
                       FLUTE, mapping=((0., .5), (0., .5), (k, .5), (k, .5)))
            self.lid(mesh, x, z, w - .14 if not low else w, d - .14 if not low else d, y + h, "unit")
            if not low:
                r = min(w, d) * .34
                for u in ((-w * .25, w * .25) if w > 1.9 and self.thrift < 2 else (0.,)):
                    t = self.site.turn
                    cx, cz = x + u * math.cos(t), z + u * math.sin(t)
                    x0, _, z0 = self.site.pos
                    ring = [(cx + r * math.cos(math.tau * i / 9) - x0, y + h + .02, cz + r * math.sin(math.tau * i / 9) - z0) for i in range(9)]
                    for i in range(1, 8):
                        face(mesh, [ring[0], ring[i], ring[i + 1]], "unit_dark", up=True)

    def _terrace(self, mesh, low, g):
        """A roof garden: timber deck, planters, chairs and warm bulbs. g: at [x, z] world, size [w, d]."""
        x, z = g["at"]
        w, d = g.get("size", (6., 4.5))
        cell = next((c for c in self.site.cells if c.poly.contains(Point(x, z))), None)
        if cell is None:
            self.notes.append(f"terrace at {x}, {z} is not on this roof")
            return
        y = cell.height(x, z) + .12
        turn = g.get("turn")
        for f in self.sides(mesh, x, z, w, d, low, "terrace", turn):
            f.sheet(0., f.width, y - .15, y, 0., "cedar", light=.8)
        self.lid(mesh, x, z, w, d, y, "c99763", turn=turn)
        if low:
            return
        fronts = self.sides(mesh, x, z, w, d, low, "terrace", turn)
        for i, f in enumerate(fronts):
            f.ground = lambda _: y
            f.mitre = (0., 0.)
            if i in (0, 2):
                for q in (.2, .8):
                    f.planter(f.width * q, "box", out=-.4, key=("t", i, q))
            for q in (.06, .94):
                f.tube(f.width * q, -.12, y, y + 2.5, .035, .035, "walnut", 4)
            f.string_lights((f.width * .06, y + 2.45, -.12), (f.width * .94, y + 2.45, -.12), sag=.28, n=8)
        f = fronts[0]
        f.cafe_set(f.width / 2., -d / 2., cloth=g.get("cloth", "coral_cloth"), umbrella=True)


PLACE = ("y0", "foot", "roof", "profile", "floors_", "level", "fall", "st", "belt", "bays_", "door_y", "bench", "plants")


def flat_triangles(area):
    """Triangles (x, z) of a polygon with holes, without needles."""
    out = []
    for p in getattr(area, "geoms", [area]):
        if p.geom_type != "Polygon" or p.area < .01:
            continue
        for t in shapely.constrained_delaunay_triangles(orient(p, 1.)).geoms:
            if t.area > 1e-4:
                out.append(list(t.exterior.coords)[:3])
    return out


def face(mesh, pts, colour, *, kind=PAINT, lights=None, uv=None, room=0., up=None):
    """One triangle in model coordinates. up=True turns it to look upwards."""
    a, b, c = (np.array(p, float) for p in pts)
    n = np.cross(b - a, c - a)
    size = np.linalg.norm(n)
    if size < 1e-8:
        return
    lights = list(lights or [1.] * 3)
    uv = list(uv or [(.5, .5)] * 3)
    pts = list(pts)
    n = n / size
    if up and n[1] < 0.:
        pts, lights, uv, n = pts[::-1], lights[::-1], uv[::-1], -n
    start = len(mesh.pos)
    mesh.pos.extend(tuple(float(v) for v in p) for p in pts)
    mesh.nrm.extend([tuple(n)] * 3)
    mesh.col.extend(tone(hexa(colour), round(l, 2)) for l in lights)
    mesh.uv.extend(uv)
    mesh.uv2.extend([(kind / 16., room)] * 3)
    mesh.idx.extend((start, start + 1, start + 2))


# --- output -------------------------------------------------------------------------------------------

def build(slug, row, out=OUT, quiet=False):
    b = Building(slug, row)
    out.mkdir(parents=True, exist_ok=True)
    near = b.draw(False)
    off = [k for k, _, _, _, gap in b.doors if not -.12 <= gap <= .3]
    if off:                                  # no door that hangs in the air or is buried: a shop window there
        b = Building(slug, dict(row, no_door=off))
        near = b.draw(False)
    limit = b.budget + 500 * sum(map(len, b.names.values()))      # letters do not take detail away
    while near.triangles > limit and b.thrift < 3:
        b.thrift += 1
        near = b.draw(False)
    doors, solids, parts = b.doors, b.solids, b.parts
    size = glb.write(out / f"{slug}.glb", [near.glb_mesh(slug)], material_name="frontage")
    far = b.draw(True)
    for b.join in (2, 3, 4, 6, 9, 14):
        if far.triangles <= 700:
            break
        far = b.draw(True)
    far_parts = b.parts
    far_size = glb.write(out / f"{slug}_lod1.glb", [far.glb_mesh(slug + "_lod1")], material_name="frontage")
    pos = b.site.pos
    big = max(f.width for f in b.site.facades)
    centre = b.site.foot.representative_point()
    top = max(p[1] for p in near.pos)
    row_out = dict(id=slug, massing_slug=slug, model=f"res://assets/v3/heroes/{slug}.glb", lod1=f"res://assets/v3/heroes/{slug}_lod1.glb",
                   style=dict(office="office", glass="office", loft="brown_brick").get(b.building_kind, "mercantile"),
                   reference="December frontage kit", anchor_xz=[round(centre.x, 2), round(centre.y, 2)], position=pos, height_m=round(top, 2),
                   area_m2=round(b.site.foot.area, 1), anchor_in_footprint=True, triangles=near.triangles, bytes=size, court_square=True)
    info = dict(slug=slug, triangles=near.triangles, triangles_far=far.triangles, bytes=size, bytes_far=far_size, longest_wall=round(big, 1),
                doors=[dict(front=k, at=[round(x, 2), round(y + pos[1], 2), round(z, 2)], above_pavement=round(gap, 3)) for k, x, y, z, gap in doors],
                solids=solids, row=row_out)
    json.dump(info, open(out / f"{slug}.json", "w"), indent=1)
    if not quiet:
        print(f"{slug}: {near.triangles} triangles near ({size // 1024} KB, thrift {b.thrift}), {far.triangles} far, {len(doors)} doors, {b.building_kind}")
        for n in dict.fromkeys(b.notes):
            print("   note:", n)
    b.parts, b.far_parts, b.info = parts, far_parts, info
    return b


def check(slug, out=OUT):
    """Measures the finished files, not the plan."""
    pos = np.array(fs.catalogue()[slug]["position"])
    info = json.load(open(out / f"{slug}.json"))
    said = []
    for d in info["doors"]:
        if not -.02 <= d["above_pavement"] <= .2:
            said.append(f"door of {d['front']} stands {d['above_pavement']:+.2f} m off the pavement")
    if info["triangles"] > 7000:
        said.append(f"near model has {info['triangles']} triangles (7000)")
    if info["triangles_far"] > 700:
        said.append(f"far model has {info['triangles_far']} triangles (700)")
    foot = fs.ground_rings(fs.catalogue()[slug])
    x0, z0, x1, z1 = foot.bounds
    cell = .4
    nx, nz = int((x1 - x0) / cell) + 1, int((z1 - z0) / cell) + 1
    lo = (x0 - pos[0], z0 - pos[2])
    city = fs.top_heights(fs.city_triangles(slug), *lo, nx, nz, cell)
    X, Z = np.meshgrid(x0 + (np.arange(nx) + .5) * cell, z0 + (np.arange(nz) + .5) * cell)
    inside = shapely.contains_xy(foot.buffer(-1.), X, Z) & (city > -50.)
    for name in (slug, slug + "_lod1"):
        mine = fs.top_heights(fs.read_glb(out / f"{name}.glb"), *lo, nx, nz, cell)
        gap = np.abs(mine - city)[inside]
        holes = float((mine[inside] < -50.).mean()) if inside.any() else 0.
        good = float((gap < .32).mean()) if inside.any() else 1.
        if holes > .001:
            said.append(f"{name}: {holes:.1%} of the roof is open")
        if name == slug:
            print(f"{slug}: {info['triangles']} / {info['triangles_far']} triangles, {len(info['doors'])} doors, {good:.0%} of the roof within 0.3 m of the City block (units and parapets count as different)")
    for s in said:
        print("   !", s)
    return said


# --- looking ----------------------------------------------------------------------------------------------

def ground_patch(site, path, margin=24.):
    """The real street in front of a building for the viewer: pavement, roads and quiet blocks for the neighbours."""
    mesh = Mesh()
    x0, z0, x1, z1 = site.foot.bounds
    x0, z0, x1, z1 = int(x0 - margin), int(z0 - margin), int(x1 + margin), int(z1 + margin)
    pos = site.pos
    roads = [(l.buffer(fs.WIDTHS.get(c, 7.) / 2., cap_style="flat")) for l, n, c in fs.roads() if l.distance(site.foot) < margin + 20.]
    road = shapely.unary_union(roads) if roads else Polygon()
    xs, zs = np.arange(x0, x1 + 1), np.arange(z0, z1 + 1)
    g = np.array([[site.ground(x, z) for x in xs] for z in zs])
    inner = site.foot.buffer(-.8)
    X, Z = np.meshgrid(xs[:-1] + .5, zs[:-1] + .5)
    on_road = shapely.contains_xy(road, X, Z)
    hidden = shapely.contains_xy(inner, X, Z)
    for j in range(len(zs) - 1):
        for i in range(len(xs) - 1):
            if hidden[j, i]:
                continue
            c = "7a6f74" if on_road[j, i] else ("cdbda6" if (i + j) % 2 else "c8b79f")
            p = [(xs[i + a] - pos[0], g[j + b, i + a] - pos[1], zs[j + b] - pos[2]) for a, b in ((0, 0), (0, 1), (1, 1), (1, 0))]
            face(mesh, [p[0], p[1], p[2]], c, up=True)
            face(mesh, [p[0], p[2], p[3]], c, up=True)
    for s, poly, b in fs.footprints():
        if s == site.slug or poly.distance(site.foot) > margin + 25.:
            continue
        h = b["position"][1] - pos[1]
        top = h + float(np.percentile(fs.city_triangles(s)[:, :, 1], 80))
        for q in getattr(poly, "geoms", [poly]):
            for ring in [orient(q.simplify(.4), 1.).exterior]:
                pts = list(ring.coords)
                for a, c in zip(pts, pts[1:]):
                    if math.dist(a, c) > .3:
                        f = Front(mesh, a, c, pos, low=True)
                        f.sheet(0., f.width, h - 2., top, 0., "c9b49c")
            for t in flat_triangles(q.simplify(.4)):
                face(mesh, [(x - pos[0], top, z - pos[2]) for x, z in t], "b09a86", up=True)
    glb.write(path, [mesh.glb_mesh("street")], material_name="street")


def views(b, count=6):
    """Cameras (name, eye, target, field of view) local to the model."""
    site, pos = b.site, b.site.pos
    out = []
    local = lambda x, y, z: (round(x - pos[0], 2), round(y, 2), round(z - pos[2], 2))  # noqa: E731
    streets = sorted([f for f in site.facades if f.street and f.width > 3.5], key=lambda f: (not f.main, -f.width))
    for f in streets:
        n = max(1, int(round(f.width / 24.)))
        away = min(max(f.road_distance, 9.), 15.)
        for i in range(n):
            x = f.width * (i + .5) / n
            ground = f.pavement(x, min(away, 12.))
            eye = f.at(x - 5., away)
            aim = f.at(x + 1.5, 0.)
            out.append((f"{f.name}_{i}", local(eye[0], ground + 2.4, eye[1]), local(aim[0], ground + 3.6, aim[1]), 62))
        eye, aim = f.at(-9., min(away, 10.)), f.at(f.width * .62, 0.)
        out.append((f"{f.name}_along", local(eye[0], f.pavement(0., 6.) + 2.3, eye[1]), local(aim[0], f.pavement(f.width / 2.) + 3.2, aim[1]), 60))
    x0, z0, x1, z1 = site.foot.bounds
    c = site.foot.centroid
    r = max(x1 - x0, z1 - z0)
    high = max(q.level for q in site.cells)
    f = streets[0] if streets else site.facades[0]
    for name, side, up in (("air", .5, .85), ("back", 2.7, .85)):
        a = math.atan2(f.nz, f.nx) + side
        out.append((name, local(c.x + r * 1.05 * math.cos(a), high + r * up, c.y + r * 1.05 * math.sin(a)), local(c.x, high * .5, c.y), 50))
    return out


def look(slug, row, hours, cams, size, out=OUT, name=None, plain=False, extra=(), street=True, low=False):
    b = build(slug, row, out)
    work = out / "work"
    work.mkdir(exist_ok=True)
    street_glb = work / f"{slug}_street.glb"
    if street and not street_glb.exists():
        ground_patch(b.site, street_glb)
    all_ = views(b)
    if cams:
        wanted = cams.split(",")
        all_ = [v for v in all_ if any(v[0] == w or v[0].startswith(w.rstrip("*")) and w.endswith("*") for w in wanted)]
    args = [str(fs.ROOT / "build/round-2026-12-21/view/view.sh"), name or f"frontage_{slug}", f"--model={out / (slug + ('_lod1' if low else '') + '.glb')}"]
    if street:
        args += [f"--model={street_glb}", "--ground=0"]
    for e in extra:
        args.append(f"--model={e}")
    for n, eye, aim, fov in all_:
        args.append("--cam=%s:%s>%s:%s" % (n, ",".join(map(str, eye)), ",".join(map(str, aim)), fov))
    args += [f"--hours={hours}", f"--size={size}"]
    print(" ".join(args[1:]) if plain else f"{len(all_)} cameras: {', '.join(v[0] for v in all_)}")
    print(subprocess.run(args, capture_output=True, text=True).stdout.strip())
    return b


def plan_picture(b, path):
    from PIL import Image, ImageDraw
    site = b.site
    x0, z0, x1, z1 = site.foot.buffer(9.).bounds
    k = min(1500. / (x1 - x0), 1100. / (z1 - z0))
    im = Image.new("RGB", (int((x1 - x0) * k), int((z1 - z0) * k)), (244, 236, 220))
    d = ImageDraw.Draw(im)
    at = lambda x, z: ((x - x0) * k, (z - z0) * k)  # noqa: E731
    for l, n, c in fs.roads():
        if l.distance(site.foot) < 40.:
            d.line([at(*p) for p in l.coords], fill=(206, 196, 186), width=int(fs.WIDTHS.get(c, 7.) * k))
    for s, p, _ in site.neighbours():
        for q in getattr(p, "geoms", [p]):
            d.polygon([at(*v) for v in q.exterior.coords], fill=(222, 208, 190))
    tint = [(196, 160, 130), (178, 186, 158), (204, 178, 130), (170, 178, 184), (190, 150, 150), (160, 170, 150)]
    for i, c in enumerate(site.cells):
        d.polygon([at(*v) for v in c.poly.exterior.coords], fill=tint[i % 6], outline=(90, 70, 70))
        r = c.poly.representative_point()
        d.text(at(r.x, r.y), f"{c.level:.1f}" if c.flat else f"slope {c.level:.1f}", fill=(40, 30, 40), anchor="mm", font_size=17)
    for f in site.facades:
        col = (190, 60, 40) if f.main else (220, 140, 30) if f.street else (110, 90, 100)
        for p in b.pieces[f.name]:
            if p.spec.hidden:
                d.line([at(*f.at(p.x0)), at(*f.at(p.x1))], fill=(150, 150, 150), width=3)
            else:
                d.line([at(*f.at(p.x0 + .15)), at(*f.at(p.x1 - .15))], fill=col, width=7)
        if f.width > 2.:
            m = f.at(f.width / 2., 3.1)
            d.text(at(*m), f"{f.name} {f.width:.0f} m", fill=col, anchor="mm", font_size=19)
            d.text(at(*f.at(.2, 1.1)), "0", fill=col, anchor="mm", font_size=14)
    im.save(path)


def plan(slug, row, out=OUT):
    b = Building(slug, row)
    site = b.site
    print(f"{slug}: base {site.pos[1]:.2f} m, {len(site.cells)} roofs, {site.foot.area:.0f} m2, taken for: {b.building_kind}; {site.fit:.0%} of the roof area fits the City block")
    print("wall    width  road (distance)             pavement along it         roofs                      fronts (x0-x1 style)")
    for f in site.facades:
        if f.width < 1.:
            continue
        ground = " ".join(f"{f.pavement(f.width * t):.2f}" for t in (0., .5, 1.))
        roofs = " | ".join(f"{w.roof(w.width / 2.):.1f} to {j:.1f}" for w, j in zip(f.walls, f.joints[1:]))
        fronts = ", ".join(f"{p.x0:.1f}-{p.x1:.1f} {'hidden' if p.spec.hidden else p.spec.style}{'/' + str(p.spec.wall) if not p.spec.hidden else ''}" for p in b.pieces[f.name])
        road = f"{f.road} ({f.road_distance:.0f} m)" if f.road else "-"
        print(f"{f.name:6}{f.width:6.1f}   {road:28}{ground:26}{roofs:27}{fronts}")
    for n in dict.fromkeys(b.notes):
        print("note:", n)
    work = out / "work"
    work.mkdir(parents=True, exist_ok=True)
    plan_picture(b, work / f"{slug}_plan.png")
    print("picture:", work / f"{slug}_plan.png")


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("what", choices=("plan", "build", "look", "check", "all", "styles", "names"))
    ap.add_argument("slugs", nargs="*")
    ap.add_argument("--rows", help="one row file instead of all in rows/")
    ap.add_argument("--auto", action="store_true", help="ignore rows and dress the building automatically")
    ap.add_argument("--seed", type=int, help="with --auto: another throw of the dice")
    ap.add_argument("--out", type=Path, default=OUT)
    ap.add_argument("--hours", default="10.5")
    ap.add_argument("--cams", help="camera names, a trailing * matches the beginning")
    ap.add_argument("--size", default="960x600")
    ap.add_argument("--name", help="folder name of the pictures")
    ap.add_argument("--with", dest="extra", action="append", default=[], help="another model for the viewer: PATH@x,y,z,deg")
    ap.add_argument("--far", action="store_true", help="look at the far model")
    ap.add_argument("--triangles", action="store_true", help="show where the triangles go")
    a = ap.parse_args()
    if a.what == "styles":
        for name, s in STYLES.items():
            print(f"{name:10}", ", ".join(f"{k}={v}" for k, v in s.items()))
        return
    if a.what == "names":
        write_names(a.slugs)
        return
    rows = {} if a.auto else all_rows(a.rows)
    slugs = a.slugs or (sorted(rows) if a.what in ("all", "build", "check") else [])
    bad = 0
    for slug in slugs:
        if slug not in fs.catalogue():
            raise SystemExit(f"no City building {slug}")
        row = dict(rows.get(slug, {}))
        if a.seed is not None:
            row["seed"] = a.seed
        if a.what == "plan":
            plan(slug, row, a.out)
        elif a.what == "look":
            look(slug, row, a.hours, a.cams, a.size, a.out, a.name, extra=a.extra, low=a.far)
        if a.what in ("build", "all"):
            b = build(slug, row, a.out)
            if a.triangles:
                for (k, s, n), (_, _, m) in zip(b.parts, b.far_parts):
                    print(f"   {k:10} {s:10} {n:5} {m:4}")
        if a.what in ("check", "all"):
            bad += len(check(slug, a.out))
    if a.what in ("check", "all"):
        print(f"{len(slugs)} buildings, {bad} remarks")


if __name__ == "__main__":
    main()
