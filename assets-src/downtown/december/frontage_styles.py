"""Recipes for the frontage kit: how a front is put together from the parts.

STYLES holds presets. Most of them use the recipe `front` (a shop below, windows
above, a crown on top) and only change its settings; a config row can change any
setting again. Bigger or odder buildings have a recipe of their own.

Add a recipe:

    from frontage_styles import recipe, STYLES
    @recipe("bank")
    def bank(f, s):          # f: Front (the wall and its parts), s: settings of this front
        ...
    STYLES["bank"] = dict(do="bank", wall=["stone"])

Numbers a recipe can rely on in `s` (local metres, y from the building's base):
    y0      shop floor: the pavement at the door of this front plus 3 cm
    foot    where the wall starts, always below the ground
    roof    roof deck behind the front;   profile  the same along the front [(x, y), ...]
    floors  storeys, counted with the shop;   level  3 Main Street, 2 side street, 1 back
"""
import math

from frontage_parts import (BOOKS, BRICK, COLOURS, FAN, FLUTE, FRET, LAMP, NEON, OFFICE, PAINT, SHOP, STONE, WINDOW,  # noqa: F401
                            Front, Hole, arc, hexa, letters, mix, seed_of)

RECIPES = {}


def recipe(name):
    def keep(fn):
        RECIPES[name] = fn
        return fn
    return keep


class Spec(dict):
    """Settings of one front. s.name reads a setting, None when it is not set."""
    __getattr__ = dict.get
    __setattr__ = dict.__setitem__

    def get_(self, name, default):
        v = self.get(name)
        return default if v is None else v


FINISH = dict(brick=BRICK, paint=PAINT, stone=STONE)

WORDS = ["BOOKS", "COFFEE", "FLOWERS", "BAKERY", "TOYS"]
PICTURE_OF = dict(BOOKS="book", COFFEE="cup", FLOWERS="flower", BAKERY="loaf", TOYS="rabbit")

# Every value may be a list: the kit picks one with the building's seed and avoids what the neighbour has.
STYLES = {
    # red brick, cream hood moulds, a deep pressed-metal cornice on brackets (East side of North Main)
    "hood": dict(do="front", wall=["red", "rust", "wine"], finish="brick", trim=["trim", "sand"], window="sash", win=(1.06, 2.35), arch="round", lintel="hood",
                 bay=2.15, crown="bracket", shop=["iron", "wood"], wood=["forest", "ink", "oxblood"], awning=["stripe", None], tall=True),
    # brick with stone lintels and sills, dentil cornice (the look of the December shops at Court Square)
    "lintel": dict(do="front", wall=["rust", "umber", "red", "clay"], finish="brick", trim=["bisque", "sand", "trim"], window="sash", win=(1.12, 2.1), lintel="stone",
                   group=[1, 2], bay=2.3, crown="dentil", shop=["wood", "brick"], wood=["forest", "navy", "eggplant", "walnut"], awning=["stripe", "stripe", "shed"]),
    # plain working brick: segmental arches, corbelled parapet, painted sign on the wall
    "segment": dict(do="front", wall=["clay", "rose", "tan", "umber"], finish="brick", trim=["stone", "bisque"], window="sash", win=(1.12, 1.95), arch="flat", lintel="brick",
                    bay=2.3, crown="corbel", shop=["brick", "wood"], wood=["petrol", "walnut", "forest", "black"], awning=["shed", "stripe"]),
    # painted stucco, arched windows with hoods, an ornamental parapet with end blocks
    "stucco": dict(do="front", wall=["blush", "peach", "butter", "mist"], finish="paint", trim=["white", "trim"], window="sash", win=(1.05, 2.35), arch="round", lintel="hood",
                   bay=2.35, crown="ornate", shop=["wood", "arches"], wood=["trim", "plum", "forest"], awning=["shed", None, "stripe"], tall=True),
    # painted brick with wide window groups, pilasters and a dentil cornice
    "painted": dict(do="front", wall=["sage", "teal", "taupe", "mist", "putty", "olive"], finish="paint", trim=["trim", "sand"], window="sash", win=(.98, 2.15), group=[2, 3], lintel="stone",
                    bay=3.3, crown="dentil", pilasters=True, shop=["iron", "wood"], wood=["ink", "black", "petrol", "eggplant"], awning=["shed", "stripe", None]),
    # pale brick with bronze casements and a dark cornice line
    "buff": dict(do="front", wall=["buff", "tan", "oat"], finish="brick", trim=["bisque", "stone"], window="casement", win=(1.45, 1.75), lintel="soldier", bay=2.7,
                 crown="band", shop=["steel", "wood"], wood=["black", "bronze", "ink"], awning=["steel", None, "shed"]),
    # white painted brick with black steel windows
    "white": dict(do="front", wall=["white", "cream"], finish="paint", trim=["lime", "stone"], window="steel", win=(1.9, 2.1), lintel="soldier", bay=2.9, crown="corbel",
                  shop=["steel", "brick"], wood=["black", "petrol", "ink"], awning=["steel", "shed"]),
    # 1920s: limestone piers, wide windows in threes, stone parapet with a raised middle
    "stone20s": dict(do="front", wall=["stone", "lime", "sand"], finish="stone", trim=["lime", "trim"], window="sash", win=(1.0, 2.1), group=3, lintel="cornice", bay=3.9,
                     crown="crest", pilasters=True, shop=["iron", "arches"], wood=["bronze", "forest", "ink"], awning=["steel", "shed", None]),
    "arcade": dict(do="arcade", wall=["olive", "sage", "butter"], finish="paint", trim=["trim", "sand"], wood=["black", "ink"], awning=None),
    "deco": dict(do="deco", wall=["cream", "butter", "mist"], finish="paint", trim=["white", "sand"], wood=["petrol", "plum", "black"], awning=["steel"]),
    # one storey with wide steel windows, bands and barn lamps; give it a patio
    "cafe": dict(do="cafe", wall=["red", "teal", "mustard", "cream"], finish="paint", trim=["mustard", "trim"], wood=["forest", "black", "petrol"], awning=["shed", "stripe"]),
    # West End brick hall: gable, big arches, painted sign
    "hall": dict(do="hall", wall=["rust", "clay", "red"], finish="brick", trim=["bisque", "stone"], wood=["petrol", "forest", "oxblood"]),
    # four storeys and more
    "loft": dict(do="loft", wall=["rust", "clay", "umber", "tan"], finish="brick", trim=["stone", "bisque"], wood=["black", "bronze", "petrol"], metal=["petrol", "bronze", "cocoa"]),
    "office": dict(do="office", wall=["lime", "stone", "sand"], finish="paint", trim=["trim", "lime"], wood=["bronze", "ink"]),
    "glass": dict(do="glass", wall=["bronze", "ink", "petrol"], finish="paint", trim=["copper", "bisque"], wood=["bronze", "black"]),
    "deck": dict(do="deck", wall=["oat", "stone", "putty"], finish="paint", trim=["lime", "bisque"], wood=["forest", "bronze"]),
    # sides and backs
    "plain": dict(do="plain", wall=["clay", "rose", "umber", "tan"], finish="brick", trim=["stone", "bisque"]),
}

CLOTHS = ["red_cloth", "green_cloth", "navy_cloth", "mustard_cloth", "teal_cloth", "plum_cloth", "coral_cloth"]


# --- pieces the recipes share ----------------------------------------------------------

def shop_numbers(f, s):
    """Heights and widths of the shop storey."""
    s.pier = s.get_("pier", min(.52, .30 + .03 * f.width))
    s.st = s.y0 + s.get_("shop_h", 3.2)
    s.belt = s.st + s.get_("belt_h", .98)


def shop_holes(f, s):
    """What the shop needs cut out of the wall. Fills s.bays_ with (a, b) of each glazed bay."""
    w, p = f.width, s.pier
    kind = s.shop
    if kind in ("brick", "arches"):
        n = s.shop_bays or max(1, int(round((w - p) / 3.3)))
        gap = .56
        each = (w - 2 * p - gap * (n - 1)) / n
        s.bays_ = [(p + i * (each + gap), p + i * (each + gap) + each) for i in range(n)]
    else:
        s.bays_ = [(p, w - p)]
    out = []
    for a, b in s.bays_:
        h = f.shop_hole(a, b, s.st)
        if kind == "arches":
            h = Hole(h.a, h.b, h.y, s.st + .35, min(.62, (b - a) * .3), deep=True)
        out.append(h)
    return out


def entrances(s, n, usual):
    """The bays of a large front that have a door: the ones asked for, else the usual ones. None at all when it must not have one."""
    if s.door is False:
        return []
    if s.doors_:
        return list(s.doors_)
    return list(usual) if s.door is None else [min(n - 1, int(s.door * n))]


def name_bays(f, s, bays, y, top, board, ink="trim", doors=()):
    """The names of the real shops on boards over their windows. s.names: [(x along the wall, NAME), ...]"""
    free = list(bays)
    for x, name in s.names or ():
        if not free:
            return
        i, a, b = min(free, key=lambda q: abs((q[1] + q[2]) / 2. - x) + (2.5 if q[0] in doors else 0.))
        free.remove((i, a, b))
        f.fascia(a - .14, b + .14, y, top, board, name, z=.07, dz=.08, ink=ink, size=(top - y) * .56)


def door_bay(s):
    d = s.get_("door", .5)
    if d is False:
        return -1, None
    n = len(s.bays_)
    k = min(n - 1, int(d * n))
    return k, d * n - k if n > 1 else d


