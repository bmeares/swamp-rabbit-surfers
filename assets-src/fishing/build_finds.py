"""What else lives in the water or has fallen into it, and the tackle: added to the fish by build_fish.py.

Animals and finds look along +X with +Y up and are about one unit long; the rod is in meters and stands on its butt.
"""
import os
import numpy as np
from PIL import Image, ImageDraw, ImageFont, ImageFilter
from scipy.interpolate import PchipInterpolator
from solids import *
from paint import *

F = None                      # build_fish: its sheet and its cells
FONTS = os.path.realpath(os.path.join(os.path.dirname(__file__), "../../game/ui/fonts"))


def smooth(points, n=16):
    p = np.asarray(points, float)
    return PchipInterpolator(np.linspace(0, 1, len(p)), p, axis=0)(np.linspace(0, 1, n))


def by_height(p, stops, y0, y1, seed=None, blotch=None):
    """paint a part from its belly to its back"""
    y = (p["pos"][:, 1] - y0) / (y1 - y0)
    c = ramp(y, stops)
    if blotch:
        m = noise(p["pos"][:, 0] * blotch[1] + 9, p["pos"][:, 2] * blotch[1] + p["pos"][:, 1] * 3 + 9, seed or 4)
        c = mix(c, rgb(blotch[0]), step(.56, .70, m) * step(.35, .6, y) * blotch[2])
    p = dict(p)
    p["col"] = np.concatenate([c, p["col"][:, 3:4]], 1)
    return p


def eye(cell, at, r, look, up=(0, 1, 0), flat=.8):
    """a ball with the painted eye of a cell, looking along `look`"""
    look = np.asarray(look, float) / np.linalg.norm(look)
    s = np.cross(up, look); s /= np.linalg.norm(s)
    u = np.cross(look, s)
    e = ball((0, 0, 0), (r, r, r * flat), "#ffffff", 1.0, 15, 11, rot((1, 0, 0), np.pi / 2))
    q = e["pos"] / np.array([r, r, r * flat])
    e["uv"] = F.uv_in(cell, F.BOX["eye"], .5 + q[:, 0] * .47, .5 - q[:, 1] * .47)
    return moved(e, at, np.stack([s, u, look], 1))


# --- animals ----------------------------------------------------------------------------------------------------------
def crayfish():
    shell, tip, dark = "#a4512f", "#e08a45", "#6d3220"
    back = lambda c: hexed(c, .75)
    parts = [tube(smooth([(.46, .02, 0), (.40, .025, 0), (.30, .03, 0), (.18, .035, 0), (.06, .03, 0), (.02, .03, 0)], 12), smooth([[.006], [.040], [.082], [.108], [.112], [.090]], 12)[:, 0], back(shell), .75, 14, .86)]
    parts.append(tube(smooth([(.165, .115, .0), (.13, .128, .05), (.09, .120, .085)], 7), .007, back(dark), .5, 5))
    parts.append(tube(smooth([(.165, .115, .0), (.13, .128, -.05), (.09, .120, -.085)], 7), .007, back(dark), .5, 5))
    for i in range(6):
        x, r = .015 - i * .062, .098 - i * .0065
        parts.append(ball((x, .020 - .0016 * i * i, 0), (.047, r * .74, r), back(shell if i % 2 == 0 else "#b8613a"), .75, 14, 8))
    for a in (-.75, -.38, 0, .38, .75):
        parts.append(moved(ball((-.075, 0, 0), (.080, .014, .040), back(tip if a else "#b8613a"), .6, 10, 6), (-.345, -.030, a * .05), rot((0, 1, 0), a)))
    for s in (1, -1):
        parts.append(tube(smooth([(.24, .0, s * .07), (.33, .015, s * .19), (.47, .02, s * .215)], 8), smooth([[.022], [.027], [.036]], 8)[:, 0], back(shell), .7, 8))
        parts.append(ball((.565, .025, s * .205), (.115, .046, .066), back("#b8562f"), .75, 14, 9))
        parts.append(tube(smooth([(.62, .025, s * .245), (.70, .028, s * .262), (.79, .024, s * .218)], 9), smooth([[.034], [.026], [.006]], 9)[:, 0], back(tip), .7, 8))
        parts.append(tube(smooth([(.63, .028, s * .165), (.70, .032, s * .150), (.775, .026, s * .186)], 9), smooth([[.027], [.021], [.005]], 9)[:, 0], back(tip), .7, 8))
        for k in range(4):
            x = .20 - k * .058
            parts.append(tube(smooth([(x, .0, s * .085), (x + .02 - k * .02, .045, s * .205), (x + .03 - k * .035, -.075, s * .275)], 9), smooth([[.013], [.011], [.004]], 9)[:, 0], back("#b8613a"), .5, 6))
        parts.append(tube(smooth([(.42, .03, s * .025), (.66, .12, s * .10), (.86, .10, s * .30)], 12), smooth([[.007], [.005], [.0022]], 12)[:, 0], back(dark), .5, 5))
        parts.append(tube(smooth([(.43, .03, s * .018), (.52, .07, s * .035), (.58, .075, s * .07)], 7), smooth([[.006], [.004], [.002]], 7)[:, 0], back(dark), .5, 5))
        parts.append(tube([(.375, .055, s * .040), (.395, .082, s * .055)], .013, back(shell), .5, 6))
        parts.append(ball((.400, .098, s * .058), .025, "#17120f", 1.0, 10, 8))
        parts.append(ball((.413, .108, s * .066), .0065, "#ffffff", 1.0, 6, 5))
    F.MODELS["crayfish"] = join(*parts)


