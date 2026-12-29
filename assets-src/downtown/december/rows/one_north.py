"""ONE City Plaza, looking north from the fountains.

    python assets-src/downtown/december/frontage.py all dt_p0204_m0730
    python -c "from tools.install_december_buildings import install; install('dt_p0204_m0730')"

The 103 N Main St photographs show the order of the shops and balconies.
https://burroughsandchapinleasing.com/portfolio/103-n-main-street/
https://www.cantina76.com/greenville
https://bloombridal.com/faqs
The bistro photographs show the arches, woodwork, canopy and bulbs.
https://familydestinationsguide.com/southern-bistro-south-carolina/
"""
from frontage_parts import BRICK, NEON, Hole
from frontage_styles import cheap_top, plain, recipe


# The pedestrian plaza has no road centreline. Its shop walls used to get
# the same service windows as the back of this block. Keep the City's hull,
# street-side pieces, roof and distant silhouette. Each door has its own grade.
ROWS = {
    "dt_p0204_m0730": dict(walls={
        wall: dict(style="plain", do="one_north", family="plain rust", parapet=.42, face=wall, fixed_floor=True,
                   service=wall in ("SW2", "E4"))
        for wall in ("S3", "SW1", "S5", "E4", "S7", "SW2")
    })
}

IRON = "414149"
RED = "ab443b"


def glazing(f, h, i, tint, arch=False):
    f.reveal(h, .17, tint, sill=True)
    f.glass(h, .17, f.room("upper", i, lit=.6), plain=True)
    f.bars(h, .17, 2, 2, "bronze" if arch else IRON, width=.08)
    f.sill(h.a - .1, h.b + .1, h.y, .13, tint)
    if arch:
        f.arch_band(h, .15, .07, tint, key=False)


def store(f, a, b, top, key, x=None, wood=IRON):
    # Set the back of the opening just behind the actual wall. The door
    # stays where the player can interact, including in the narrow passage.
    c = (a + b) / 2 if x is None else x
    y = max(f.ground(c + dx) for dx in (-.45, 0., .45)) + .03
    mouth = 2.38  # double leaf and two sidelights
    door = None if x is None else (.5 if b - a <= mouth + .1 else (x - a - mouth / 2) / (b - a - mouth))
    # The daylight on the far side of the passage can show through the
    # clearances between the two leaves and above the glass transoms.
    f.sheet(a, b, top - .07, top + .01, -.17, wood)
    if x is not None:
        f.sheet(x - .96, x + .96, y - .04, y + 2.34, -.55, "black")
    f.shopfront(a, b, y, top, wood, door=door, leaves=2, key=key,
                riser=.4, deep=.53, trim="bisque", leaf="cedar" if wood == "walnut" else wood)


def main(f, s):
    w = f.width
    # Cantina 76 and the shared entrance to Sip align with the two existing
    # interaction points, 10.9 and 19.3 metres along the surveyed wall.
    shops = [(.6, 4.2, None), (4.8, 8.7, None), (9.15, 12.65, 10.9),
             (13.1, 16.9, None), (17.25, 21.35, 19.3), (25.35, 27.65, 26.5),
             (29.05, w - .32, 30.24)]
    cut = [f.shop_hole(a, b, 3.52) for a, b, _ in shops]
    f.wall(s.foot, 4.42, cut, IRON, BRICK)
    for i, (a, b, door) in enumerate(shops):
        store(f, a, b, 3.52, i, door, "black" if i == 5 else "5c6065")
    f.ledge(0, w, 4.36, 4.53, .17, "steel")
    f.fascia(6.5, 15.3, 3.55, 4.35, IRON, "CANTINA 76", "white", None, glow=True, size=.57)
    for x in (7.8, 14.):
        f.gooseneck(x, 4.33, colour=RED)
    f.awning(9.06, 12.74, 3.51, "ink", second="steel", kind="shed", out=1.44, drop=.53)
    f.canopy(17.05, 21.55, 3.59, colour=RED, rods=False)
    f.fascia(21.75, 24.45, 2.7, 3.4, "eggplant", "SIP", glow=True)
    f.fascia(24.45, 28.55, 3.55, 4.34, "black", "BLOOM BRIDAL", line="trim", glow=True)
    f.write("103", 30.24, 3.73, .045, 1.22, .42, "cream", NEON)
    f.blade(34.8, 4.2, "flower", "forest", "cream", size=1.15)
    for x in (4.5, 17.08, 28.38, w - .17):
        f.lantern(x, 2.56)

    # Four projecting red steel balconies, alternating with paired windows.
    windows = []
    for i in range(4):
        x = 3.3 + 8.5 * i
        windows += [Hole(x - 1., x + 1., 6.1, 8.76, deep=True),
                    Hole(x + 3.28, x + 5.22, 6.85, 8.76, deep=True)]
    f.wall(4.42, s.roof + .34, windows, "ead5b9", BRICK)
    for i, h in enumerate(windows):
        glazing(f, h, i, "stone")
        if i % 2 == 0:
            x = h.x
            f.block(x - 1.7, x + 1.7, 5.87, 6.09, 0., 1.22, RED)
            f.railing(x - 1.65, x + 1.65, 6.09, 1.17, RED, pitch=.33)
            f.canopy(x - 1.55, x + 1.55, 9.02, colour="sky", rim="stone", lamps=False, rods=False)
            for dx in (-1.48, 0., 1.48):
                f.block(x + dx - .065, x + dx + .065, 9.15, 9.33, 0., 1.47, RED)
    f.ledge(0., w, 10., 10.13, .12, "taupe")
    f.ledge(0., w, s.roof + .21, s.roof + .42, .18, "steel")
    # Bulbs above the Sip terrace. Keep all of the roof deck and its hull.
    y = s.roof + .42
    for i in range(5):
        x = 1. + 8.5 * i
        f.tube(x, -.15, y, y + 1.52, .046, .046, IRON)
        if i:
            f.string_lights((x - 8.5, y + 1.45, -.15), (x, y + 1.45, -.15), sag=.41, n=8)


