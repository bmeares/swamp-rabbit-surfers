"""New beds for the Hyatt's forecourt on NOMA Square: a stone trough with a cedar seat along one side, full round planting, tulips
and daisies. The two at the ends leave their middle free for a young maple (world/civic_walks.gd plants it).

The old ones are part of the hotel's own model, so this also takes them out of both its meshes (the sculpture, the tables and the
pots at the door stay). Safe to run again. Run: python3 hyatt_beds.py
"""
import json, struct
from scipy.sparse import coo_matrix
from scipy.sparse.csgraph import connected_components
from flowers import *                                                 # noqa: F401,F403

BEDS = ((-27., True), (-20., False), (27., True))                       # x of each along the forecourt (z = -28), and does a tree stand in it
STONE_L, STONE_D, SOIL = "ead9bd", "c9b08c", "4a342a"


def clear(name):
    path = ROOT/"game/assets/v2/landmarks"/(name+".glb")
    data = bytearray(path.read_bytes())
    size = struct.unpack_from("<I", data, 12)[0]
    doc = json.loads(data[20:20+size])
    prim = next(m for m in doc["meshes"] if m["name"] == name)["primitives"][0]

    def view(i, kind, width):
        a = doc["accessors"][i]
        at = 28+size+doc["bufferViews"][a["bufferView"]].get("byteOffset", 0)+a.get("byteOffset", 0)
        return at, np.frombuffer(bytes(data[at:at+a["count"]*{"SCALAR": 1, "VEC3": 3}[a["type"]]*np.dtype(kind).itemsize]), kind).reshape(-1, width)
    pos = view(prim["attributes"]["POSITION"], "<f4", 3)[1]
    kind = "<u2" if doc["accessors"][prim["indices"]]["componentType"] == 5123 else "<u4"
    at, tris = view(prim["indices"], kind, 3)
    tris = tris.copy()
    same = np.unique(np.round(pos, 3), axis=0, return_inverse=True)[1].ravel()
    j = same[tris]
    n = same.max()+1
    part = connected_components(coo_matrix((np.ones(2*len(j)), (np.r_[j[:, 0], j[:, 1]], np.r_[j[:, 1], j[:, 2]])), (n, n)), False)[1][j[:, 0]]
    gone = 0
    part = np.where((j[:, 0] == j[:, 1]) & (j[:, 1] == j[:, 2]), -1, part)     # taken out before
    order = np.argsort(part, kind="stable")
    for run in np.split(order, np.flatnonzero(np.diff(part[order]))+1):
        if part[run[0]] < 0:
            continue
        p = pos[tris[run].ravel()]
        lo, hi = p.min(0), p.max(0)
        if any(lo[0] > x-3.45 and hi[0] < x+3.45 for x, _ in BEDS) and lo[2] > -31.4 and hi[2] < -24.6 and hi[1] > .06 and lo[1] > -.1 and hi[1] < 9.:
            gone += len(run)
            tris[run] = tris[run][:, :1]                              # a triangle without area is never drawn
    data[at:at+tris.nbytes] = tris.tobytes()
    if gone:
        part_file = path.with_suffix(".part")
        part_file.write_bytes(bytes(data))
        part_file.replace(path)
    print(name, gone, "triangles taken out")


def tulip(m, at, h, colour, rnd):
    at = np.array(at, float)
    top = at+np.array((rnd.uniform(-.04, .04), h, rnd.uniform(-.04, .04)))
    m.tube([at, (at+top)/2+np.array((.012, 0, 0)), top], .010, "5a8a45", 3, PLANT)
    a0 = rnd.random()*6.28
    for i in range(2):
        a = a0+i*math.pi+.4
        leaf(m, at+np.array((0, .02, 0)), (math.cos(a)*.45, 1., math.sin(a)*.45), h*rnd.uniform(.62, .8), rnd.choice(("5f9550", "76a75a")), .13)
    for i in range(6):                                                # six petals that close to a cup
        a, inner = a0+i*math.tau/6, i % 2
        rows = []
        for t, r, w in ((0., .010, .014), (.45, .054, .040), (1., .034+.012*inner, .005)):
            d, s = np.array((math.cos(a), 0, math.sin(a))), np.array((-math.sin(a), 0, math.cos(a)))
            c = top+d*r+np.array((0, .135*t, 0))
            rows.append((c-s*w, c+d*.008, c+s*w))
        m.grid(rows, colour, PLANT, light=lambda i, j: (.78, .98, 1.12)[i])