def slider():
    n = "yellow_bellied_slider"
    # the shell, painted from above: plates with a yellow stroke each
    box = (0, 0, F.CW, F.BODY_H)
    u, v = F.field(box)
    x, z = (.5 - u) * 2, (v - .5) * 2
    mids = [(.72, 0), (.38, 0), (.02, 0), (-.34, 0), (-.68, 0)] + [(a, s * .56) for a in (.55, .20, -.17, -.52) for s in (1, -1)]
    d = np.stack([np.hypot((x - a) * 1.05, (z - b) * .80) for a, b in mids])
    o = np.sort(d, axis=0)
    own = np.argmin(d, axis=0)
    img = ramp(np.hypot(x, z), [(0, "#4b5a34"), (.8, "#3b4a2b"), (1, "#2f3b24")])
    gap = o[1] - o[0]
    img = mix(img, rgb("#c9b04a"), (np.abs(x - np.array([m[0] for m in mids])[own] + .05 * np.sin(z * 7)) < .034) * (np.array([abs(m[1]) for m in mids])[own] > .1) * step(.05, .10, gap) * .92)
    img = mix(img, rgb("#6f7a3e"), np.exp(-((o[0] - .13) / .035) ** 2) * (np.array([abs(m[1]) for m in mids])[own] < .1) * .7)
    img = mix(img, rgb("#20291a"), 1 - step(.012, .050, gap))
    r = np.hypot(x, z)
    a = np.arctan2(z, x)
    rim = step(.80, .84, r)
    plate = np.abs(((a / (2 * np.pi)) * 22) % 1 - .5)
    img = mix(img, mix(np.broadcast_to(rgb("#44522f"), img.shape), rgb("#d6bb4f"), 1 - step(.10, .17, plate)), rim)
    img = mix(img, rgb("#20291a"), np.maximum(np.exp(-((r - .82) / .016) ** 2), rim * step(.455, .485, plate)) * .8)
    F.put(n, box, img, .55)
    F.eye_paint(n, "#d9b53c", "#17130f", "#241c16", .52, "#5c6a3a", .36, .42)
    R_, A = np.meshgrid(np.concatenate([np.linspace(0, .86, 9), [.95, 1.0, 1.0]]), np.linspace(0, 2 * np.pi, 33), indexing="ij")
    y = .235 * (1 - np.clip(R_, 0, 1) ** 2.3) ** .62 + .018 * (R_ > .9)
    y[-1] = -.030
    px, pz = .40 * R_ * np.cos(A) - .02, .325 * R_ * np.sin(A)
    top = part(np.stack([px, y, pz], -1).reshape(-1, 3), grid(R_.shape[0], R_.shape[1], True), F.uv_in(n, box, (.5 - R_ * np.cos(A) * .5).ravel(), (.5 + R_ * np.sin(A) * .5).ravel()), "#ffffff", .9)
    skin, yellow = "#55643a", "#e8c44c"
    parts = [top, ball((-.02, -.030, 0), (.375, .070, .300), yellow, .4, 20, 9)]
    for a_, b_ in ((.13, .12), (.13, -.12)): parts.append(ball((a_, -.088, b_), (.035, .012, .030), "#4a3a20", .3, 8, 5))
    neck = tube(smooth([(.29, .00, 0), (.39, .015, 0), (.47, .055, 0)], 8), smooth([[.075], [.064], [.058]], 8)[:, 0], skin, .6, 12)
    head = by_height(ball((.525, .085, 0), (.100, .076, .078), skin, .7, 18, 12), [(0, "#e8d58a"), (.34, "#c8b458"), (.46, skin), (1, "#4a5833")], .012, .158)
    parts += [neck, head, by_height(ball((.590, .072, 0), (.052, .048, .052), skin, .7, 14, 9), [(0, "#e8d58a"), (.40, "#d2bf66"), (.52, skin), (1, "#4a5833")], .028, .118)]
    for s in (1, -1):
        parts.append(tube(smooth([(.500, .125, s * .062), (.470, .092, s * .076), (.480, .050, s * .070)], 8), smooth([[.011], [.024], [.012]], 8)[:, 0], yellow, .6, 7, .5))       # the yellow patch behind the eye
        parts.append(eye(n, (.562, .110, s * .054), .030, (.45, .10, s), flat=.7))
        parts.append(tube(smooth([(.640, .072, s * .006), (.622, .058, s * .034), (.575, .040, s * .056)], 7), .0046, "#2a2416", .3, 5))      # the corners of the mouth hang
        for k in (0, 1): parts.append(tube(smooth([(.33 + .02 * k, .045 - .03 * k, s * (.060 + .006 * k)), (.40, .062 - .04 * k, s * .058), (.462, .080 - .05 * k, s * .060)], 7), .0055, yellow, .5, 5))
        for fx, out, back in ((.20, .36, .06), (-.26, .30, -.10)):
            leg = tube(smooth([(fx, -.030, s * .20), (fx + back * .6, -.050, s * (out - .03)), (fx + back * 1.5, -.085, s * (out + .035))], 9), smooth([[.060], [.056], [.040]], 9)[:, 0], skin, .5, 10, .72)
            parts.append(leg)
            for k in (-1, 0, 1): parts.append(tube([(fx + back * 1.5 + k * .024, -.090, s * (out + .035)), (fx + back * 1.9 + k * .034 + .01, -.105, s * (out + .085))], [.010, .002], "#d9cf9a", .5, 5))
            parts.append(tube(smooth([(fx, .025, s * .215), (fx + back * .7, .000, s * (out - .02)), (fx + back * 1.4, -.045, s * (out + .02))], 7), .0065, yellow, .5, 5))
    parts.append(tube(smooth([(-.38, -.02, 0), (-.46, -.035, .02), (-.52, -.05, .05)], 7), smooth([[.030], [.018], [.004]], 7)[:, 0], skin, .5, 7))
    F.MODELS[n] = join(*parts)