def draw_shop(f, s):
    """The shop storey: glazing, surround, sign board, awning, lamps, things on the pavement."""
    w, p, st, y0 = f.width, s.pier, s.st, s.y0
    wood, trim = s.wood, s.trim
    kind = s.shop
    leaf = s.leaf or ("poppy" if False else mix(wood, "honey", .55) if seed_of(f.key, "leaf") > .6 else wood)
    display = BOOKS if "BOOKS" in (s.sign, s.blade) or s.blade == "book" else SHOP
    k, at = door_bay(s)
    foot = s.foot
    for i, (a, b) in enumerate(s.bays_):
        top = st if kind != "arches" else st - .28
        f.shopfront(a, b, y0, top, wood, door=at if i == k else None, leaves=s.leaves or (2 if b - a > 5.2 else 1), display=display, key=i, leaf=leaf,
                    riser=s.get_("riser", .55), riser_colour=s.riser_colour, trim="brass" if kind in ("wood", "iron") else None, handle="brass")
        if kind == "arches":
            h = Hole(a, b, y0, st + .35, min(.62, (b - a) * .3), deep=True)
            pts = arc(a, b, h.spring, h.rise, f.steps(h))
            if not f.low:
                f.poly([(a, top, -.16), (b, top, -.16)] + [(x, y, -.16) for x, y in pts[::-1]], "glaze", SHOP, f.room("fan", i, lit=.99),
                       mapping=[(.02, .24), (.98, .24)] + [((x - a) / (b - a) * .96 + .02, .02 + .2 * (1 - (y - top) / (h.h - top))) for x, y in pts[::-1]])
                for (x0, v0), (x1, v1) in zip(pts, pts[1:]):
                    f.poly(((x0, v0, -.16), (x1, v1, -.16), (x1, v1, 0.), (x0, v0, 0.)), s.wall, light=.62)
                f.block(a, b, top - .06, top + .07, -.16, -.03, wood, ends=False)
            f.arch_band(h, .2, .09, trim, ears=.0)
        elif kind == "brick":
            f.ledge(a - .12, b + .12, st, st + .26, .07, s.get_("beam", wood))
            if not f.low:
                for x in (a + .25, (a + b) / 2., b - .25):
                    f.sheet(x - .06, x + .06, st + .07, st + .19, .08, "brass")
    board = s.board or (wood if hexa(wood) not in (hexa("trim"), hexa("cream")) else "plum")
    if kind == "wood":
        for lo, hi in ((0., p), (w - p, w)):
            f.block(lo, hi, foot, st + .02, 0., .11, wood, over=False, under=False)
            if not f.low:
                g = max(f.ground(lo), f.ground(hi))
                f.block(lo, hi, foot, g + .32, .1, .155, wood, under=False)
                e = .09 if lo == 0. else .09
                f.panel(lo + e, hi - e, g + .5, st - .55, .11, -.03, wood, mix(wood, "trim", .16), bevel=.04)
        f.fascia(0., w, st, st + .64, board, s.sign if s.sign_on == "board" else "", z=.05, ink=s.get_("ink", "trim"), size=s.sign_size)
        f.moulding(0., w, [(0., st + .62), (.14, st + .62), (.17, st + .70), (.31, st + .79), (.33, st + .87), (.0, s.belt)], wood, crease=60.)
        if not f.low:
            for x in (p / 2., w - p / 2.):
                f.bracket(x, p * .62, st - .12, st + .66, .27, mix(wood, "trim", .1))
    elif kind == "iron":
        c = s.get_("iron", trim)
        n = max(2, int(round((w - 2 * p) / 2.4)))
        if not f.low:
            for lo, hi in ((0., p), (w - p, w)):
                g = max(f.ground(lo), f.ground(hi))
                f.block(lo, hi, g + .5, st + .02, 0., .10, c, over=False, under=False)
                f.block(lo, hi, foot, g + .52, 0., .16, "stone", under=False)
                f.block(lo, hi, st - .3, st - .1, .09, .17, c)
                f.panel(lo + .09, hi - .09, g + .75, st - .5, .10, -.03, c, mix(c, "bisque", .4), bevel=.04)
        f.fascia(0., w, st, st + .56, s.board or c, s.sign if s.sign_on == "board" else "", z=.05, ink=s.get_("ink", "walnut" if not s.board else "trim"), line=None, size=s.sign_size)
        f.moulding(0., w, [(0., st + .54), (.16, st + .54), (.2, st + .64), (.36, st + .74), (.38, st + .86), (0., s.belt)], c, crease=60.)
    elif kind == "steel":
        f.block(0., w, st, st + .3, 0., .1, wood)
        if s.sign and s.sign_on == "board" and not f.low:
            tall = s.sign_size or .36
            f.write(s.sign, w / 2., st + .42, .12, min(w * .8, tall * .8 * len(s.sign)), tall, wood)
        f.ledge(0., w, s.belt - .14, s.belt, .12, trim)
    elif kind == "brick":
        if s.sign and s.sign_on == "board":
            f.fascia(p, w - p, st + .34, s.belt - .06, board, s.sign, z=.02, ink=s.get_("ink", "trim"), size=s.sign_size)
        f.ledge(0., w, s.belt, s.belt + .17, .12, trim)
    elif kind == "arches":
        f.ledge(0., w, s.belt + .02, s.belt + .2, .14, trim)
    # base stones on brick and stucco piers
    if kind in ("brick", "arches", "steel") and not f.low:
        edges = [0.] + [v for a, b in s.bays_ for v in (a, b)] + [w]
        for lo, hi in zip(edges[::2], edges[1::2]):
            g = max(f.ground(lo), f.ground(hi))
            f.block(lo, hi, foot, g + .46, 0., .07, s.get_("base", "stone"), under=False)
    awn = s.awning
    if awn and awn != "steel":
        f.shades.append((st, 1.1, .34))
        for a, b in s.bays_:
            y = st + (.0 if kind != "arches" else .3)
            f.awning(a - .14, b + .14, y, s.cloth, second=s.get_("cloth2", "cream_cloth"), kind=awn, out=s.get_("awning_out", 1.12), drop=.78)
    elif awn == "steel":
        f.canopy(p - .1, w - p + .1, st + .05, colour=s.get_("canopy_colour", "bronze"))
    if not f.low:
        dress_shop(f, s)
    else:
        patio(f, s)


def dress_shop(f, s):
    """The small friendly things: hanging sign, lamps, plants, a bench."""
    patio(f, s)
    stories(f, s)
    w, p, st, y0 = f.width, s.pier, s.st, s.y0
    level = s.level or 2
    if s.blade:
        side = s.get_("blade_at", .0 if seed_of(f.key, "blade") < .5 else 1.)
        x = p * .55 + (w - 1.1 * p) * side
        y = st + (1.30 if s.awning and s.awning != "steel" else .72)
        if s.shop in ("brick", "steel"):
            y -= .1
        f.blade(x, y, s.blade, s.get_("blade_colour", s.board or s.wood), shape=s.get_("blade_shape", ["oval", "round", "shield", "arch"][int(seed_of(f.key, "shape") * 4)]),
                size=s.get_("blade_size", .98))
    if s.lamps == "lantern":
        for x in ((p * .5, w - p * .5) if len(s.bays_) == 1 else [(b + s.bays_[i + 1][0]) / 2. for i, (a, b) in enumerate(s.bays_[:-1])] or [p * .5]):
            f.lantern(x, y0 + 2.12, 1.15, out=.36)
    elif s.lamps == "goose":
        n = max(2, int(round(w / 2.6)))
        for i in range(n):
            f.gooseneck(w * (i + .5) / n, s.belt - .1 if s.shop != "wood" else st + .72, colour=s.get_("lamp_colour", "black"))
    if s.plants and level >= 2:
        k, at = door_bay(s)
        spots = []
        for i, (a, b) in enumerate(s.bays_):
            spots += [a + .42, b - .42]
        doors = [x for x, _ in f.doors]
        spots = [x for x in spots if all(abs(x - d) > 1.05 for d in doors)]
        kinds = s.plants if isinstance(s.plants, (list, tuple)) else [s.plants]
        for i, x in enumerate(spots[:s.get_("plant_count", 2 if f.thrift < 2 else 1)]):
            f.planter(x, kinds[i % len(kinds)], key=("plant", i), out=.40)
    if s.bench:
        doors = [x for x, _ in f.doors]
        spots = sorted(((a + b) / 2. + d for a, b in s.bays_ for d in (-1.2, 0., 1.2)), key=lambda x: -min([abs(x - q) for q in doors] or [9.]))
        if spots and .9 < spots[0] < w - .9:
            f.bench(spots[0])


def patio(f, s, at=None):
    """Tables under umbrellas behind flowers and a low rail, with warm bulbs above. Keeps the doors free.

    s.patio: True, or dict(at=(x0, x1), depth=2.5, cloth=..., cloth2=..., sets=3, lights=True)."""
    if not s.patio:
        return
    p = dict(s.patio) if isinstance(s.patio, dict) else {}
    w, depth = f.width, p.get("depth", 2.5)
    if "at" in p:
        x0, x1 = p["at"]
    else:
        # The longest stretch without a door.
        stops = [.3] + [v for x, _ in sorted(f.doors) for v in (x - 1.25, x + 1.25)] + [w - .3]
        x0, x1 = max(zip(stops[::2], stops[1::2]), key=lambda q: q[1] - q[0])
    if x1 - x0 < 2.2:
        return
    y = lambda x: f.ground(x)  # noqa: E731
    cloth, second = p.get("cloth", s.cloth or "coral_cloth"), p.get("cloth2", "cream_cloth")
    n = p.get("sets") or max(1, int(round((x1 - x0 - .4) / 2.6)))
    for i in range(n):
        x = x0 + (x1 - x0) * (i + .5) / n
        f.cafe_set(x, depth * .52, cloth, second, key=("patio", i), umbrella=p.get("umbrella", True) and (n < 3 or i % 2 == 0))
    if f.low:
        return
    # rail in front with flower boxes on it, planters at the ends
    m = max(1, int(round((x1 - x0) / 2.1)))
    for i in range(m):
        a, b = x0 + (x1 - x0) * i / m, x0 + (x1 - x0) * (i + 1) / m
        g = max(y(a), y(b))
        f.railing(a, b, g + .04, depth, s.get_("rail", "black"), .82, pitch=.2, sides=False)
        for x in (a, b) if i == 0 else (b,):
            f.block(x - .035, x + .035, min(y(a), y(b)) - .1, g + .92, depth - .035, depth + .035, s.get_("rail", "black"))
        if i % 2 == 0:
            f.rail_box((a + b) / 2., (b - a) * .62, g + .84, depth - .02, ("patio", i))
    for x in (x0, x1):
        for o in (.45, depth - .3):
            if (x, o) != (x0, .45) or f.thrift < 1:
                f.planter(x, "box" if o > 1. else "topiary", out=o, key=("patio", x, o), size=.9)
    if p.get("lights", True):
        top = s.y0 + 2.75
        for x in (x0, x1):
            f.tube(x, depth, y(x), top, .035, .035, s.get_("rail", "black"), 4)
        f.string_lights((x0, top, depth), (x1, top, depth), sag=.3, n=9 if f.thrift < 2 else 6)
        for x in (x0, x1):
            f.string_lights((x, top, depth), (x + (.5 if x == x0 else -.5), top + .45, .05), sag=.14, n=4)
    f.solids.append((x0, x1, depth + .05, .95))


def stories(f, s):
    """The little things people remember: a bicycle on the wall, a board on the pavement, a cat on a sill."""
    if f.low:
        return
    w = f.width
    doors = [x for x, _ in f.doors]
    free = lambda x, d: all(abs(x - q) > d for q in doors)  # noqa: E731
    if s.bicycle:
        x = s.bicycle if isinstance(s.bicycle, float) and s.bicycle > 1. else max((w * t for t in (.18, .5, .82)), key=lambda x: min([abs(x - q) for q in doors] or [9.]))
        f.bicycle(x, colour=s.get_("bicycle_colour", "red_cloth" if s.wood in ("petrol", "forest", "teal") else "teal_cloth"))
    if s.board_on_street and doors:
        x = doors[0] + (1.35 if doors[0] < w / 2. else -1.35)
        f.a_board(x, picture=s.board_on_street, board=s.wood if s.wood not in ("trim", "cream") else "plum")
    if s.pole and doors:
        f.barber_pole(min(max(.25, doors[0] - 1.25), w - .25), s.y0 + 1.35)
    if s.glass_picture and s.bays_:
        # On the largest pane that is free of the door.
        panes = []
        for a, b in s.bays_:
            stops = [a] + [v for q in sorted(doors) if a < q < b for v in (q - 1.1, q + 1.1)] + [b]
            panes += [(q1 - q0, (q0 + q1) / 2.) for q0, q1 in zip(stops[::2], stops[1::2])]
        wide, x = max(panes)
        size = min(.42, wide * .3)
        f.on_glass(x, s.y0 + 1.55, size, s.glass_picture)


