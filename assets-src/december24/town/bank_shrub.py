"""Winterberry on the banks of the Reedy at Unity Park: a low, loose shrub of leafy domes with red berries.

Drawn by the hundred with the meadow paint (game/interact/foliage_wind_disturb.gdshader, meadow = true): COLOR is linear, UV.x how
far a point sways (and how light it is), UV.y > 0 what keeps its own colour through the seasons. Run: python3 bank_shrub.py
"""
from flowers import *                                                 # noqa: F401,F403

LEAVES = ("52803f", "5f8d45", "4a783e", "6c9849")


def spray(m, at, out, size, colour):
    """A small leaf: two folds, eight triangles."""
    out = np.array(out, float); out /= np.linalg.norm(out)
    side = np.cross((0, 1, 0), out); side /= max(1e-6, np.linalg.norm(side))
    up = np.cross(out, side); at = np.array(at, float)
    rows = [(at+size*(t*out+h*up)-side*size*w+up*size*.12*w, at+size*(t*out+h*up), at+size*(t*out+h*up)+side*size*w+up*size*.12*w)
            for t, w, h in ((0., .08, 0.), (.50, .40, .13), (1., .03, .02))]
    m.grid(rows, colour, PLANT, light=lambda i, j: (.78, 1., 1.12)[i])


def shrub():
    m, rnd = Mesh("bank_shrub"), random.Random(11)
    berries = []
    for x, z, r, h, n in ((-.14, .06, .62, .86, 25), (.48, .20, .46, .60, 15), (.04, -.46, .42, .50, 13)):
        turn = rnd.random()*6.28
        rows = [[(x+r*q*(1+.11*math.sin(3*a+turn+i*1.3))*math.cos(a), y*h, z-r*q*(1+.11*math.sin(3*a+turn+i*1.3))*math.sin(a)) for a in np.arange(8)*math.tau/8+i*.2]
                for i, (y, q) in enumerate(((-.14, .92), (.22, 1.), (.62, .84), (.90, .44), (1., .001)))]
        m.grid(rows, "466f3c", PLANT, light=lambda i, j: (.66, .80, .94, 1.04, 1.08)[i], closed=True)
        for i in range(n):
            a, t = turn+i*2.39996, (i+.6)/n
            y = .16+.80*t
            q = np.interp(y, (-.14, .22, .62, .90, 1.), (.92, 1., .84, .44, 0.))
            d = np.array((math.cos(a), 0, math.sin(a)))
            p = np.array((x, y*h, z))+d*r*q*.93
            spray(m, p-d*.05+np.array((0, .07, 0)), d*(.55+.5*t)+np.array((0, -.62+.62*t, 0)), rnd.uniform(.20, .29), rnd.choice(LEAVES))
            if i % 5 == 2:
                berries.append(p+d*.09+np.array((0, .07, 0)))
    for i in range(len(m.pos)):
        m.uv[i] = (min(1., max(0., m.pos[i][1]*1.1+.12)), 0.)
    k = len(m.pos)
    for p in berries:
        for s in ((.05, 0, .02), (-.04, .03, -.02)):
            q = p+np.array(s)
            ring = [m.v(q+.045*np.array((math.cos(a), 0, -math.sin(a))), (math.cos(a), .1, -math.sin(a)), rgb("d2402f"), (0, 0), PLANT) for a in np.arange(4)*math.tau/4]
            top, low = m.v(q+(0, .045, 0), (0, 1, 0), rgb("e8604a"), (0, 0), PLANT), m.v(q-(0, .045, 0), (0, -1, 0), rgb("a52f28"), (0, 0), PLANT)
            for a in range(4):
                m.idx += [top, ring[a], ring[(a+1) % 4], low, ring[(a+1) % 4], ring[a]]
    m.uv[k:] = [(.75, .5)]*(len(m.pos)-k)
    return m


if __name__ == "__main__":
    made = shrub()
    print(made.name, made.tris, "triangles")
    write(OUT/"bank_shrub.glb", [linear(made).out()], "meadow")