def bullfrog():
    n = "american_bullfrog"
    F.eye_paint(n, "#d6a83a", "#17130f", "#2b331c", .50, "#6d8f3d", .16, 0.0)
    coat_ = [(0, "#f2ecca"), (.30, "#e6dfae"), (.46, "#98ab58"), (.75, "#6f8f3c"), (1, "#5d7d34")]
    dots = ("#465a2b", 9.0, .7)
    parts = [by_height(moved(ball((0, 0, 0), (.300, .185, .245), "#ffffff", .8, 26, 15), (-.05, .045, 0), rot((0, 0, 1), .30)), coat_, -.15, .24, 5, dots),
             by_height(ball((.185, .135, 0), (.205, .125, .222), "#ffffff", .85, 26, 15), [(0, "#f4eecb"), (.36, "#efe8bd"), (.44, "#a3b75c"), (.75, "#78993f"), (1, "#6a8a39")], .010, .260, 6, dots)]
    a = np.linspace(-1.22, 1.22, 17)
    parts.append(tube(np.stack([.185 + .206 * np.cos(a), .122 + .012 * np.cos(a * 2.4), .223 * np.sin(a)], 1), .0062, "#38461f", .4, 5))        # the mouth, wide and content
    for s in (1, -1):
        parts.append(ball((.155, .250, s * .125), (.066, .062, .058), "#7f9f45", .8, 14, 10))
        parts.append(eye(n, (.170, .262, s * .142), .053, (.55, .10, s), flat=.86))
        parts.append(ball((.075, .165, s * .206), (.040, .042, .014), "#8a7a3c", .6, 12, 7))
        parts.append(ball((.075, .165, s * .216), (.015, .016, .008), "#5c5a2c", .6, 8, 6))
        parts.append(by_height(tube(smooth([(-.24, .02, s * .15), (-.08, .035, s * .30), (.075, -.045, s * .315)], 12), smooth([[.080], [.098], [.050]], 12)[:, 0], "#ffffff", .8, 12), coat_, -.15, .20, 5, dots))
        parts.append(tube(smooth([(.075, -.045, s * .315), (-.05, -.105, s * .330), (-.20, -.125, s * .300)], 9), smooth([[.048], [.040], [.028]], 9)[:, 0], "#7d9a48", .8, 9))
        for k in range(4): parts.append(tube(smooth([(-.19, -.130, s * .300), (-.04, -.140, s * (.315 + .030 * (k - 1))), (.11 - .02 * abs(k - 1.5), -.142, s * (.32 + .055 * (k - 1)))], 7), smooth([[.017], [.013], [.012]], 7)[:, 0], "#8aa653", .8, 6))
        parts.append(tube(smooth([(.16, .03, s * .175), (.185, -.065, s * .225), (.205, -.125, s * .200)], 9), smooth([[.050], [.036], [.027]], 9)[:, 0], "#8aa653", .8, 9))
        for k in range(3): parts.append(tube([(.205, -.132, s * .200), (.275, -.140, s * (.200 + .045 * (k - 1)))], [.014, .012], "#a9bd6c", .8, 6))
    F.MODELS[n] = join(*parts)