def fit_window(f, s, h, group, key, shutter=None, box=False, lit=.42):
    """Everything in and round one window hole."""
    d = s.get_("reveal", .17)
    wall, trim = s.wall, s.trim
    f.reveal(h, d, mix(wall, "recess", .25))
    post = .13
    each = (h.w - post * (group - 1)) / group
    kind = s.window
    for i in range(group):
        a = h.a + i * (each + post)
        part = Hole(a, a + each, h.y, h.h, h.rise if group == 1 else 0.)
        c = seed_of(f.key, key, i, "curtain")
        colour = "amber" if c < .2 else "dusk" if c < .34 else "glaze"
        if kind in ("steel", "casement"):
            f.glass(part, d, f.room(key, i, lit=lit), colour, plain=True)
            if kind == "steel":
                f.bars(part, d, max(2, int(round(each / .62))), max(2, int(round((h.h - h.y) / .66))), s.get_("steel", "black"))
            else:
                f.bars(part, d, 2, 1, s.get_("steel", "bronze"), width=.10, border=.085)
        else:
            f.glass(part, d, f.room(key, i, lit=lit), colour)
        if i:
            f.post(a - post / 2., post, h.y, h.h, -d, -.05, trim)
    if s.sill is not False:
        f.sill(h.a - .13, h.b + .13, h.y + .02, .17, trim, back=-d)
    lint = s.lintel
    if h.rise > .01:
        if lint == "hood":
            f.arch_band(h, .19, .11, trim, ears=.10)
        elif lint == "brick":
            f.arch_band(h, .22, .045, mix(wall, "wine", .45), key=False)
        elif lint:
            f.arch_band(h, .16, .07, trim)
    elif lint == "stone":
        f.ledge(h.a - .16, h.b + .16, h.h - .01, h.h + .27, .09, trim)
    elif lint == "soldier":
        tint = mix(wall, "wine", .35) if s.finish == "brick" else trim
        if f.thrift > 1:
            f.sheet(h.a - .1, h.b + .1, h.h - .01, h.h + .25, .02, tint)
        else:
            f.block(h.a - .1, h.b + .1, h.h - .01, h.h + .25, 0., .035, tint, under=False)
    elif lint == "cornice":
        f.ledge(h.a - .1, h.b + .1, h.h - .01, h.h + .14, .07, trim)
        f.ledge(h.a - .2, h.b + .2, h.h + .13, h.h + .26, .2, trim)
    elif lint == "key":
        f.ledge(h.a - .14, h.b + .14, h.h - .01, h.h + .24, .07, trim)
        f.block(h.x - .11, h.x + .11, h.h - .03, h.h + .32, 0., .13, trim)
    if shutter and group == 1 and f.thrift < 3 and (s.pitch_ or 9.) - h.w > .95:
        f.shutters(h, shutter, min(.46, h.w * .42, ((s.pitch_ or 9.) - h.w) / 2. - .08))
    if box:
        f.flower_box(h.a - .1, h.b + .1, h.y - .02, key=("box", key), colour=s.get_("box_colour", "cedar"))


def window_rows(f, s, base, top):
    """Holes for the upper storeys between the shop's cornice and the crown: [(hole, group, floor, bay)]."""
    w = f.width
    n = max(1, s.floors - 1)
    ww, wh = s.win
    group = s.group or 1
    edge = s.get_("edge", .62 if s.pilasters else .46)
    bays = s.bays or max(1, int(round((w - 2 * edge) / s.bay)))
    pitch = (w - 2 * edge) / bays
    full = ww * group + .13 * (group - 1)
    if full > pitch - .5:
        full = max(.7, pitch - .5)
    out = []
    each = (top - base) / n
    for j in range(n):
        lo = base + each * j
        extra = {"hood": .42, "stone": .3, "cornice": .3, "key": .32, "brick": .25, "soldier": .27}.get(s.lintel, .15)
        room = each - .38 - extra - .16
        h = min(wh * (1.12 if j == 0 and n > 1 else 1.), room)
        if h < 1.0:
            continue
        y = lo + .38 + max(0., (each - .38 - extra - .16 - h)) * .32
        for i in range(bays):
            c = edge + pitch * (i + .5)
            g = group
            rise = {"round": full / 2., "flat": full * .14}.get(s.arch, 0.) if g == 1 else 0.
            out.append((Hole(c - full / 2., c + full / 2., y, y + h, rise), g, j, i))
    s.pitch_, s.edge_, s.n_, s.each_ = pitch, edge, bays, each
    return out


# --- crowns ---------------------------------------------------------------------------------
# Each entry: how far below the roof deck it starts, how far above it ends, and how to draw it.

def crown_bracket(f, s, r, top):
    w, c = f.width, s.crown_colour or s.trim
    dark = s.get_("frieze", mix(s.wood, "teal", .25))
    y = r - .92
    f.ledge(0., w, y - .02, y + .14, .13, c)
    f.sheet(0., w, y + .1, top - .5, .035, c)
    n = max(2, int(round(w / 1.35)))
    for i in range(n):
        a, b = .16 + (w - .32) * i / n, .16 + (w - .32) * (i + 1) / n
        f.panel(a + .2, b - .2, y + .26, top - .64, .035, -.02 if not f.low else 0., c, dark, bevel=.05) if not f.low else None
    for i in range(n + 1):
        x = .16 + (w - .32) * i / n
        f.bracket(x, .2, y + .2, top - .47, .44, c)
    f.shades.append((top - .5, .9, .28))
    f.moulding(0., w, [(.03, top - .5), (.40, top - .5), (.46, top - .38), (.60, top - .24), (.64, top - .1), (.56, top), (-.37, top)], c, crease=62.)


def crown_dentil(f, s, r, top):
    w, c = f.width, s.crown_colour or s.trim
    y = r - .42
    f.ledge(0., w, y, y + .13, .10, c)
    f.sheet(0., w, y + .12, y + .5, .05, c)
    f.dentils(.06, w - .06, y + .2, y + .42, .05, .19, c, solid=s.level == 3)
    f.moulding(0., w, [(.05, y + .42), (.24, y + .42), (.29, y + .52), (.43, y + .62), (.46, y + .72), (.0, y + .78)], c, crease=62.)
    f.shades.append((y + .02, .9, .26))
    f.coping(0., w, top - .15, c)


def crown_corbel(f, s, r, top):
    w = f.width
    c = s.wall if s.finish == "brick" else mix(s.wall, s.trim, .5)
    kind = BRICK if s.finish == "brick" else PAINT
    y = r - .28
    f.block(0., w, y + .22, y + .40, 0., .11, c, kind)
    f.block(0., w, y + .40, y + .58, 0., .18, c, kind)
    f.dentils(.05, w - .05, y - .02, y + .22, 0., .10, c, pitch=.62, solid=s.level == 3)
    f.shades.append((y + .02, .8, .22))
    f.coping(0., w, top - .15, s.crown_colour or s.trim, over=.1)


def crown_band(f, s, r, top):
    w, c = f.width, s.crown_colour or s.wood
    y = r - .5
    f.moulding(0., w, [(0., y), (.10, y), (.14, y + .1), (.27, y + .2), (.29, y + .32), (0., y + .38)], c, crease=60.)
    f.shades.append((y, .8, .2))
    f.coping(0., w, top - .13, c, h=.13)


def crown_cap(f, s, r, top):
    f.coping(0., f.width, top - .16, s.crown_colour or s.trim, over=.1, h=.16)


def crown_ornate(f, s, r, top):
    """Stucco parapet: a bracketed cornice between two end blocks with round finials."""
    w, c = f.width, s.crown_colour or s.trim
    y = r - .55
    f.ledge(0., w, y, y + .15, .12, c)
    n = max(2, int(round((w - 1.2) / 1.0)))
    for i in range(n):
        a = .6 + (w - 1.2) * i / n
        b = .6 + (w - 1.2) * (i + 1) / n
        if not f.low:
            f.panel(a + .12, b - .12, y + .28, y + .72, 0., .035, c, mix(s.wall, c, .5), bevel=.04)
        if i:
            f.bracket(a, .17, y + .2, y + .86, .33, c)
    f.moulding(0., w, [(.0, y + .84), (.33, y + .84), (.38, y + .95), (.5, y + 1.06), (.52, y + 1.18), (.45, y + 1.26), (-.37, y + 1.26)], c, crease=62.)
    f.shades.append((y + .84, .9, .24))
    if not f.low:
        for x in (.3, w - .3):
            f.block(x - .3 if x < 1 else x - .26, x + .26 if x < 1 else x + .3, y + .12, y + 1.42, 0., .5, c)
            f.cone(x, y + 1.6, .22, .10, .26, -.18, c, 8)
            f.blob(x, y + 1.72, .22, .15, .17, .15, c, ("finial", x), sides=8, rings=2)


def crown_crest(f, s, r, top):
    """1920s parapet: stone, a raised middle with a carved round."""
    w, c = f.width, s.crown_colour or s.trim
    y = r - .4
    f.moulding(0., w, [(0., y), (.12, y), (.16, y + .1), (.34, y + .22), (.36, y + .34), (0., y + .42)], c, crease=60.)
    f.shades.append((y, .8, .2))
    m = min(w * .22, 1.6)
    lo, hi = w / 2. - m, w / 2. + m
    side = top - .38
    if f.low:
        f.coping(0., w, side - .14, c)
        return
    f.coping(0., lo, side - .14, c, h=.14)
    f.coping(hi, w, side - .14, c, h=.14)
    f.block(lo, hi, side - .2, top + .12, -.37, .07, c)
    f.poly(((hi, side - .2, -.37), (lo, side - .2, -.37), (lo, top + .12, -.37), (hi, top + .12, -.37)), c, light=.8)
    f.block(lo - .07, hi + .07, top + .1, top + .24, -.42, .13, c)
    f.ring(w / 2., (y + .5 + top + .1) / 2., 0., .3, .09, hexa(mix(c, "bisque", .7)), 10)
    f.ring(w / 2., (y + .5 + top + .1) / 2., .2, .3, .11, hexa(c), 10)
    for x in (lo + .35, hi - .35):
        f.panel(x - .22, x + .22, side - .05, top - .02, .07, -.03, c, mix(c, "bisque", .7))


def crown_tile(f, s, r, top):
    """A short tiled roof on wooden brackets in front of the parapet."""
    w = f.width
    tile = s.get_("tile", "tile")
    n = max(3, int(round(w / 1.1)))
    if not f.low:
        for i in range(n + 1):
            f.bracket(.12 + (w - .24) * i / n, .14, r - .5, r - .02, .62, "walnut")
    k = w / .3
    e = f._end
    f.poly(((e(0., .86), r, .86), (e(w, .86), r, .86), (e(w, .02), top - .08, .02), (e(0., .02), top - .08, .02)), tile, FLUTE, light=(.95, .95, 1.1, 1.1),
           mapping=((0., 1.), (k, 1.), (k, 0.), (0., 0.)))
    f.sheet(0., w, r - .09, r + .01, .86, mix(tile, "wine", .4))
    f.shades.append((r, 1.0, .36))
    if not f.low:
        f.poly(((e(0., 0.), r - .04, 0.), (e(w, 0.), r - .04, 0.), (e(w, .86), r - .09, .86), (e(0., .86), r - .09, .86)), "walnut", light=.6)
        for x, sgn in ((0., -1), (w, 1)):
            if f._open(x):
                p = ((x, r - .09, 0.), (x, r - .09, .86), (x, r, .86), (x, top - .08, .02))
                f.poly(p if sgn < 0 else p[::-1], s.wall, light=.85)
    f.coping(0., w, top - .12, tile, h=.12)


