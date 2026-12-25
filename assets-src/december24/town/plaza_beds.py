"""New plants for the plazas' long flower beds.

peace_beds.glb   the two stone beds along Main Street in front of the Peace Center: round plants with tulips and daisies between them.
                 The faceted mounds they replace are part of the hall's own model, so this also takes them out of it (the stone
                 walls and the soil stay).
bed_plants.glb   three plants for the troughs of the civic walks; tools/replant_beds.gd sets them into the baked troughs.

Safe to run again. Run: python3 plaza_beds.py
"""
import json, struct
from scipy.sparse import coo_matrix
from scipy.sparse.csgraph import connected_components
from flowers import *                                                 # noqa: F401,F403
from hyatt_beds import tulip, daisies

HALL = ROOT/"game/assets/v2/landmarks/peace_center.glb"
BEDS = ((-29., -23.5), (29., -23.5))                                    # assets-src/build_sunday_peace.py, bed()
SETS = (("f5b83f", "f7e7cf", "f0803f"), ("f7e7cf", "ef8fa0", "fbf1df"), ("e4573f", "f0803f", "f7e7cf"))


def clear():
    """Takes the old plants out of the hall and says how high the soil lies in each bed."""
    data = bytearray(HALL.read_bytes())
    size = struct.unpack_from("<I", data, 12)[0]
    doc = json.loads(data[20:20+size])
    prim = next(m for m in doc["meshes"] if m["name"] == "peace_center")["primitives"][0]

    def view(i, kind, width):
        a = doc["accessors"][i]
        at = 28+size+doc["bufferViews"][a["bufferView"]].get("byteOffset", 0)+a.get("byteOffset", 0)
        return at, np.frombuffer(bytes(data[at:at+a["count"]*width*np.dtype(kind).itemsize]), kind).reshape(-1, width)
    pos = view(prim["attributes"]["POSITION"], "<f4", 3)[1]
    a = doc["accessors"][prim["indices"]]
    kind = "<u2" if a["componentType"] == 5123 else "<u4"
    at = 28+size+doc["bufferViews"][a["bufferView"]].get("byteOffset", 0)+a.get("byteOffset", 0)
    tris = np.frombuffer(bytes(data[at:at+a["count"]*np.dtype(kind).itemsize]), kind).reshape(-1, 3).copy()
    same = np.unique(np.round(pos, 3), axis=0, return_inverse=True)[1].ravel()
    j = same[tris]
    n = same.max()+1
    part = connected_components(coo_matrix((np.ones(2*len(j)), (np.r_[j[:, 0], j[:, 1]], np.r_[j[:, 1], j[:, 2]])), (n, n)), False)[1][j[:, 0]]
    part = np.where((j[:, 0] == j[:, 1]) & (j[:, 1] == j[:, 2]), -1, part)     # taken out before
    order = np.argsort(part, kind="stable")
    gone, soil = 0, [None, None]
    for run in np.split(order, np.flatnonzero(np.diff(part[order]))+1):
        if part[run[0]] < 0:
            continue
        p = pos[tris[run].ravel()]
        lo, hi = p.min(0), p.max(0)
        mid, wide = (lo+hi)/2, hi-lo
        for i, (x, z) in enumerate(BEDS):
            if abs(mid[0]-x) > 1.5 or abs(mid[2]-z) > 4.95:
                continue
            if wide[0] > 2.9 and wide[0] < 3.1 and wide[2] > 9.4 and wide[2] < 9.7:
                soil[i] = float(hi[1])
            elif wide[0] < 1.9 and wide[2] < 1.9 and wide[1] < 1.6 and len(run) >= 12:
                gone += len(run)
                tris[run] = tris[run][:, :1]                          # a triangle without area is never drawn
    print("soil", soil, "taken out", gone, "triangles")
    assert None not in soil
    if gone:
        data[at:at+tris.nbytes] = tris.tobytes()
        part_file = HALL.with_suffix(".part")
        part_file.write_bytes(bytes(data))
        part_file.replace(HALL)
    return soil


def plant(i):
    m, rnd = Mesh("bed_plant_%d" % i), random.Random(40+i)
    bouquet(m, (0, .04, 0), .60, .52, .60, rnd, 18, 6, SETS[i], .0)
    shine(m, 0, .05)
    return linear(m)


def peace(far=False):
    """3.0 m by 9.55 m of soil at y = 0: a row of round plants down the middle, tulips and daisies along both edges."""
    m, rnd = Mesh("peace_bed"+("_far" if far else "")), random.Random(17)
    colours = ("e2553f", "f2994a", "f6e3c3", "e98599", "f3bd4b")
    if far:
        for i in range(7):
            mound(m, (.16*(-1)**i, 0, -3.96+1.32*i), .70, .56, "5a8a4e", rnd, 8, 3)
        for i in range(32):
            blob(m, ((-1)**i*1.12, .26, -4.3+8.6*(i//2)/15), .08, .16, colours[(i//2+i % 2*2) % 5])
        return m
    for i in range(7):
        x, z, r = .16*(-1)**i, -3.96+1.32*i, .70+.05*(i % 2)
        bouquet(m, (x, .04, z), r, .56+.08*(i % 2), .66, rnd, 26, 7, SETS[i % 3], .0)
    for side in (-1, 1):
        for i in range(30):
            z = -4.42+8.84*i/29+rnd.uniform(-.07, .07)
            if i % 5 == 4:
                daisies(m, (side*(1.06+rnd.uniform(-.05, .05)), 0, z), rnd, rnd.choice(("fbf1df", "f0b64a")))
            else:
                tulip(m, (side*(1.12+rnd.uniform(-.16, .16)), -.02, z), rnd.uniform(.32, .46), colours[(i//5+(side > 0)*2) % 5], rnd)
    return m


if __name__ == "__main__":
    soil = clear()
    beds = [peace(), peace(True)]
    plants = [plant(i) for i in range(3)]
    for m in beds+plants:
        print(m.name, m.tris, "triangles")
    write(OUT/"peace_beds.glb", [m.out() for m in beds])
    write(OUT/"bed_plants.glb", [m.out() for m in plants], "ironwork")