def daisies(m, at, rnd, colour):
    for i in range(5):
        a, r = i*2.4, .06+.05*i
        p = np.array(at)+np.array((r*math.cos(a), rnd.uniform(.20, .30), r*math.sin(a)))
        m.tube([np.array(at)+np.array((r*.4*math.cos(a), 0, r*.4*math.sin(a))), p], .007, "5a8a45", 3, PLANT)
        blossom(m, p, (.25*math.cos(a), 1., .25*math.sin(a)), .058, colour, petals=6, turn=rnd.random())


def bed(tree, seed, far=False):
    """3.44 m by 2.24 m, 0.80 m high, where the old one stood. The seat faces the doors (+z)."""
    m, rnd = Mesh(("bed_tree" if tree else "bed")+("_far" if far else "")), random.Random(seed)
    m.slab((0, .07, 0), (3.30, .14, 2.10), "8d7a68", bevel=.02)
    m.slab((0, .40, 0), (3.36, .54, 2.16), STONE_L, bevel=.03, kind=STONE)
    for s in (-1, 1):
        m.slab((0, .73, s*1.00), (3.50, .13, .30), "f5e8d0", bevel=.045)
        m.slab((s*1.60, .73, 0), (.30, .13, 1.75), "f5e8d0", bevel=.045)
        for x in (-1.08, 0, 1.08):
            m.slab((x, .42, s*1.084), (.92, .32, .03), STONE_D, bevel=.012)
    for i in range(4):                                                # the seat: cedar slats on iron brackets
        m.slab((0, .47, 1.19+.125*i), (3.10, .05, .105), ("b9743f", "c4824a", "b06c3a", "bf7b45")[i], bevel=.015, kind=WOOD)
    for x in (-1.3, 0, 1.3):
        m.slab((x, .30, 1.37), (.06, .30, .40), "3b4442", bevel=.012)
        m.slab((x, .08, 1.50), (.07, .16, .07), "3b4442", bevel=.012)
    m.fan([(-1.5, .745, -.88), (-1.5, .745, .88), (1.5, .745, .88), (1.5, .745, -.88)], SOIL, MULCH, uv=[(-1.5, -.88), (-1.5, .88), (1.5, .88), (1.5, -.88)])
    y = .76
    if far:                                                           # from across the square: the same colours in a few round shapes
        for i in range(3):
            mound(m, ((i-1)*1.02, y, 0), .52, .46, "5a8a4e", rnd, 8, 3)
        for i in range(18):
            blob(m, (-1.34+2.68*(i//2)/8, y+.24, (-1)**i*.72), .07, .16, ("e2553f", "f2994a", "f6e3c3", "e98599", "f3bd4b")[(i//2+i % 2*2) % 5])
        return m
    for i, (x, z, r) in enumerate(((-1.02, .06, .50), (.02, -.05, .54), (1.03, .05, .49))):
        if tree and i == 1:
            continue
        bouquet(m, (x, y+.05, z), r, .46, r*.92, rnd, 34, 0, low=-.02)
        for k in range(9):                                            # small white stars between the leaves
            a, h = k*2.4+i, .35+.6*((k*5) % 9)/9
            n = np.array((math.sqrt(1-h*h)*math.cos(a), h, math.sqrt(1-h*h)*math.sin(a)))
            blossom(m, np.array((x, y+.05, z))+n*np.array((r, .46, r*.92))*1.06, n+np.array((0, .3, 0)), .050, rnd.choice(("fbf1df", "f7d8dc")), petals=5)
    if tree:
        for k in range(9):
            a = k*math.tau/9
            daisies(m, (.44*math.cos(a), y, .50*math.sin(a)), rnd, rnd.choice(("fbf1df", "f0b64a")))
    colours = ("e2553f", "f2994a", "f6e3c3", "e98599", "f3bd4b")
    for side in (-1, 1):
        for i in range(13):
            x = -1.34+2.68*i/12+rnd.uniform(-.05, .05)
            tulip(m, (x, y-.02, side*(.70+rnd.uniform(-.06, .09))), rnd.uniform(.32, .46), colours[(i//2+(side > 0)*2) % 5], rnd)
    for x, s in ((-1.2, -1), (-.35, -1), (.55, -1), (1.3, -1)):
        vine(m, (x, .80, s*1.05), (0, 0, s), .28+.12*rnd.random(), rnd, GREENS[1:])
    return m


if __name__ == "__main__":
    for name in ("hyatt_regency", "hyatt_regency_lod1"):
        clear(name)
    made = [bed(True, 5), bed(False, 8), bed(False, 8, True)]
    for m in made:
        print(m.name, m.tris, "triangles")
    write(OUT/"hyatt_beds.glb", [m.out() for m in made])