CROWNS = {"bracket": (.95, .55, crown_bracket), "dentil": (.45, .72, crown_dentil), "corbel": (.33, .62, crown_corbel), "band": (.5, .5, crown_band),
          "cap": (.1, .5, crown_cap), "ornate": (.58, .72, crown_ornate), "crest": (.42, .95, crown_crest), "tile": (.5, .78, crown_tile)}


def finish_top(f, s, top):
    """The roof side of the parapet."""
    lo = min(y for _, y in s.profile)
    f.parapet_back(0., f.width, lo, top - .06, s.get_("back", mix(s.wall, "recess", .35)))


# --- the everyday front --------------------------------------------------------------------------

@recipe("front")
def front(f, s):
    w, r = f.width, s.roof
    kind = FINISH[s.finish]
    down, up, draw_crown = CROWNS[s.crown]
    top = r + s.get_("parapet", up)
    shop_numbers(f, s)
    holes = shop_holes(f, s)
    rows = []
    if s.floors > 1:
        rows = window_rows(f, s, s.belt, r - down)
        holes += [q[0] for q in rows]
    # attic lights over very tall windows
    attic = []
    if rows and s.floors == 2:
        head = max(q[0].h for q in rows)
        space = r - down - head
        if space > 1.35 and s.lintel != "stone":
            y = head + (.62 if s.arch == "round" else .5)
            for h, g, j, i in rows:
                q = Hole(h.x - min(h.w, 1.2) / 2., h.x + min(h.w, 1.2) / 2., y, min(y + .7, r - down - .22))
                if q.h - q.y > .3:
                    attic.append(q)
            holes += attic
    draw_crown_later = lambda: draw_crown(f, s, r, top)  # noqa: E731
    if s.awning and s.awning != "steel":
        f.shades.append((s.st, 1.1, .3))
    f.shades.append((r - down + .05, .8, .16))
    f.wall(s.foot, top - .08, holes, s.wall, kind)
    f.shades.pop()
    if s.awning and s.awning != "steel":
        f.shades.pop()
    # upright strips between the bays
    if s.floors > 1 and s.pilasters and not f.low:
        n = s.n_
        for i in range(n + 1):
            x = s.edge_ + s.pitch_ * i
            pw = .34
            lo, hi = max(0., x - pw / 2.), min(w, x + pw / 2.)
            if i == 0:
                lo, hi = 0., .5
            if i == n:
                lo, hi = w - .5, w
            f.block(lo, hi, s.belt + .02, r - down + .05, 0., .1, s.wall, kind, under=False, over=False)
            f.block(lo - .0, hi + .0, r - down - .36, r - down - .16, .09, .17, s.trim)
    elif s.quoins and not f.low:
        y, i = s.belt + .15, 0
        while y < r - down - .35:
            for lo, hi in ((0., .52 if i % 2 else .36), (w - (.52 if i % 2 else .36), w)):
                f.block(lo, hi, y, y + .36, 0., .06, s.trim, under=False)
            y, i = y + .42, i + 1
    # a string course that ties the window heads or sills together
    if rows and s.course and not f.low:
        for j in range(max(1, s.floors - 1)):
            line = [q[0] for q in rows if q[2] == j]
            if not line:
                continue
            y = line[0].spring - .2 if s.course == "spring" else line[0].y - .16
            x = 0.
            reach = .13 if s.course == "sill" else .29
            for h in sorted(line, key=lambda h: h.a) + [None]:
                b = (h.a - reach) if h else w
                if b - x > .08:
                    f.ledge(x, b, y, y + .17, .1, s.trim)
                if h:
                    x = h.b + reach
    boxes = set()
    if s.flowers and rows:
        first = [q for q in rows if q[2] == 0]
        count = len(first) if s.flowers == "all" else min(len(first), int(s.flowers) if not isinstance(s.flowers, bool) else 2)
        order = sorted(range(len(first)), key=lambda i: seed_of(f.key, "flowers", i))[:count]
        boxes = {id(first[i][0]) for i in order}
    for h, g, j, i in rows:
        fit_window(f, s, h, g, (j, i), shutter=s.shutters if j == 0 or s.shutters_all else None, box=id(h) in boxes)
    for k, h in enumerate(attic):
        f.reveal(h, .1, mix(s.wall, "recess", .3))
        f.glass(h, .1, f.room("attic", k), "glaze", plain=True)
        f.bars(h, .1, 3, 1, s.wood, width=.05, border=.06)
        f.ledge(h.a - .08, h.b + .08, h.y - .11, h.y + .01, .1, s.trim, back=-.1)
    if s.balcony and rows and not f.low:
        first = sorted((q for q in rows if q[2] == 0), key=lambda q: abs(q[0].x - w / 2.))
        h = first[0][0]
        f.railing(h.a - .22, h.b + .22, h.y - .02, .42, "black", .85)
        f.block(h.a - .3, h.b + .3, h.y - .16, h.y - .02, 0., .5, "stone")
    if s.cat and rows:
        first = [q[0] for q in rows if q[2] == 0]
        h = first[min(len(first) - 1, int(seed_of(f.key, "cat") * len(first)))]
        f.cat(h.x + h.w * .18, h.y + .02, .05, s.cat if isinstance(s.cat, str) else "c98a4f")
    draw_shop(f, s)
    # The Anchorage has lettering running down the exposed corner pier.
    if s.vertical_sign and not f.low:
        text, x, height, width = s.vertical_sign
        for triangle in letters(text, 760):
            f.poly([(x + v * width, top - .32 - (u + .5) * height, .025)
                    for u, v in triangle], s.ink, PAINT, light=1.04)
    if s.wall_sign and not f.low:
        # Painted straight on the bricks a long time ago.
        space = [q[0] for q in rows if q[2] == max(0, s.floors - 2)]
        y = (max(h.h for h in space) + .5) if space else s.belt + .5
        tall = min(.62, r - down - y - .15)
        if tall > .25:
            f.write(s.wall_sign, w / 2., y, .012, min(w * .82, tall * .8 * len(s.wall_sign)), tall, mix(s.wall, "trim", .72), BRICK if kind == BRICK else PAINT)
    draw_crown_later()
    finish_top(f, s, top)
    if s.vine:
        f.vine(w - 1.3 if s.vine != "left" else 0., w if s.vine != "left" else 1.3, s.belt - 1.4, r - down - .3, key="vine", amount=24)


# --- fronts with a face of their own ------------------------------------------------------------------

@recipe("arcade")
def arcade(f, s):
    """A great arched window between two slim ones, attic lights, a dark bracketed cornice and a very
    tall shopfront. After the olive front on North Main (photo E03)."""
    w, r = f.width, s.roof
    top = r + .5
    s.shop, s.shop_h = "steel", s.get_("shop_h", 3.75)
    shop_numbers(f, s)
    s.belt = s.st + .62
    head = r - 2.15
    if head - s.belt < 2.4:                      # low building: no attic
        head = r - 1.15
    base = s.belt + .35
    big = min(w * .40, 3.2, (head - base) * 1.25)
    slim = min(.95, w * .125)
    x1, x2 = w * .155, w * .845
    mid = Hole(w / 2. - big / 2., w / 2. + big / 2., base, head, big / 2., deep=True)
    lows = head - big * .22
    sides = [Hole(x - slim / 2., x + slim / 2., base, lows, slim / 2., deep=True) for x in (x1, x2)]
    holes = shop_holes(f, s) + [mid] + sides
    attic = []
    if r - head > 1.9:
        n = 5
        for i in range(n):
            c = .55 + (w - 1.1) * (i + .5) / n
            attic.append(Hole(c - .42, c + .42, head + .42, head + .88))
    holes += attic
    f.wall(s.foot, top - .1, holes, s.wall, FINISH[s.finish])
    for h in [mid] + sides:
        f.reveal(h, .22, mix(s.wall, "recess", .25))
        f.glass(h, .22, f.room("arch", h.x, lit=.7), "glaze", plain=True)
        f.bars(h, .22, 4 if h is mid else 2, 4, "black", width=.07, border=.09)
        f.arch_band(h, .17, .08, s.trim, key=h is mid)
        f.ledge(h.a - .15, h.b + .15, h.y - .16, h.y + .02, .18, s.trim, back=-.22)
    if not f.low:
        f.railing(mid.a + .2, mid.b - .2, mid.y + .02, .35, "black", .85)
        f.block(mid.a + .1, mid.b - .1, mid.y - .1, mid.y + .02, .0, .42, "stone")
        for x in (.22, (sides[0].b + mid.a) / 2., (sides[1].a + mid.b) / 2., w - .22):
            f.block(x - .2, x + .2, s.belt, head + (.3 if attic else .1), 0., .13, mix(s.wall, s.trim, .25), over=True, under=False)
            f.block(x - .25, x + .25, head + (.12 if attic else -.1), head + (.3 if attic else .1), .1, .2, s.trim)
        for i, h in enumerate(attic):
            f.reveal(h, .1, s.wall)
            f.glass(h, .1, f.room("attic", i), "dusk", plain=True)
            f.bars(h, .1, 3, 1, "black", width=.045, border=.05)
    y = head + (1.0 if attic else .22)
    f.moulding(0., w, [(0., y), (.1, y), (.14, y + .1), (.22, y + .16), (.22, y + .26), (0., y + .3)], "black", crease=60.)
    f.sheet(0., w, y + .3, top - .45, .03, s.trim, light=.96)
    n = max(4, int(round(w / .95)))
    for i in range(n + 1):
        f.bracket(.14 + (w - .28) * i / n, .16, top - .86, top - .36, .5, "walnut")
    f.moulding(0., w, [(.03, top - .38), (.5, top - .38), (.6, top - .28), (.66, top - .14), (.6, top), (-.37, top)], "walnut", crease=62.)
    draw_shop(f, s)
    finish_top(f, s, top)


