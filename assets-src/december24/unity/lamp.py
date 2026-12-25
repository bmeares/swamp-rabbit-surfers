"""Unity Park's own lamp (docs/refs/unity_sign_ref.jpg): a dark mast on a round concrete foot with a wide lit bowl at the top.
    python3 assets-src/december24/unity/lamp.py -> game/assets/v3/unity/park_lamp.glb"""
from kit import *
DARK, SHEEN, FOOT = "35333f", "4a4753", "d8cbb5"


def lamp(m, low=False):
    n = 7 if low else 14
    m.lathe((0, 0, 0), [(-.5, .25), (.30, .25), (.30, .25), (.345, .215), (.345, .215), (.36, 0)], FOOT, n, STONE)
    m.lathe((0, 0, 0), [(.35, .15), (.40, .15), (.40, .15), (.46, .092), (.9, .082), (3.62, .058)], DARK, 6 if low else 10)
    for y in (() if low else (.92, 3.46)):
        m.lathe((0, 0, 0), [(y, .085), (y+.015, .1), (y+.05, .1), (y+.065, .085)], SHEEN, 10)
    m.lathe((0, 0, 0), [(3.62, .058), (3.68, .11), (3.68, .11), (3.72, .115)], DARK, n)
    m.lathe((0, 0, 0), [(3.72, .10, "ffcf8a"), (3.90, .185, "ffd99a"), (4.03, .265, "ffe3ae")], "ffdca0", n, LAMP, glow=1.)
    for i in range(0 if low else 4):
        a = i*math.pi/2+.4
        m.tube([(.11*math.cos(a), 3.70, .11*math.sin(a)), (.21*math.cos(a), 3.9, .21*math.sin(a)), (.30*math.cos(a), 4.05, .30*math.sin(a))], .017, DARK, 5)
    m.lathe((0, 0, 0), [(4.03, 0.), (4.03, .33), (4.03, .33), (4.055, .345), (4.085, .335), (4.13, .20), (4.16, .06), (4.165, 0.)], DARK, n)


if __name__ == "__main__":
    a, b = Mesh("park_lamp"), Mesh("park_lamp_far")
    lamp(a); lamp(b, True)
    print(a.tris, b.tris)
    write(ROOT/"game/assets/v3/unity/park_lamp.glb", [a.out(), b.out()])