# --- finds ------------------------------------------------------------------------------------------------------------
def rubber_duck():
    """the ducks of the Derby (party/duck_derby_duck.gd), one of which never crossed the finish"""
    n = "rubber_duck"
    y, beak, ink = "#ffd23f", "#ff8a1f", "#1d1a22"
    k = .62
    def blob(at, r, c, gloss=.8, a=0.0, seg=16):
        return moved(ball((0, 0, 0), (r[2] * k, r[1] * k, r[0] * k), c, gloss, seg, max(6, seg * 2 // 3)), (-at[2] * k, at[1] * k, at[0] * k), rot((0, 0, 1), -a))
    parts = [blob((0, .276, .036), (.57, .431, .71), y, .8, 0, 24), blob((0, .854, -.341), (.417, .386, .40), y, .8, 0, 22)]
    for s in (-1, 1):
        parts += [blob((.134 * s, .501, .617), (.153, .157, .291), y, .8, -.557), blob((.465 * s, .31, .086), (.155, .204, .38), "#eec23a", .8, -.21)]
        parts += [blob((.206 * s, .927, -.690), (.054, .070, .048), ink, 1.0), blob((.206 * s + .010, .952, -.732), (.017, .017, .017), "#fff7df", 1.0, 0, 8), blob((.281 * s, .804, -.634), (.052, .026, .034), "#ff9d4f", .5)]
    parts += [blob((0, .726, -.744), (.181, .048, .146), "#f08024", .7, -.033), blob((0, .752, -.762), (.203, .023, .162), "#a33b25", .6, .074), blob((0, .786, -.753), (.211, .054, .182), beak, .7, .11)]
    # its number, on both sides
    box = (384, 0, 120, 120)
    im = Image.new("RGB", (480, 480), "#ffd23f")
    d = ImageDraw.Draw(im)
    d.ellipse((24, 24, 456, 456), fill="#fff6df", outline="#2f6fa8", width=26)
    f = ImageFont.truetype(os.path.join(FONTS, "fraunces/Fraunces.ttf"), 300)
    try: f.set_variation_by_axes([144, 700, 0, 0])
    except Exception: pass
    d.text((240, 232), "7", font=f, fill="#24557f", anchor="mm")
    F.put("finds", box, np.asarray(im.resize((int(box[2]) * F.S, int(box[3]) * F.S), Image.LANCZOS)) / 255, .5)
    for s in (1, -1):
        t, m = np.meshgrid(np.linspace(0, 1, 6), np.linspace(0, 2 * np.pi, 21), indexing="ij")
        px, py = .155 + .100 * t * np.cos(m), .175 + .100 * t * np.sin(m)
        q = 1 - ((px + .022) / (.71 * k)) ** 2 - ((py - .276 * k) / (.431 * k)) ** 2
        pz = s * (.57 * k * np.sqrt(np.clip(q, 0, 1)) + .006)
        parts.append(part(np.stack([px, py, pz], -1).reshape(-1, 3), grid(6, 21, s > 0), F.uv_in("finds", box, (.5 - s * -.5 * t * np.cos(m)).ravel(), (.5 - .5 * t * np.sin(m)).ravel()), "#ffffff", 1.0))
    F.MODELS[n] = moved(join(*parts), (-.06, -.20, 0))


def bike_bell():
    steel, dark = "#c9d2d6", "#6f7a80"
    a = np.linspace(0, np.pi / 2, 9)
    dome = [(.40 * np.sin(t), .06 + .30 * np.cos(t)) for t in a]
    parts = [lathe([(0, .365)] + [(.055, .362), (.055, .372)][:1] + dome[1:] + [(.405, .035), (.375, .035)], steel, 1.0, 30),
             lathe([(0, .392), (.034, .388), (.046, .372), (.046, .345)], "#e0b34a", 1.0, 14),
             lathe([(.330, .040), (.330, -.03), (.12, -.05), (0, -.05)], dark, .8, 24)]
    for k in range(18):         # a ring of dimples round the edge
        t = k / 18 * 2 * np.pi
        parts.append(ball((.352 * np.cos(t), .176, .352 * np.sin(t)), .016, "#93a0a6", 1.0, 7, 5))
    parts.append(tube(smooth([(.30, .0, .18), (.46, .015, .24), (.56, .05, .22)], 8), smooth([[.030], [.028], [.036]], 8)[:, 0], dark, .8, 8, .6))
    parts.append(ball((.575, .058, .215), (.058, .030, .050), "#24282b", .6, 10, 7))
    parts.append(tube([(0, -.05, 0), (0, -.15, 0)], .07, dark, .7, 12))
    c = np.linspace(-.4, np.pi + .4, 12)
    parts.append(tube(np.stack([.13 * np.cos(c) * 0 + 0 * c, -.25 + .12 * np.sin(c), .12 * np.cos(c)], 1), .030, dark, .7, 8))
    F.MODELS["bike_bell"] = moved(join(*parts), (0, -.08, 0), None, 1.0)


def bottle():
    glass = "#7fb9a4"
    prof = [(0, -.50), (.13, -.50), (.155, -.47), (.158, -.10), (.158, .08), (.130, .19), (.066, .28), (.056, .32), (.056, .42), (.072, .425), (.072, .455), (.052, .46)]
    rows = [0, .02, .04, .30, .5, .62, .72, .78, .9, .92, .96, 1]
    p = lathe(prof[:4] + [(.158, y) for y in np.linspace(-.08, .06, 7)] + prof[4:], glass, 1.0, 28)
    a = np.arctan2(p["pos"][:, 2], p["pos"][:, 0])
    y = p["pos"][:, 1]
    c = np.tile(rgb(glass), (len(y), 1))
    c = mix(c, rgb("#a9d8c4"), np.exp(-((np.cos(a - .9) - 1) / .05) ** 2) * .8)
    p["col"] = np.concatenate([c, np.ones((len(y), 1))], 1)
    # the letter: rolled, seen through the glass as if it lay on it
    box = (0, 124, 168, 124)
    im = Image.new("RGB", (672, 496), "#f6e9c8")
    d = ImageDraw.Draw(im)
    for k in range(9):
        yy = 48 + k * 50
        x = 46
        rnd = np.random.default_rng(k + 3)
        while x < 600 - (180 if k == 8 else 0):
            w = int(rnd.integers(34, 96)); d.line([(x + i, yy + 7 * np.sin((x + i) * .16)) for i in range(0, w, 3)], fill="#6b5a4a", width=7); x += w + 22
    F.put("finds", box, np.asarray(im.resize((int(box[2]) * F.S, int(box[3]) * F.S), Image.LANCZOS)) / 255, .2)
    U, V = np.meshgrid(np.linspace(0, 1, 13), np.linspace(0, 1, 5))
    parts = [p]
    for turn in (0, np.pi):
        t = (U - .5) * 1.9 + turn
        parts.append(part(np.stack([.1605 * np.cos(t), .02 - V * .40, .1605 * np.sin(t)], -1).reshape(-1, 3), grid(5, 13), F.uv_in("finds", box, 1 - U.ravel(), V.ravel()), "#e9f3e2", 1.0))
    parts += [lathe([(0, .56), (.050, .555), (.054, .53), (.048, .44), (0, .44)], "#c79a63", .2, 16), tube(np.stack([.060 * np.cos(np.linspace(0, 6.28, 15)), np.full(15, .395), .060 * np.sin(np.linspace(0, 6.28, 15))], 1), .013, "#c2503c", .3, 6)]
    F.MODELS["message_bottle"] = moved(join(*parts), (0, 0, 0), rot((0, 0, 1), -np.pi / 2 + .0))


def library_book():
    box = (0, 0, 184, 120)
    im = Image.new("RGB", (480, 736), "#2f6b6a")
    d = ImageDraw.Draw(im)
    big = ImageFont.truetype(os.path.join(FONTS, "fraunces/Fraunces.ttf"), 92)
    try: big.set_variation_by_axes([144, 700, 0, 0])
    except Exception: pass
    d.rectangle((22, 22, 458, 714), outline="#f1d9a0", width=9)
    d.text((240, 110), "FISH", font=big, fill="#fbeccb", anchor="mm"); d.text((240, 208), "HAVE", font=big, fill="#fbeccb", anchor="mm")
    small = ImageFont.truetype(os.path.join(FONTS, "fraunces/Fraunces.ttf"), 74)
    d.text((240, 300), "OPINIONS", font=small, fill="#f5bf66", anchor="mm")
    d.ellipse((92, 410, 330, 560), fill="#f5bf66"); d.polygon([(310, 485), (412, 420), (412, 550)], fill="#f5bf66"); d.ellipse((140, 452, 172, 484), fill="#2b2118")
    d.arc((108, 470, 178, 536), 20, 110, fill="#2b2118", width=6)
    d.rectangle((60, 610, 210, 684), fill="#fbf3dc"); d.text((135, 647), "597", font=ImageFont.truetype(os.path.join(FONTS, "fraunces/Fraunces.ttf"), 56), fill="#5a3a2a", anchor="mm")
    im = im.rotate(90, expand=True)
    F.put("finds", box, np.asarray(im.resize((int(box[2]) * F.S, int(box[3]) * F.S), Image.LANCZOS)) / 255, .35)
    cover, pages = "#2f6b6a", "#f2e6c8"
    w, h, t = .80, .54, .13
    parts = [hard(box_(( w, .020, h), (0, t / 2, 0), cover, .4)), hard(box_((w, .020, h), (0, -t / 2, 0), cover, .4)), hard(box_((w * .955, t, h * .93), (0, 0, -.010), pages, .1)),
             tube([(-w / 2, 0, h / 2 - .004), (w / 2, 0, h / 2 - .004)], t / 2 + .010, cover, .4, 14, .42)]
    U, V = np.meshgrid([0, 1], [0, 1])
    # laid out so that the title reads from the left when the book is held up with its front to the camera
    parts.append(part(np.stack([(.5 - U) * w, np.full(U.shape, t / 2 + .0125), (.5 - V) * h], -1).reshape(-1, 3), grid(2, 2, False), F.uv_in("finds", box, U.ravel(), V.ravel()), "#ffffff", .7))
    for k in (-.03, .0, .028): parts.append(hard(box_((w * .956, .006, h * .932), (0, k, -.010), "#d9c9a2", .1)))
    parts.append(tube(smooth([(.18, -.02, -.24), (.20, -.10, -.29), (.17, -.22, -.30)], 8), [.016] * 8, "#6f8f3f", .4, 6, .4))      # weed as a bookmark
    F.MODELS["library_book"] = join(*parts)


def box_(size, at, col, gloss): return box(size, at, col, gloss)


def one_skate():
    white, red, sole, metal = "#f4efe2", "#cf4b3a", "#5a4636", "#aab4b8"
    parts = [tube(smooth([(.36, .06, 0), (.26, .075, 0), (.10, .095, 0), (-.08, .12, 0), (-.25, .10, 0), (-.33, .09, 0)], 14), smooth([[.070], [.105], [.112], [.108], [.112], [.080]], 14)[:, 0], white, .5, 14, .95),
             tube(smooth([(-.20, .10, 0), (-.20, .26, 0), (-.215, .40, 0), (-.22, .50, 0)], 10), smooth([[.128], [.118], [.122], [.132]], 10)[:, 0], white, .5, 16, 1.12, False),
             tube([(-.22, .488, 0), (-.22, .512, 0)], .134, red, .5, 16, 1.12), tube([(-.22, .513, 0), (-.22, .505, 0)], .104, "#4a3328", .2, 16, 1.12),
             hard(box_((.72, .035, .215), (.01, -.030, 0), sole, .4)), hard(box_((.12, .06, .19), (-.27, -.062, 0), sole, .4)), hard(box_((.56, .022, .10), (.0, -.078, 0), metal, .9))]
    for s in (1, -1):
        parts.append(tube(smooth([(.27, .100, s * .098), (.10, .130, s * .112), (-.07, .19, s * .115)], 8), .016, red, .5, 6, .5))
        for x in (.21, -.21):
            parts.append(tube([(x, -.150, s * .060), (x, -.150, s * .135)], .076, "#e7b54a", .7, 18))
            parts.append(tube([(x, -.150, s * .136), (x, -.150, s * .142)], .034, metal, .9, 12))
    for x in (.21, -.21):
        parts.append(tube([(x, -.150, -.13), (x, -.150, .13)], .018, metal, .9, 8)); parts.append(tube([(x, -.09, 0), (x, -.15, 0)], .030, metal, .9, 8))
    parts.append(tube([(.33, -.085, 0), (.375, -.140, 0)], .044, red, .5, 12))
    for k in range(5):
        x, y = .13 - k * .062, .205 + k * .046
        parts.append(tube(smooth([(x, y - .035, .075), (x - .008, y + .012, 0), (x, y - .035, -.075)], 7), .013, "#8fc3d6", .4, 6))
    parts.append(tube(smooth([(-.10, .40, .02), (-.02, .44, .09), (.03, .37, .13), (.05, .27, .12)], 10), .011, "#8fc3d6", .4, 6))
    parts.append(tube(smooth([(-.10, .40, -.02), (-.03, .45, -.08), (.02, .40, -.13), (.03, .33, -.12)], 10), .011, "#8fc3d6", .4, 6))
    F.MODELS["one_skate"] = moved(join(*parts), (0, -.10, 0))


def reading_glasses():
    shell = "#6e3f22"
    a = np.linspace(0, 2 * np.pi, 29)
    parts = []
    for s in (1, -1):
        parts.append(tube(np.stack([np.full(29, .0), .150 * np.sin(a), s * .215 + .168 * np.cos(a)], 1), .024, shell, 1.0, 8))
        lens = np.linspace(0, 2 * np.pi, 25)
        parts.append(part(np.concatenate([[(0, 0, s * .215)], np.stack([np.full(25, .0), .148 * np.sin(lens), s * .215 + .166 * np.cos(lens)], 1)]), [(0, i, i + 1) for i in range(1, 25)], None, "#cfe4e2", 1.0))
        parts.append(tube([(-.004, .075, s * .10), (-.004, -.05, s * .245)], .010, "#f3fbf8", 1.0, 5, .3))
        parts.append(tube(smooth([(0, .050, s * .378), (-.06, .055, s * .395), (-.42, .040, s * .385), (-.58, -.030, s * .375), (-.66, -.110, s * .368)], 16), smooth([[.024], [.020], [.017], [.022], [.018]], 16)[:, 0], shell, 1.0, 8, .7))
        parts.append(ball((.022, .055, s * .372), .012, "#e0b34a", 1.0, 7, 5))
    parts.append(tube(smooth([(0, .035, .055), (.012, .075, 0), (0, .035, -.055)], 9), .021, shell, 1.0, 8))
    F.MODELS["reading_glasses"] = moved(join(*parts), (.12, 0, 0))


def straw_hat():
    s1, s2 = "#e2c078", "#cfa75c"
    prof = [(0, .235), (.10, .232), (.17, .215), (.205, .17), (.215, .09), (.222, .035), (.26, .022), (.33, .012), (.40, .010), (.46, .018), (.49, .030)]
    r = PchipInterpolator(np.arange(len(prof)), np.array(prof), axis=0)(np.linspace(0, len(prof) - 1, 45))
    top = lathe([tuple(q) for q in r], [s1 if (k // 2) % 2 else s2 for k in range(45)], .12, 34)
    top["pos"][:, 1] += .030 * (np.hypot(top["pos"][:, 0], top["pos"][:, 2]) / .49) ** 4 * np.cos(2 * np.arctan2(top["pos"][:, 2], top["pos"][:, 0]))
    band = lathe([(.214, .100), (.223, .095), (.231, .042), (.222, .036)], "#b8453a", .3, 34)
    parts = [top, band, moved(top, (0, -.008, 0)), ball((.05, .070, .226), (.055, .030, .020), "#b8453a", .3, 10, 7), ball((-.05, .070, .226), (.055, .030, .020), "#b8453a", .3, 10, 7), ball((0, .070, .236), (.020, .022, .018), "#94342c", .3, 8, 6)]
    # a dragonfly has moved in
    parts += [tube(smooth([(.10, .255, .06), (.02, .262, .02), (-.06, .258, -.02)], 7), smooth([[.014], [.010], [.005]], 7)[:, 0], "#2f7f8f", 1.0, 7), ball((.112, .258, .066), .018, "#2a5560", 1.0, 8, 6)]
    for s in (1, -1):
        for k in (0, 1): parts.append(moved(ball((0, 0, s * .085), (.022, .002, .085), "#d9ecec", 1.0, 9, 5), (.070 - .034 * k, .268, .045 - .018 * k), rot((0, 1, 0), .46 + s * (.18 - .36 * k))))
    F.MODELS["straw_hat"] = moved(join(*parts), (0, -.10, 0))


def tennis_ball():
    t = np.linspace(0, 2 * np.pi, 61)
    a, b = .75, .25
    c = np.stack([a * np.cos(t) + b * np.cos(3 * t), a * np.sin(t) - b * np.sin(3 * t), 2 * np.sqrt(a * b) * np.sin(2 * t)], 1)
    c /= np.linalg.norm(c, axis=1, keepdims=True)
    parts = [ball((0, 0, 0), .40, "#cfe04a", .08, 28, 18), tube(c * .398, .017, "#f7f6e6", .1, 6)]
    parts.append(tube(smooth([(.06, .39, .10), (.12, .36, .20), (.20, .24, .29), (.22, .12, .34)], 10), smooth([[.030], [.024], [.022], [.006]], 10)[:, 0], "#5f8f3e", .7, 7, .35))     # a leaf from the river
    F.MODELS["tennis_ball"] = join(*parts)


# --- tackle -----------------------------------------------------------------------------------------------------------
def rod():
    """in meters, butt at the origin, tip at +Y 1.9; the reel hangs at +Z. fishing/rod.gdshader bends it."""
    L = 1.9
    y = np.concatenate([[.0], np.linspace(.03, L, 25)])
    parts = [tube(np.stack([0 * y, y, 0 * y], 1), np.interp(y, [0, .4, L], [.0105, .0105, .0038]), "#7b2f22", .85, 9)]
    parts.append(lathe([(0, -.012), (.017, -.010), (.0215, .010), (.0205, .10), (.0185, .20), (.0205, .245), (.014, .262)], "#d8ab72", .12, 12))
    parts.append(lathe([(.013, .345), (.0195, .358), (.0185, .42), (.0125, .455)], "#d8ab72", .12, 12))
    for at in (.268, .338, .462, .50): parts.append(lathe([(.0125, at), (.0145, at + .003), (.0145, at + .010), (.0125, at + .013)], "#e2b34c", .9, 10))
    for at, r in ((.74, .021), (1.05, .017), (1.32, .014), (1.54, .012), (1.73, .010), (1.89, .009)):
        a = np.linspace(0, 2 * np.pi, 11)
        parts.append(tube(np.stack([r * np.cos(a), at + 0 * a, .010 + r + r * np.sin(a)], 1), .0026, "#d3d8d8", 1.0, 5))
        parts.append(lathe([(.0075, at - .016), (.0088, at - .012), (.0088, at + .012), (.0075, at + .016)], "#e2b34c", .7, 8))
    # the reel: a brass drum with a crank
    parts += [tube([(0, .305, .010), (0, .305, .050)], .010, "#3d4246", .8, 8), tube([(-.030, .305, .070), (.030, .305, .070)], .036, "#e2b34c", .95, 20), tube([(-.033, .305, .070), (-.028, .305, .070)], .044, "#3d4246", .9, 20),
              tube([(.028, .305, .070), (.033, .305, .070)], .044, "#3d4246", .9, 20), tube([(.033, .305, .070), (.048, .305, .070)], .008, "#d3d8d8", 1.0, 8), tube([(.048, .278, .070), (.048, .332, .070)], .0065, "#d3d8d8", 1.0, 7),
              tube([(.048, .278, .070), (.078, .278, .070)], .011, "#7b2f22", .8, 9), tube([(.048, .332, .070), (.078, .332, .070)], .011, "#7b2f22", .8, 9)]
    F.MODELS["rod"] = join(*parts)


def bobber():
    a = np.linspace(0, np.pi, 13)
    prof = [(np.sin(t) * .5, np.cos(t) * .5) for t in a]
    split = prof[:6] + [(.4999, .012), (.4999, .010)] + prof[7:]
    parts = [lathe(split, ["#dd4430"] * 7 + ["#fbf4e2"] * (len(split) - 7), .9, 22), tube([(0, -.72, 0), (0, 1.25, 0)], [.052, .040], "#2d2a28", .7, 8), ball((0, 1.27, 0), .085, "#ffd45a", .7, 10, 7),
             lathe([(.5, .035), (.512, .028), (.512, -.028), (.5, -.035)], "#2d2a28", .7, 22)]
    F.MODELS["float"] = join(*parts)


def fork():
    """a forked stick in the ground: Frank's own rod lies in it. Meters, the notch is .55 high"""
    bark, cut = "#7a5b3f", "#c9a678"
    parts = [tube(smooth([(.012, -.25, 0), (-.006, .10, .004), (.004, .34, -.004), (0, .50, 0)], 10), smooth([[.024], [.021], [.019], [.020]], 10)[:, 0], bark, .1, 8)]
    for s, top in ((1, .70), (-1, .665)):
        path = smooth([(0, .47, 0), (s * .032, .55, .004), (s * .055, .62, 0), (s * .066, top, -.004)], 8)
        parts.append(tube(path, smooth([[.018], [.015], [.013], [.0115]], 8)[:, 0], bark, .1, 8))
        parts.append(ball((s * .066, top, -.004), (.012, .004, .012), cut, .1, 9, 5))
    F.MODELS["fork"] = join(*parts)


def stand():
    """a piece of park fence with a bucket: meters, the water is on the -Z side, the rods lean on the top rail"""
    wood, light, dark = "#8c6a48", "#a78560", "#6e5136"
    parts = []
    for x in (-.72, .72):
        parts.append(tube([(x, -.30, 0), (x, .80, 0)], [.062, .054], wood, .1, 9))
        parts.append(moved(lathe([(0, .845), (.03, .836), (.057, .795)], light, .1, 9), (x, 0, 0)))
    for y, r in ((.62, .044), (.30, .040)): parts.append(tube(smooth([(-.98, y - .014, .05), (-.3, y + .008, .052), (.4, y - .006, .05), (.98, y + .012, .052)], 9), r, light if y > .5 else wood, .1, 8, .8))
    for x in (-.72, .72):
        for y in (.62, .30):
            a = np.linspace(-.3, np.pi + .3, 9)
            parts.append(tube(np.stack([np.full(9, x) + .012 * np.sin(a * 3), y + .055 * np.cos(a), .045 + .058 * np.sin(a)], 1), .011, "#d9c79c", .1, 6))
    b = (.36, 0, .36)
    parts.append(moved(join(lathe([(.105, 0), (.112, .012), (.142, .245), (.150, .250), (.150, .262), (.134, .262), (.104, .030)], "#a9b6ba", .75, 22), lathe([(.118, .070), (.123, .074), (.1245, .084), (.1205, .088)], "#8b999e", .8, 22),
                      lathe([(.132, .185), (.1365, .189), (.138, .199), (.1345, .203)], "#8b999e", .8, 22), lathe([(0, .185), (.128, .185)], "#4f8791", 1.0, 22)), b))
    a = np.linspace(0, np.pi, 13)
    parts.append(moved(tube(np.stack([.148 * np.cos(a), .235 - .070 * np.sin(a) * 0 + .02 - .115 * np.sin(a), .152 * np.sin(a) + 0 * a], 1), .006, "#6f7a80", .8, 6), b))
    F.MODELS["stand"] = join(*parts)
    # Frank's note, on the top rail, written with a carpenter's pencil
    box = (188, 0, 192, 120)
    W, H = 1536, 960
    im = Image.new("RGB", (W, H), "#f7ebcc")
    d = ImageDraw.Draw(im)
    for k in range(1, 7): d.line((0, 130 * k + 40, W, 130 * k + 40), fill="#e2d3ab", width=5)
    f = ImageFont.truetype(os.path.join(FONTS, "fraunces/Fraunces.ttf"), 190)
    try: f.set_variation_by_axes([72, 560, 100, 1])
    except Exception: pass
    for t, yy, x in (("Borrow it.", 210, 90), ("Bring it back", 450, 90), ("whenever.", 650, 90)): d.text((x, yy), t, font=f, fill="#3b2f28", anchor="ls")
    d.text((W - 90, 870), "Frank", font=f, fill="#2e4f63", anchor="rs"); d.line((W - 520, 905, W - 100, 890), fill="#2e4f63", width=9)
    F.put("finds", box, np.asarray(im.resize((int(box[2]) * F.S, int(box[3]) * F.S), Image.LANCZOS)) / 255, .1)
    U, V = np.meshgrid(np.linspace(0, 1, 7), np.linspace(0, 1, 5))
    curl = .035 * np.sin(V * np.pi * .5) ** 2 + .012 * np.cos(U * np.pi * 2) * V
    front = part(np.stack([(U - .5) * .40, (.5 - V) * .25, curl], -1).reshape(-1, 3), grid(5, 7), F.uv_in("finds", box, U.ravel(), V.ravel()), "#ffffff", .2)
    F.MODELS["note"] = join(front, ball((0, .105, .012), .014, "#c2503c", .8, 9, 6))


def add(fish):
    global F
    F = fish
    for f in (crayfish, slider, bullfrog, rubber_duck, bike_bell, bottle, library_book, one_skate, reading_glasses, straw_hat, tennis_ball, rod, bobber, fork, stand): f()