@recipe("deco")
def deco(f, s):
    """Cream moderne front: one tall lattice window under a hood, fluted panels, raised letters,
    a stepped top. After the pale front on North Main (photo E03). Letters: a generic word only."""
    w, r = f.width, s.roof
    t0 = r + .42
    c = s.trim
    s.shop = "steel"
    shop_numbers(f, s)
    base, head = s.belt + .4, r - 1.5
    wide = min(3.4, w * .42)
    mid = Hole(w / 2. - wide / 2., w / 2. + wide / 2., base, head, deep=True)
    f.wall(s.foot, t0, shop_holes(f, s) + [mid], s.wall, FINISH[s.finish])
    f.reveal(mid, .26, mix(s.wall, "recess", .25))
    f.glass(mid, .26, f.room("tall", lit=.8), "glaze", plain=True)
    f.bars(mid, .26, 4, max(3, int(round((head - base) / .62))), "black", width=.065, border=.09)
    f.ledge(mid.a - .16, mid.b + .16, base - .17, base + .02, .2, c, back=-.26)
    f.moulding(mid.a - .3, mid.b + .3, [(0., head + .0), (.5, head + .06), (.55, head + .12), (.5, head + .2), (0., head + .26)], c, crease=50.)
    f.shades.append((head, .8, .25))
    if not f.low:
        for lo, hi in ((.45, mid.a - .5), (mid.b + .5, w - .45)):
            if hi - lo > .5:
                n = max(2, int(round((hi - lo) / .3)))
                y0, y1 = base, head + .25
                f.poly(((lo, y0, .04), (hi, y0, .04), (hi, y1, .04), (lo, y1, .04)), mix(s.wall, c, .5), FLUTE, mapping=((0., 1.), (n, 1.), (n, 0.), (0., 0.)))
                f.ledge(lo - .06, hi + .06, y0 - .12, y0, .09, c)
                f.ledge(lo - .06, hi + .06, y1, y1 + .12, .09, c)
        for i in range(3):
            y = r - .28 + .13 * i
            f.block(.0, w, y, y + .065, 0., .05, c, under=False)
    word = s.sign if s.sign_on == "wall" else None
    if word and not f.low:
        tall = min(.62, (w * .72) / (.82 * len(word)))
        f.write(word, w / 2., head + .42, .05, tall * .86 * len(word), tall, s.get_("ink", "copper"))
    # stepped parapet
    a, b = w * .27, w * .73
    if f.low:
        f.coping(0., w, t0 - .02, c)
        f.sheet(a, b, t0, t0 + .4, .0, s.wall)
    else:
        for lo, hi, y in ((0., a, t0), (b, w, t0), (a, b, t0 + .38)):
            f.coping(lo, hi, y - .02, c, h=.14, over=.06)
        f.block(a, b, t0 - .02, t0 + .37, -.32, .001, s.wall)
        f.poly(((b, t0 - .1, -.32), (a, t0 - .1, -.32), (a, t0 + .37, -.32), (b, t0 + .37, -.32)), s.wall, light=.8)
        for i in range(-2, 3):
            f.block(w / 2. + i * .34 - .07, w / 2. + i * .34 + .07, r - .3, t0 + .34, 0., .09, c)
    draw_shop(f, s)
    finish_top(f, s, t0 + .05)


@recipe("cafe")
def cafe(f, s):
    """One storey, wide steel windows between brick piers, coloured bands, barn lamps, a round sign.
    After the corner cafe at Coffee Street (photo E02, right edge)."""
    w, r = f.width, s.roof
    top = r + s.get_("parapet", .55)
    y0 = s.y0
    st = min(y0 + 2.95, r - .75)
    s.st, s.pier = st, .5
    n = s.shop_bays or max(1, int(round((w - .5) / 3.5)))
    each = (w - .5 - .5 * n) / n
    s.bays_ = [(.5 + i * (each + .5), .5 + i * (each + .5) + each) for i in range(n)]
    holes = [f.shop_hole(a, b, st) for a, b in s.bays_]
    if s.awning:
        f.shades.append((st, 1., .3))
    f.wall(s.foot, top - .1, holes, s.wall, FINISH[s.finish])
    k, at = door_bay(s)
    for i, (a, b) in enumerate(s.bays_):
        f.shopfront(a, b, y0, st, s.wood, door=at if i == k else None, key=i, leaf=s.leaf or "cedar", riser=.6, riser_colour=s.get_("riser_colour", s.wall), trim=s.trim, leaves=2 if each > 3.2 else 1)
        if s.awning:
            f.awning(a - .2, b + .2, st + .04, s.cloth, kind=s.awning, out=1.3, drop=.72, second=s.get_("cloth2", s.trim if s.awning == "shed" else "cream_cloth"))
    band = s.get_("band", s.trim)
    g = max(st + .28, r - .62)
    for i in range(3):
        f.block(0., w, g + .17 * i, g + .17 * i + .09, 0., .045, band, under=False)
    f.coping(0., w, top - .15, band if s.finish == "paint" else s.trim, over=.09)
    f.block(0., w, s.foot, min(f.ground(0.), f.ground(w)) + .30, 0., .05, mix(s.wall, "wine", .4), under=False) if not f.low else None
    if not f.low:
        for i in range(n):
            a, b = s.bays_[i]
            for x in ((a + b) / 2.,) if each < 3.4 else (a + each * .25, b - each * .25):
                f.gooseneck(x, st + .55 if g - st > .5 else g - .05, colour="black")
        for i in range(n + 1):
            x = .25 + i * (each + .5)
            if i % 2 == 0:
                f.lantern(x, y0 + 2.0, 1.1)
        dress_shop(f, Spec(s, lamps=None))
    finish_top(f, s, top)


