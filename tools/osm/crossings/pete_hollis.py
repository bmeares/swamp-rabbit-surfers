"""SC 183 over the Swamp Rabbit Trail and the NS / CSXT tracks.

FHWA 2024 NBI SC 9768: 320 m, 25.5 m wide, continuous steel (402),
three main spans and five approaches, 7.19 m rail clearance. The city
2026 orthophoto shows one straight deck. Fit the two OSM carriageways
to it, with estimated levels and bents from the county rail alignments.
"""
import numpy as np
from scipy.interpolate import PchipInterpolator
from shapely.geometry import LineString

from crossings.north_trail import _shapes
from path_grade import key_of, nearest_on, polyline_frame, smoothstep

NW = "-11722,-23313|-13668,-25682"
SE = "-13731,-25549|-11814,-23236"
OUT = "-13668,-25682|-13862,-25878"
IN = "-14298,-26318|-13731,-25549"
TRAIL = "-13105,-24036|-10179,-30438"


def apply(R, world, spans):
    roads = {key_of(p[0], p[-1]): r for r in world["roads"] if len(p := r["pts"]) > 1}
    for key in (NW, SE, OUT, IN):
        r = roads.get(key)
        if not r or r["class"] != "secondary" or r["name"] != "Pete Hollis Boulevard":
            raise ValueError(f"Resurvey Pete Hollis Boulevard at {key}")
    trail, = (p for p in world["trail"] if len(p) > 1 and key_of(p[0], p[-1]) == TRAIL)

    # Metres southeast along the bridge and southwest across the median.
    # The focus boundary clips both ways at station 193.4. Carry the
    # slab another 6.6 m to land clear of the last siding. At the other
    # end, borrow the difference from the two approaches to Old Buncombe.
    axis = np.array([5., 6.]) / np.sqrt(61.)
    side = np.array([-axis[1], axis[0]])
    origin = np.array([-1303., -2474.]) - 3.1 * side
    a, b = -120., 200.

    def point(s, v):
        return np.round(origin + s * axis + v * side, 3).tolist()

    ribbons = {NW: [point(s, -5.5) for s in np.linspace(b, a, 9)],
               SE: [point(s, 5.5) for s in np.linspace(a, b, 9)]}
    ribbons[OUT] = [ribbons[NW][-1], point(a - 6, -5.5), roads[OUT]["pts"][-1]]
    ribbons[IN] = roads[IN]["pts"][:-1] + [point(a - 8, 5.5), ribbons[SE][0]]
    # Changed vertices must not disconnect a junction outside the fit.
    moved = {tuple(p) for k in (NW, SE) for p in roads[k]["pts"]}
    if roads[NW]["pts"][-1] != roads[OUT]["pts"][0] or roads[IN]["pts"][-1] != roads[SE]["pts"][0]:
        raise ValueError("Disconnected Pete Hollis Boulevard approaches")
    if any(tuple(p) in moved for k, r in roads.items() if k not in ribbons for p in r["pts"]):
        raise ValueError("Resurvey the Pete Hollis Boulevard approaches")
    if not all(LineString(ribbons[k]).crosses(LineString(trail)) for k in (NW, SE)):
        raise ValueError("Resurvey the trail under Pete Hollis Boulevard")

    j, i, x, z = R.box(*LineString([point(-190, 0), point(260, 0)]).buffer(45).bounds)
    s = (x - origin[0]) * axis[0] + (z - origin[1]) * axis[1]
    v = (x - origin[0]) * side[0] + (z - origin[1]) * side[1]
    level = PchipInterpolator([-190, -170, a, 32, 68, 170, b, 250],
                              [22.35, 21.98, 22.85, 26.58, 26.95, 26.95, 26.55, 24.5])

    # Erase the old road fill. The western pair of tracks is lower than
    # the eastern yard, whose tracks run nearly north-south on a skew.
    old = R.h[j, i]
    bed = np.interp(s, [-78, -38, 0, 47], [12.42, 10.5, 11., 12.15])
    bed += 4.95 * smoothstep(46, 84, s - 1.33 * v)
    # Leave a grid diagonal of bearing under both ends. The outermost
    # siding comes close to the south corner, requiring a steeper bank.
    west = np.clip((s - a - 5.7) / np.clip(10. + .5 * v, 5., 18.), 0., 1.)
    east = np.clip((b - s - 5.7) / np.clip(18 - 1.25 * v, 2., 20.), 0., 1.)
    ramp = west * east
    target = level(s) * (1 - ramp) + bed * ramp
    weight = (1 - smoothstep(17, 30, abs(v))) * smoothstep(-189, -171, s) * (1 - smoothstep(217, 255, s))
    h = old + weight * (target - old)

    # Tie the trail into its existing shoulders before and after the dip.
    dist, u = nearest_on(*polyline_frame(trail), x, z)
    path = np.interp(u, [28, 46, 90, 114], [11.57, 11.31, 10.85, 10.73])
    h += (path - h) * (1 - smoothstep(7.7, 15., dist)) * smoothstep(26, 42, u) * (1 - smoothstep(120, 149, u))

    # Lee Street, Huff Line and the parallel trail stay on their own grades.
    streets = ("-13786,-25437|-14390,-25996", "-15029,-23316|-13786,-25437")
    keep = [LineString(roads[k]["pts"]).buffer(3.) for k in streets]
    keep.extend(LineString(p).buffer(2.) for p in world["trail"] if len(p) > 1 and p[-1] == trail[0])
    for shape in keep:
        h = np.where(_shapes(x, z, shape), old, h)
    R.h[j, i] = h

    # The last two rows follow the tracks across the yard. Their 71.9 m
    # span leaves the longest clear opening above the track fan.
    for key, way, direction in ((NW, 48191039, -1), (SE, 711528338, 1)):
        piers = []
        for station in (-76, -49, -24, 21, 48, 82.35, 154.25):
            skew = 1.33 if station > 80 else 0.
            normal = (axis - skew * side) / np.hypot(1., skew)
            cols = []
            for v0 in (2.5 * direction, 10. * direction):
                p = point(station + skew * v0, v0)
                cols.append(p + [round(R.at(*p), 3)])
            piers.append(dict(cols=cols, dir=normal.tolist(), top=round(float(level(station)), 3)))
        y = level(np.linspace(a, b, 81))[::direction]
        spans[key] = dict(way=way, hw=5.5, walk_m=1.75, med=1, thick=2.15, paint=7,
                          y=y.tolist(), under=[], piers=piers)
    spans[NW].update(ribbons={NW: ribbons[NW], OUT: ribbons[OUT]}, reroute=True)
    spans[SE].update(ribbons={SE: ribbons[SE], IN: ribbons[IN]}, reroute=True)