def bistro(f, s):
    w = f.width
    diagonal = s.face == "SW1"
    # The awning faces the plaza. The east entry is the existing
    # Sassafras access point, about 7.5 m into the pedestrian passage.
    if diagonal:
        shops = [(.52, 5.4, None), (5.92, 11.37, None), (12., w - .6, 14.45)]
        count = 6
    elif s.face == "S5":
        shops = [(.4, w - .4, None)]
        count = 1
    else:
        shops = [(.5, 5.1, None), (5.7, 9.3, 7.5), (9.9, 14.15, None)]
        count = 10
    upper = [Hole((i + .5) * w / count - .84, (i + .5) * w / count + .84, 5., 7.57, .82, True)
             for i in range(count)]
    cut = [f.shop_hole(a, b, 3.23) for a, b, _ in shops]
    # The northern end of the passage has simpler, high-silled panes.
    passage = []
    if s.face == "E4":
        for i in range(5, count):
            x = upper[i].x
            upper[i].rise = 0.
            passage.append(Hole(x - .74, x + .74, 1.39, 3.22, deep=True))
    f.wall(s.foot, s.roof + .34, cut + upper + passage, "dfc9a3", BRICK)
    for i, h in enumerate(upper + passage):
        glazing(f, h, i, "b99b78", h.rise > 0.)
    f.ledge(0., w, 4.32, 4.52, .17, "sand")
    f.ledge(0., w, 8.46, 8.61, .15, "sand")
    for i, (a, b, door) in enumerate(shops):
        store(f, a, b, 3.23, i, door, "walnut")
    if diagonal:
        f.awning(.31, 11.62, 3.98, "267570", second="30847b", out=1.95, drop=.72)
        f.block(.31, 11.62, 3.23, 3.76, 1.88, 1.97, "267570")
        f.write("SASSAFRAS", 5.97, 3.28, 1.99, 4.41, .43, "lamp", NEON)
        f.string_lights((.4, 3.07, 1.8), (11.55, 3.07, 1.8), sag=.19, n=19)
        f.blade(14.45, 4.22, "flower", "walnut", "pink", line="honey", size=1.25)
        for x in (11.7, w - .32):
            f.lantern(x, 2.57)
    elif s.face == "E4":
        f.fascia(5.35, 9.65, 3.34, 4.17, "petrol", "SASSAFRAS", glow=True)
        for x in (5.4, 9.6):
            f.lantern(x, 2.46)


@recipe("one_north")
def one_north(f, s):
    if f.low:
        plain(f, s)
        return
    if s.face == "S3":
        main(f, s)
    elif s.face in ("S7", "SW2"):
        # Cream return and recessed, green-shaded windows behind the bistro.
        w = f.width
        cut = f.shop_hole(.55, w - .55, 3.12)
        windows = [Hole(x - .88, x + .88, y, y + 1.74, deep=True)
                   for y in (4.62, 7.87) for x in (w * .2, w * .5, w * .8)]
        f.wall(s.foot, s.roof + .34, [cut, *windows], "butter")
        for i, h in enumerate(windows):
            glazing(f, h, i, "bisque")
        store(f, cut.a, cut.b, cut.h, "return", w * .5, "forest")
        f.awning(.32, w - .32, 3.81, "teal_cloth", second="petrol", drop=.73)
        f.lantern(.26, 2.44)
        f.lantern(w - .26, 2.44)
    else:
        bistro(f, s)
    cheap_top(f, s, s.roof + .42)