@recipe("hall")
def hall(f, s):
    """Brick hall of the West End. Its wall follows the gable; big arched openings with glazed doors."""
    w, r = f.width, s.roof
    y0 = s.y0
    prof = s.profile
    ends = min(prof[0][1], prof[-1][1])
    peak = max(y for _, y in prof)
    gable = peak - ends > .5
    kind = FINISH[s.finish]
    trim = s.trim
    n = s.shop_bays or max(1, int(round(w / 4.6)))
    if gable and n % 2 == 0:
        n += 1 if w / (n + 1) > 3.4 else -1
    pitch = w / n
    eave = ends - .15
    # one tall storey, or arches below and windows above
    two = eave - y0 > 6.4
    spring_top = min(y0 + 3.75, eave - .6)
    wide = min(pitch - 1.15, 3.1)
    rise = wide * .5 if spring_top - y0 > wide * .5 + 2.3 else wide * .22
    low_holes = [Hole(pitch * (i + .5) - wide / 2., pitch * (i + .5) + wide / 2., s.foot, spring_top, rise, deep=True) for i in range(n)]
    ups = []
    if two:
        u = min(2.3, eave - .85 - (spring_top + 1.1))
        for i in range(n):
            for d in (-1, 1) if pitch > 3.6 else (0,):
                c = pitch * (i + .5) + d * pitch * .19
                ups.append(Hole(c - .55, c + .55, spring_top + 1.1, spring_top + 1.1 + u, .15))
    f.wall(s.foot, eave, low_holes + ups, s.wall, kind)
    # the gable field
    cap = .42
    line = [(x, y + cap) for x, y in prof]
    pts = [(0., eave - .004), (w, eave - .004)] + line[::-1]
    f.poly([(x, y, 0.) for x, y in pts], s.wall, kind, mapping=[(.5, .5)] * len(pts))
    doors = entrances(s, n, [n // 2])
    for i, h in enumerate(low_holes):
        is_door = i in doors
        hall_arch(f, s, h, y0, is_door, i)
    for i, h in enumerate(ups):
        fit_window(f, Spec(s, window="steel", lintel="brick", reveal=.2), h, 1, ("up", i))
    if not f.low:
        for i in range(n + 1):
            x = min(max(pitch * i, .32), w - .32)
            t = eave if 0 < i < n else eave
            f.block(x - .3, x + .3, s.foot, t - .1, 0., .13, s.wall, kind, under=False)
            f.block(x - .34, x + .34, s.foot, max(f.ground(x - .3), f.ground(x + .3)) + .55, .1, .18, "stone", under=False)
    f.dentils(.1, w - .1, eave - .34, eave - .08, 0., .12, s.wall, pitch=.6, solid=s.level == 3)
    f.block(0., w, eave - .1, eave + .1, 0., .16, s.wall, kind)
    # names stand on boards in front of the pilasters; a lamp makes room for them
    boards = []
    names = sorted(s.names) if len(s.names or ()) > 1 else [(w / 2., s.sign)] if s.sign else []
    if names and not f.low:
        low = spring_top + .14
        high = spring_top + .92 if two else min(low + .8, eave - .42)
        out = .13
        if high - low < .5:                               # a low hall: the board covers the brick band under the roof edge
            high, out = min(low + .8, eave + .36), .17
        share = (w - .8) / len(names)
        for k, (x, name) in enumerate(names):
            size = (high - low) * .54
            span = min(share - .3, size * .72 * len(name) + .9)
            lo, hi = .4 + share * k + span / 2., .4 + share * (k + 1) - span / 2.
            c = min(max(x, lo), hi)
            f.fascia(c - span / 2., c + span / 2., low, high, s.wood, name, z=out, dz=.07, size=size)
            boards.append((c - span / 2. - .3, c + span / 2. + .3))
    if gable and not f.low:
        x = max(prof, key=lambda p: p[1])[0]
        rr = min(.62, (peak - eave) * .33)
        cy = eave + (peak - eave) * .45 + .1
        f.ring(x, cy, 0., rr, .03, hexa("glaze"), 12, kind=PAINT)
        f.ring(x, cy, rr * .82, rr * 1.32, .1, hexa(trim), 12)
        f.sheet(x - .035, x + .035, cy - rr, cy + rr, .05, trim)
        f.sheet(x - rr, x + rr, cy - .035, cy + .035, .052, trim)
    for (x0, v0), (x1, v1) in zip(line, line[1:]):
        rake(f, x0, v0, x1, v1, trim)
        lo = min(prof[0][1], prof[-1][1]) - .1
        f.poly(((x1, lo, -.32), (x0, lo, -.32), (x0, v0, -.32), (x1, v1, -.32)), mix(s.wall, "recess", .35), light=.8)
    if not f.low:
        for i in range(n):
            if s.lamps != "none" and not any(a < pitch * (i + .5) < b for a, b in boards):
                f.gooseneck(pitch * (i + .5), spring_top + (.42 if rise < wide * .4 else .5), colour="black", out=.6)
        dress_shop(f, Spec(s, lamps=None, st=spring_top - .5, pier=.6, bays_=[(h.a, h.b) for h in low_holes]))


def hall_arch(f, s, h, y0, is_door, key):
    """A big arched opening: glazed doors or a tall window over a brick apron."""
    d = .3
    wood = s.wood
    f.arch_band(h, .26, .06, mix(s.wall, "wine", .5), key=True)
    seed = f.room("hall", key, lit=.99)
    if f.low:
        f.sheet(h.a, h.b, y0 + .5, h.h - h.rise * .3, .05, "glaze", SHOP, seed, uv=((0., 1.), (1., 1.), (1., 0.), (0., 0.)))
        return
    f.reveal(h, d, mix(s.wall, "recess", .3))
    pts = arc(h.a, h.b, h.spring, h.rise, f.steps(h))
    z = -d
    # fan light
    f.poly([(h.a, h.spring - .02, z), (h.b, h.spring - .02, z)] + [(x, y, z) for x, y in pts[::-1]], "amber", WINDOW, f.room("fan", key, lit=.8), mapping=[(.1, .46), (.46, .46)] + [(.1 + .36 * (x - h.a) / h.w, .1 + .36 * (1 - (y - h.spring) / max(.1, h.rise))) for x, y in pts[::-1]])
    n = 5
    for i in range(1, n):
        t = math.pi * i / n
        x = h.x + h.w / 2. * math.cos(t)
        y = h.spring + h.rise * math.sin(t)
        L = math.hypot(x - h.x, y - h.spring) or 1.
        nx, ny = -(y - h.spring) / L * .03, (x - h.x) / L * .03
        f.poly(((h.x - nx, h.spring - ny, z + .03), (x - nx, y - ny, z + .03), (x + nx, y + ny, z + .03), (h.x + nx, h.spring + ny, z + .03))[::-1], wood)
    f.block(h.a, h.b, h.spring - .1, h.spring + .06, z, z + .1, wood, ends=False)
    high = max(f.ground(h.a), f.ground(h.b))
    if is_door:
        f.door(h.x, h.w - .24, y0, h.spring - .1 - y0, z, s.leaf or wood, key=("hall", key), leaves=2 if h.w < 2.7 else 4)
        for x in (h.a + .06, h.b - .06):
            f.post(x, .13, y0 - .1, h.spring, z, z + .1, wood)
        f.sheet(h.a, h.b, h.y, y0, z + .02, "stone")
        f.poly(((h.a, y0, 0.), (h.b, y0, 0.), (h.b, y0, z), (h.a, y0, z)), "c9a27e", light=.9)
        f.sheet(h.a, h.b, h.y, y0, .0, "stone")
        f.step(h.a - .1, h.b + .1, y0, .34)
        f.doors.append((h.x, y0))
    else:
        sill = max(y0 + .7, high + .55)
        f.sheet(h.a, h.b, h.y, sill, z + .16, s.wall, FINISH[s.finish])
        f.ledge(h.a, h.b, sill - .08, sill + .08, z + .3, s.trim, back=z)
        w2 = Hole(h.a, h.b, sill + .06, h.spring - .08)
        f.sheet(w2.a, w2.b, w2.y, w2.h, z, "glaze", SHOP, seed, uv=((0., 1.), (1., 1.), (1., .26), (0., .26)))
        f.bars(w2, d, 4, 2, wood, width=.06, border=.08)


def rake(f, x0, y0, x1, y1, colour, h=.17, over=.12, thick=.34):
    """A sloping coping along a gable. x0 to x1 left to right."""
    a, b = (x0, y0), (x1, y1)
    f.poly(((a[0], a[1] - h, over), (b[0], b[1] - h, over), (b[0], b[1], over), (a[0], a[1], over)), colour)
    f.poly(((a[0], a[1], over), (b[0], b[1], over), (b[0], b[1], -thick), (a[0], a[1], -thick)), colour, light=1.05)
    if not f.low:
        f.poly(((a[0], a[1] - h, 0.), (b[0], b[1] - h, 0.), (b[0], b[1] - h, over), (a[0], a[1] - h, over)), colour, light=.62)
        f.poly(((b[0], b[1] - h, -thick), (a[0], a[1] - h, -thick), (a[0], a[1], -thick), (b[0], b[1], -thick)), colour, light=.8)


# --- larger buildings ---------------------------------------------------------------------------------

def storeys(s, first, each, end):
    """Floor lines above the ground floor: (count, height of each)."""
    n = s.floors - 1 if s.floors and s.floors > 1 else max(1, int(round((end - s.y0 - first) / each)))
    return n, (end - s.y0 - first) / n


@recipe("loft")
def loft(f, s):
    """Modern brick and glass: brick piers, large steel windows, balconies with flowers, shops with a
    canopy below, a top storey in metal. For four storeys and more, and for wide walls.

    shops: True for every bay, 2 for every second bay ..., False for none. balconies: the same."""
    w, r, y0 = f.width, s.roof, s.y0
    kind = FINISH[s.finish]
    level = s.level or 2
    n = s.shop_bays or max(1, int(round(w / s.get_("bay", 4.5))))
    pitch = w / n
    pier = min(.8, pitch * .19)
    first = s.get_("shop_h", 4.3)
    m, each = storeys(s, first, 3.35, r - .1)
    attic = m >= 3 and s.attic is not False
    top = r + s.get_("parapet", .62)
    st = y0 + first - .95
    bays = [(pitch * i + pier / 2., pitch * (i + 1) - pier / 2.) for i in range(n)]
    every = s.get_("shops", {3: 1, 2: 3 if n > 5 else 2}.get(level, 0))
    shops = [i for i in range(n) if every and (i + (1 if n > 2 else 0)) % int(every) == 0]
    quiet = [i for i in range(n) if i not in shops]
    balcony = s.get_("balconies", 2 if level > 1 else 0)
    if s.plain_front:
        balcony = 0
    rows, low = [], []
    for j in range(m):
        base = y0 + first + each * j
        for i, (a, b) in enumerate(bays):
            deck = balcony and (i + j) % int(balcony) == 0 and not (attic and j == m - 1) and b - a > 2.2
            rows.append((Hole(a + .08, b - .08, base + (.12 if deck else .62), base + each - .42), i, j, deck))
    for i in quiet:
        a, b = bays[i]
        low.append((Hole((a + b) / 2. - min(1.1, (b - a) * .36), (a + b) / 2. + min(1.1, (b - a) * .36), max(y0, f.ground((a + b) / 2.)) + 1.25, st), i))
    brick_top = y0 + first + each * (m - 1) if attic else top - .1
    below = [f.shop_hole(*bays[i], st) for i in shops] + [q[0] for q in low]
    f.wall(s.foot, brick_top, below + [q[0] for q in rows if not (attic and q[2] == m - 1)], s.wall, kind)
    if attic:
        f.wall(brick_top, top - .1, [q[0] for q in rows if q[2] == m - 1], s.metal, PAINT)
        f.moulding(0., w, [(0., brick_top - .12), (.16, brick_top - .12), (.22, brick_top - .04), (.22, brick_top + .06), (0., brick_top + .14)], s.trim, crease=50.)
    for h, i, j, deck in rows:
        d, up = .2, attic and j == m - 1
        f.reveal(h, d, s.metal if up else mix(s.wall, "recess", .3))
        f.glass(h, d, f.room(i, j, lit=.4), "amber" if seed_of(f.key, i, j) < .2 else "glaze", plain=True)
        f.bars(h, d, 3 if h.w > 2.2 else 2, 3 if deck else 2, s.wood, width=.07, border=.085)
        if deck:
            f.balcony(h.a - .1, h.b + .1, h.y - .02, out=1.0, slab=s.trim, rail=s.get_("rail", "black"), plants="yes" if (i * 7 + j * 3) % 4 != 3 else "", key=(i, j), brackets=False)
        elif f.thrift < 3:
            f.sill(h.a - .1, h.b + .1, h.y + .02, .14, s.trim, back=-d)
            if not up and f.thrift < 2:
                f.block(h.a - .08, h.b + .08, h.h - .01, h.h + .24, 0., .04, s.trim, under=False, over=False, ends=False)
    if f.thrift > 2 and not f.low:
        # One long course under each row instead of single sills.
        for j in range(m):
            y = y0 + first + each * j + .62
            f.sill(0., w, y, .1, s.trim)
    if not f.low and f.thrift < 3:
        for i in range(n + 1):
            x = min(max(pitch * i, pier * .5), w - pier * .5)
            lo, hi = max(0., x - pier * .5), min(w, x + pier * .5)
            f.block(lo, hi, st + .4, brick_top - .1, 0., .12, s.wall, kind, under=False, over=False)
    s.st, s.pier = st, pier * .5
    for h, i in low:
        fit_window(f, Spec(s, window="steel", lintel="soldier"), h, 1, ("low", i))
        if level > 1 and f.thrift < 3 and s.green is not False:
            hedge(f, h.a - .3, h.b + .3, f.ground(h.x) + .45, .3, ("g", i), height=.5, trail=.6)
    if shops:
        doors = [] if s.door is False else s.doors_ or (shops[:1] if len(shops) < 3 else shops if every > 1 else shops[1::3])
        for i in shops:
            a, b = bays[i]
            f.shopfront(a, b, y0_at(f, s, a, b), st, s.wood, door=.5 if i in doors else None, key=i, leaves=2 if b - a > 3.2 else 1, leaf=s.leaf or "cedar", riser=.35, trim=None)
            if not f.low:
                f.block(a - .1, b + .1, st, st + .42, 0., .1, s.wood)
            if i in doors and s.canopy is not False:
                f.canopy(a - .2, b + .2, st + .1)
            elif i not in doors and s.awning:
                f.awning(a - .08, b + .08, st + .02, s.cloth, kind="shed", out=1.1, drop=.7)
        f.ledge(0., w, y0 + first - .12, y0 + first + .08, .16, s.trim)
        if f.low:
            f.sheet(0., w, st, st + .42, .1, s.wood)
        name_bays(f, s, [(i, *bays[i]) for i in shops], st + .24, y0 + first - .14, s.wood, doors=doors)
        s.bays_ = [bays[i] for i in shops]
        dress_shop(f, Spec(s, lamps=None, plants=s.get_("plants", ("box",))))
    if not f.low and level > 1:
        g = max(f.ground(0.), f.ground(w))
        edges = [0.] + [v for i in shops for v in bays[i]] + [w]
        for lo, hi in zip(edges[::2], edges[1::2]):
            if hi - lo > .05:
                f.block(lo, hi, s.foot, max(f.ground(lo), f.ground(hi)) + .62, 0., .1, s.get_("base", "stone"), under=False)
    f.moulding(0., w, [(0., r - .28), (.3, r - .28), (.42, r - .2), (.44, r - .06), (.0, r + .02)], s.metal if attic else s.trim, crease=50.)
    f.coping(0., w, top - .16, s.metal if attic else s.trim, over=.08)
    finish_top(f, s, top)


def y0_at(f, s, a, b):
    """The floor of a bay in a long wall: shops on a slope step down with the pavement."""
    if s.level == 1:
        return s.y0
    g = f.ground((a + b) / 2.) + .03
    return g if abs(g - s.y0) > .12 else s.y0


@recipe("office")
def office(f, s):
    """Pale office block: ribbons of bronze glass between soft slabs, fins, a stone base with tall
    windows, green on some ledges, a deep eave."""
    w, r, y0 = f.width, s.roof, s.y0
    first = s.get_("shop_h", 4.7)
    m, each = storeys(s, first, 3.7, r - .3)
    top = r + .8
    pier = min(1.1, .5 + w * .02)
    n = max(1, int(round((w - 2 * pier) / 2.9)))
    pitch = (w - 2 * pier) / n
    st = y0 + first - .9
    level = s.level or 2
    base = s.get_("base", "stone")
    bays = max(1, int(round((w - pier) / 4.4)))
    bp = (w - pier) / bays
    ground = [(pier * .5 + bp * i + .35, pier * .5 + bp * (i + 1) - .35) for i in range(bays)]
    ribbons = [Hole(pier, w - pier, y0 + first + each * j + 1.02, y0 + first + each * j + each - .42, deep=True) for j in range(m)]
    f.wall(y0 + first - .02, top - .1, ribbons, s.wall, FINISH[s.finish])
    f.wall(s.foot, y0 + first, [f.shop_hole(a, b, st) for a, b in ground], base, STONE)
    for j, h in enumerate(ribbons):
        f.reveal(h, .3, mix(s.wall, "recess", .3))
        for i in range(n):
            a, b = pier + pitch * i, pier + pitch * (i + 1)
            lit = seed_of(f.key, i, j) < .3
            seed = .76 + .22 * seed_of(f.key, i, j, 2) if lit else .1 + .5 * seed_of(f.key, i, j, 2)
            if f.low:
                if i % 2 == 0:
                    f.sheet(a, min(w - pier, b + pitch), h.y, h.h, .05, "415468", OFFICE, seed, uv=((0., 1.), (1., 1.), (1., 0.), (0., 0.)))
                continue
            f.sheet(a, b, h.y, h.h, -.3, "415468", OFFICE, seed)
            if i:
                f.post(a, .12, h.y, h.h, -.3, .02 if i % 2 else -.12, s.wood)
        f.moulding(0., w, [(0., h.y - .2), (.2, h.y - .16), (.24, h.y - .08), (.2, h.y), (-.3, h.y + .03)], s.trim, crease=60.)
        f.moulding(0., w, [(0., h.h - .02), (.13, h.h - .02), (.17, h.h + .08), (.13, h.h + .2), (0., h.h + .24)], s.trim, crease=60.)
        if not f.low and (level == 3 or j < 2) and s.green is not False and j % 2 == 0:
            for q in range(max(1, int(w / 7.))):
                a = pier + .4 + (w - 2 * pier - 2.2) * seed_of(f.key, "green", j, q)
                f.rail_box(a + .9, 1.7, h.y + .06, .1, ("green", j, q))
    if not f.low:
        doors = [] if s.door is False else s.doors_ or [bays // 2]
        for i, (a, b) in enumerate(ground):
            f.shopfront(a, b, y0_at(f, s, a, b), st, s.wood, door=.5 if i in doors else None, key=i, leaves=2, leaf="copper", riser=.4, trim="brass", riser_colour=mix(base, "recess", .5))
        for i in doors:
            a, b = ground[i]
            f.canopy(a - .5, b + .5, st + .12, out=1.7, colour="bronze")
        name_bays(f, s, [(i, a, b) for i, (a, b) in enumerate(ground)], st + .1, y0 + first - .3, "bronze", doors=doors)
        for i in range(bays + 1):
            x = min(max(pier * .5 + bp * i, .36), w - .36)
            g = max(f.ground(x - .3), f.ground(x + .3))
            f.block(x - .36, x + .36, s.foot, y0 + first - .25, 0., .16, base, STONE, under=False)
            f.block(x - .42, x + .42, s.foot, g + .5, .1, .24, mix(base, "recess", .35), under=False)
            if s.lamps != "none" and i % 2 == 0:
                f.lantern(x, y0 + 2.5, 1.5, out=.46)
    else:
        for i, (a, b) in enumerate(ground):
            f.sheet(a, b, y0 + .4, st, .05, "glaze", SHOP, f.room("g", i, lit=.99), uv=((0., 1.), (1., 1.), (1., 0.), (0., 0.)))
    f.moulding(0., w, [(0., y0 + first - .3), (.2, y0 + first - .26), (.3, y0 + first - .12), (.3, y0 + first + .02), (0., y0 + first + .1)], s.trim, crease=60.)
    f.moulding(0., w, [(0., r - .34), (.5, r - .22), (.62, r - .12), (.62, r + .06), (.5, r + .14), (0., r + .18)], s.trim, crease=50.)
    f.coping(0., w, top - .16, s.trim)
    finish_top(f, s, top)
    s.st, s.pier, s.bays_ = st, pier * .5, ground
    if not f.low:
        dress_shop(f, Spec(s, lamps=None))


@recipe("glass")
def glass(f, s):
    """Glassy corner block: a grid of tall panes in slim bronze, rounded slab edges, shops below."""
    w, r, y0 = f.width, s.roof, s.y0
    first = s.get_("shop_h", 4.5)
    m, each = storeys(s, first, 3.6, r - .2)
    top = r + .55
    n = max(1, int(round(w / 2.3)))
    pitch = w / n
    st = y0 + first - .8
    f.wall(s.foot, y0 + first, [f.shop_hole(.4, w - .4, st)], s.wall)
    f.wall(r - .2, top - .1, [], s.wall)
    for j in range(m):
        lo = y0 + first + each * j
        for i in range(n):
            if f.low and i % 2:
                continue
            a, b = pitch * i, min(w, pitch * (i + (2 if f.low else 1)))
            lit = seed_of(f.key, i, j) < .3
            seed = .75 + .23 * seed_of(f.key, i, j, 2) if lit else .15 + .5 * seed_of(f.key, i, j, 2)
            f.sheet(a, b, lo, lo + each, -.12 if not f.low else 0., "415468", OFFICE, seed, uv=((0., 1.), (1., 1.), (1., 0.), (0., 0.)))
        if not f.low:
            for i in range(n + 1):
                x = min(max(pitch * i, .06), w - .06)
                f.post(x, .12 if i % 2 else .16, lo, lo + each, -.12, .06 if i % 2 else .16, s.wall)
        f.moulding(0., w, [(-.12, lo - .16), (.2, lo - .14), (.27, lo - .06), (.27, lo + .06), (.2, lo + .14), (-.12, lo + .16)], s.trim, crease=60.)
        if not f.low:
            f.sheet(0., w, lo + each * .30, lo + each * .30 + .07, .0, s.wall)
    f.moulding(0., w, [(-.12, r - .3), (.62, r - .22), (.75, r - .12), (.75, r + .02), (.62, r + .1), (0., r + .14)], s.trim, crease=50.)
    f.coping(0., w, top - .14, s.wall)
    s.shop, s.st, s.pier, s.bays_ = "steel", st, .4, [(.4, w - .4)]
    bays = max(1, int(round((w - .8) / 4.2)))
    k = (entrances(s, bays, [bays // 2]) or [-1])[0]
    for i in range(bays):
        a, b = .4 + (w - .8) * i / bays, .4 + (w - .8) * (i + 1) / bays
        f.shopfront(a, b, y0_at(f, s, a, b), st, s.wood, door=.5 if i == k else None, key=i, leaves=2 if b - a > 3. else 1, leaf="cedar", riser=.3, trim=None)
    if k >= 0:
        f.canopy(max(.2, .4 + (w - .8) * k / bays - .4), min(w - .2, .4 + (w - .8) * (k + 1) / bays + .4), st + .1, out=1.6, colour=s.wood)
    if not f.low:
        dress_shop(f, Spec(s, lamps=None))
    finish_top(f, s, top)


@recipe("deck")
def deck(f, s):
    """Parking deck with planted edges: soft cream spandrels, hanging green, warm light and the roofs
    of parked cars behind, a stair tower with a big P."""
    w, r, y0 = f.width, s.roof, s.y0
    top = r + .95
    first = 3.6
    m, each = storeys(s, first, 3.05, r)
    tower = 3.6 if (s.tower is not False and w > 16.) else 0.
    x0 = tower
    n = max(1, int(round((w - x0) / 5.6)))
    pitch = (w - x0) / n
    rows = []
    for j in range(m):
        lo = y0 + first + each * j
        for i in range(n):
            a, b = x0 + pitch * i + .32, x0 + pitch * (i + 1) - .32
            rows.append((Hole(a, b, lo + 1.02, lo + each - .42, deep=True), i, j))
    ground = [(x0 + pitch * i + .5, x0 + pitch * (i + 1) - .5) for i in range(n)]
    st = y0 + first - .75
    shops = s.shops is not False and (s.level or 2) >= 2
    f.wall(s.foot, top - .1, [q[0] for q in rows] + [f.shop_hole(a, b, st) for a, b in ground], s.wall, FINISH[s.finish], x0=x0)
    dark = "3c2f3c"
    for h, i, j in rows:
        if f.low:
            f.sheet(h.a, h.b, h.y, h.h, .05, dark)
            continue
        f.reveal(h, .3, mix(s.wall, "recess", .3))
        d = -3.2
        f.poly(((h.a, h.h, d), (h.b, h.h, d), (h.b, h.h, -.3), (h.a, h.h, -.3)), "8a7468", light=.62)
        f.sheet(h.a - .3, h.b + .3, h.y - 1., h.h, d, "6b5560", light=(.55, .55, .8, .8))
        f.poly(((h.a + .5, h.h - .05, -1.5), (h.b - .5, h.h - .05, -1.5), (h.b - .5, h.h - .05, -1.3), (h.a + .5, h.h - .05, -1.3)), "lamp", LAMP)
        k = seed_of(f.key, i, j, "car")
        if k < .62:
            c = ["teal", "mustard", "red_cloth", "cream", "sky", "sage"][int(k / .62 * 6)]
            x = h.a + (h.w - 2.4) * seed_of(f.key, i, j, "at") + 1.2
            f.moulding(x - .82, x + .82, [(-1.1, h.y - .5), (-1.0, h.y - .5), (-1.02, h.y - .02), (-1.35, h.y + .34), (-2.6, h.y + .40)], c, crease=20.)
            f.sheet(x - .66, x + .66, h.y + .04, h.y + .28, -1.12, "glaze")
    if not f.low:
        for i in range(n + 1):
            x = min(max(x0 + pitch * i, x0 + .3), w - .3)
            f.block(x - .3, x + .3, y0 + first - .2, r + .1, 0., .16, mix(s.wall, s.trim, .5), under=False)
    for j in range(m + 1):
        lo = y0 + first + each * j
        f.moulding(x0, w, [(0., lo - .08), (.14, lo - .06), (.2, lo + .02), (.2, lo + .84), (.14, lo + .93), (0., lo + .97)], s.trim, crease=50.)
        if f.low:
            if j % 2 == 0:
                f.sheet(x0 + .3, w - .3, lo + .75, lo + 1.12, .24, "leaf")
            continue
        for i in range(n):
            if (i + j) % 2 == 0:
                a, b = x0 + pitch * i + .5, x0 + pitch * (i + 1) - .5
                hedge(f, a, b, lo + .92, .12, ("h", i, j))
    if shops:
        k = [] if s.door is False else [n // 2] if n < 4 else [0, n - 2]
        for i, (a, b) in enumerate(ground):
            f.shopfront(a, b, y0_at(f, s, a, b), st, s.wood, door=.5 if i in k else None, key=i, leaves=1, leaf="cedar", trim=None)
            if i not in k and s.cloth:
                f.awning(a - .1, b + .1, st + .06, s.cloth, kind="shed", out=1., drop=.65)
    else:
        for i, (a, b) in enumerate(ground):
            q = Hole(a, b, f.ground(a) - .6, st, deep=True)
            f.reveal(q, .3, s.wall)
            f.sheet(a, b, q.y, st, -.3 if not f.low else .05, "7a5f5a", FRET, 1., uv=((0., 1.), ((b - a) / 1.5, 1.), ((b - a) / 1.5, 0.), (0., 0.)))
    if tower:
        t = r + 2.6
        c = s.get_("tower_colour", "teal")
        slot = Hole(.8, tower - .8, y0 + 3.2, t - 1.9)
        door_ = None if s.door is False else Hole(tower / 2. - .75, tower / 2. + .75, s.foot, y0 + 2.4, deep=True)
        f.wall(s.foot, t, [slot, door_] if door_ else [slot], c, x1=tower)
        f.reveal(slot, .25, c)
        f.glass(slot, .25, f.room("stair", lit=.99), "amber", plain=True)
        f.bars(slot, .25, 2, max(3, int((slot.h - slot.y) / 1.1)), s.wood, width=.08, border=.09)
        if door_:
            f.reveal(door_, .25, c)
            f.door(tower / 2., 1.4, y0, 2.36, -.25, "cedar", leaves=2, key="stair")
            f.sheet(door_.a, door_.b, s.foot, y0, -.2, "stone")
            f.poly(((door_.a, y0, 0.), (door_.b, y0, 0.), (door_.b, y0, -.25), (door_.a, y0, -.25)), "c9a27e")
            f.sheet(door_.a, door_.b, s.foot, y0, 0., "stone")
            f.doors.append((tower / 2., y0))
            f.canopy(tower / 2. - 1.2, tower / 2. + 1.2, y0 + 2.6, out=1.1, rods=False)
        f.coping(0., tower, t - .02, s.trim)
        back = 3.4
        for p in (((tower, r - .1, 0.), (tower, r - .1, -back), (tower, t, -back), (tower, t, 0.)), ((0., r - .1, -back), (0., r - .1, 0.), (0., t, 0.), (0., t, -back)),
                  ((tower, r - .1, -back), (0., r - .1, -back), (0., t, -back), (tower, t, -back))):
            f.poly(p, c, light=.86)
        f.poly(((0., t + .1, 0.), (tower, t + .1, 0.), (tower, t + .1, -back), (0., t + .1, -back)), "roof")
        if not f.low:
            f.ring(tower / 2., t - .95, 0., .72, .04, hexa("trim"), 14)
            f.ring(tower / 2., t - .95, .6, .72, .06, hexa(s.wood), 14)
            f.write("P", tower / 2., t - 1.36, .07, .56, .82, s.wood, NEON if s.glow else PAINT)
    f.coping(x0, w, top - .16, s.trim)
    finish_top(f, s, top)


def hedge(f, a, b, y, out, key, height=.42, trail=.55):
    """Soft planting along an edge that spills over it."""
    if f.low:
        return
    n = max(2, int(round((b - a) / .62)))
    pts = []
    for i in range(n + 1):
        k = seed_of(f.key, key, i)
        x = a + (b - a) * i / n
        pts.append((x, y + height * (.5 + .6 * k) * (.55 if i in (0, n) else 1.), y - trail * (.25 + .75 * seed_of(f.key, key, i, "t"))))
    for i in range(n):
        (x0, h0, t0), (x1, h1, t1) = pts[i], pts[i + 1]
        c = ("leaf", "leaf2", "leaf3")[int(seed_of(f.key, key, i, "c") * 3)]
        o = out + .16
        f.poly(((x0, t0, o), (x1, t1, o), (x1, y + .1, o + .12), (x0, y + .1, o + .12)), c, light=(.66, .66, .95, .95), normals=[(0., -.1, 1.)] * 2 + [(0., .3, 1.)] * 2)
        f.poly(((x0, y + .1, o + .12), (x1, y + .1, o + .12), (x1, h1, o - .1), (x0, h0, o - .1)), c, light=(.95, .95, 1.12, 1.12), normals=[(0., .3, 1.)] * 2 + [(0., 1., .4)] * 2)
        f.poly(((x0, h0, o - .1), (x1, h1, o - .1), (x1, y, out - .3), (x0, y, out - .3)), c, light=(1.12, 1.12, .8, .8))


# --- sides and backs -----------------------------------------------------------------------------------------

@recipe("plain")
def plain(f, s):
    """A quiet side or back wall: a few windows, a rain pipe, a service door, ivy or an old painted word."""
    w, r = f.width, s.roof
    kind = FINISH[s.finish]
    top = r + s.get_("parapet", .42)
    base = s.get("from_")
    start = s.y0 if base is None else max(base, s.y0 if not s.step else base)
    close = (s.level or 1) >= 2 or s.close                # someone may stand in front of it
    level = max(y for _, y in s.profile) - min(y for _, y in s.profile) < .3
    if s.hidden:
        f.wall(s.foot, top - .06, [], s.wall, kind)
        cheap_top(f, s, top)
        return
    rows = []
    eave = r if level else min(y for _, y in s.profile)
    tall = eave - start
    if w > 2.6 and tall > 2.6 and s.windows is not False:
        grand = tall > 9. and w > 5.                      # the upper floors of a hotel or an apartment house: seen from all over town
        ww, wh = s.get_("win", (1.5, 2.05) if grand else (1.05, 1.65))
        floors = max(1, int(round(tall / 3.9)))
        n = s.bays or max(1, int(round(w / s.get_("bay", 3.3 if grand else 4.4))))
        if f.low and grand:                               # every second one, twice the size
            n, floors, ww, wh = (n + 1) // 2, (floors + 1) // 2, ww * 1.5, wh * 1.3
        elif f.low:
            while n * floors > 10 and n > 1:
                n -= 1
        for j in range(floors):
            lo = start + tall / floors * j
            for i in range(n):
                if grand and (j or base is not None):
                    pass
                elif f.low or (j == 0 and base is None and seed_of(f.key, "skip", i) < .5) or seed_of(f.key, "skip", i, j) < .12:
                    if not f.low or (i + j) % 2:
                        continue
                c = w * (i + .5) / n
                y = max(start + .5, lo + min(1.35, tall / floors - wh - .6))
                h = min(y + wh, eave - .5)
                if h - y > .9:
                    rows.append((Hole(c - ww / 2., c + ww / 2., y, h, .13 if s.finish == "brick" and close else 0.), i, j))
        if grand:
            for j in range(0, floors, 2 if f.low else 4):     # a band round the house every few floors
                y = start + tall / floors * j
                if y > start + 3.:
                    f.sheet(0., w, y - .02, y + .24, .06, s.trim)
            f.sheet(0., w, eave - .5, eave - .12, .07, s.trim)
    door = None
    if s.service and s.door is not False and w > 5. and base is None:
        c = w * s.get_("service_at", .3 + .4 * seed_of(f.key, "service"))
        door = Hole(c - .6, c + .6, s.foot, s.y0 + 2.25, deep=True)
        rows = [q for q in rows if not (q[2] == 0 and abs(q[0].x - c) < 1.4)]
    holes = ([door] if door else []) + ([q[0] for q in rows] if close else [])
    f.wall(s.foot if base is None else base - .3, (top - .1) if level else eave, holes, s.wall, kind)
    for h, i, j in rows:
        if close:
            fit_window(f, Spec(s, window=s.get_("window", "sash"), lintel="brick" if s.finish == "brick" else "stone", reveal=.13), h, 1, (j, i), lit=.3)
        else:
            c = seed_of(f.key, "curtain", i, j)
            f.sheet(h.a, h.b, h.y, h.h, .025, "amber" if c < .2 else "glaze", WINDOW, f.room(j, i, lit=.3))
            if not f.low:
                f.poly(((h.a - .1, h.y - .13, .1), (h.b + .1, h.y - .13, .1), (h.b + .1, h.y, .1), (h.a - .1, h.y, .1)), s.trim)
                if not s.step:
                    f.sheet(h.a - .1, h.b + .1, h.h, h.h + .2, .03, s.trim if s.finish != "brick" else mix(s.wall, "wine", .4))
    if door:
        f.reveal(door, .2, s.wall)
        f.door(door.x, 1.14, s.y0, 2.2, -.2, s.get_("wood", "petrol"), key="service", glass=False, handle="copper")
        f.poly(((door.a, s.y0, 0.), (door.b, s.y0, 0.), (door.b, s.y0, -.2), (door.a, s.y0, -.2)), "stone")
        f.sheet(door.a, door.b, door.y, s.y0, 0., "stone")
        f.step(door.a - .1, door.b + .1, s.y0, .4)
        f.gooseneck(door.x, s.y0 + 2.62, out=.5)
        f.doors.append((door.x, s.y0))
    if not f.low and base is None:
        g = max(f.ground(0.), f.ground(w))
        f.block(0., w, s.foot, g + .35, 0., .05, mix(s.wall, "recess", .5), kind, under=False)
        if w > 4.:
            f.pipe(w - .5 if seed_of(f.key, "pipe") < .5 else .5, g - .3, eave + .1)
        if w > 7. and s.service:
            x = w * (.62 if seed_of(f.key, "meter") < .5 else .2)
            f.block(x, x + .55, g + .9, g + 1.6, 0., .2, "unit")
            f.block(x + .7, x + 1.0, g + 1.0, g + 1.4, 0., .16, "sage")
    if s.vine:
        g = f.ground(1.) if base is None else base
        f.vine(w * .1, min(w, w * .1 + 3.4), g - .1, min(eave - .6, g + 5.4), key="vine", amount=int(s.vine) if not isinstance(s.vine, bool) else 30)
    if s.wall_sign and not f.low:
        size = min(1.15, w * .8 / (.8 * len(s.wall_sign)))
        y = max(start + .5, eave - size - .75)
        f.write(s.wall_sign, w * s.get_("sign_at", .5), y, .012, size * .82 * len(s.wall_sign), size, mix(s.wall, "trim", .62), kind)
    if not level:
        gable_field(f, s, eave, kind)
    elif s.step or not close:
        cheap_top(f, s, top)
    else:
        f.coping(0., w, top - .14, s.trim, h=.14, over=.05)
        finish_top(f, s, top)


def cheap_top(f, s, top):
    """A parapet cap of three plain strips, for walls nobody stands in front of."""
    w, lo, t = f.width, min(y for _, y in s.profile), -.3
    e = f._end
    f.sheet(0., w, top - .13, top, .05, s.trim)
    if f.low:
        return
    f.poly(((e(0., .05), top, .05), (e(w, .05), top, .05), (e(w, t), top, t), (e(0., t), top, t)), s.trim, light=1.05)
    f.poly(((e(w, t), lo - .05, t), (e(0., t), lo - .05, t), (e(0., t), top, t), (e(w, t), top, t)), s.get_("back", mix(s.wall, "recess", .35)), light=.84)
    for x, k in ((0., -1), (w, 1)):
        if f._open(x) and not f._butt(x):
            x += k * .003
            p = ((x, lo - .05, t), (x, lo - .05, 0.), (x, top, .05), (x, top, t))
            f.poly(p if k < 0 else p[::-1], s.wall, light=.9)


def gable_field(f, s, eave, kind, cap=.4):
    """The part of a wall above the eaves that follows the roof line, with a sloping coping."""
    line = [(x, y + cap) for x, y in s.profile]
    pts = [(0., eave - .004), (f.width, eave - .004)] + line[::-1]
    f.poly([(x, y, 0.) for x, y in pts], s.wall, kind, mapping=[(.5, .5)] * len(pts))
    lo = min(y for _, y in s.profile) - .1
    for (x0, v0), (x1, v1) in zip(line, line[1:]):
        if x1 - x0 < .02:
            continue
        rake(f, x0, v0, x1, v1, s.trim)
        if f.low:
            continue
        f.poly(((x1, lo, -.32), (x0, lo, -.32), (x0, v0, -.32), (x1, v1, -.32)), mix(s.wall, "recess", .35), light=.8)
