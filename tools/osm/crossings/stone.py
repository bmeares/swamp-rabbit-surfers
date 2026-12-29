"""Exit 42 at East Stone, looking east along I-385.

Greenville's 2026 aerial shows two carriageways above US 276 and Richland
Creek. NBI SC 3877 records a 108.2 m bridge, two spans and a steel superstructure.
The measured elevations below fit the abutments to the game's 4 m height field.
"""

import numpy as np

from path_grade import key_of, smoothstep

ORIGIN = np.array((1597., -932.))
AXIS = np.array((1., -.396))
AXIS /= np.linalg.norm(AXIS)
UNDER = ["15172,-10021|15773,-9373", "15773,-9373|16151,-8966"]


def deck(s):
    return -5.7 - .007 * s


def apply(R, world, spans):
    # In the bridge frame, s runs east along the freeway and t across it.
    # Beyond the joints the highway bends. Follow the bend and blend back
    # into the measured grade separately on the two approaches.
    J, I, X, Z = R.box(*(ORIGIN - 218.), *(ORIGIN + 218.))
    x, z = X - ORIGIN[0], Z - ORIGIN[1]
    s = x * AXIS[0] + z * AXIS[1]
    t = z * AXIS[0] - x * AXIS[1]
    east = np.maximum(0., s - 53.)
    drift = east * (.14 + .00052 * east) + .093 * np.maximum(0., -s - 50.)
    end = np.maximum(43. - abs(s), -s - 87.)
    upper = np.maximum(smoothstep(0., 18., np.maximum(end, abs(t - drift) - 20.)),
                       smoothstep(151., 196., s))
    # US 276 crosses at an angle. Carry its full width through the dip south
    # of the junction without pushing the embankments into the lower road.
    lower = smoothstep(0., 10., np.maximum(abs(s - .388 * t + 11.6) - 13., abs(t - 22.) - 80.))
    ramp = deck(s) - .017 * np.maximum(s - 59., 0.)
    street = -13.97 - .009 * t + .046 * np.maximum(t - 68., 0.)
    bank = ramp * (1 - upper) + R.h[J, I] * upper
    R.h[J, I] = street * (1 - lower) + bank * lower

    # Each carriageway has a bent on the bank between the creek and the road.
    profiles = [("16440,-9593|15447,-9192", 148819350, -.7),
                ("15574,-9054|16552,-9438", 148819354, 6.3)]
    roads = {key_of(r["pts"][0], r["pts"][-1]): r for r in world["roads"] if r["class"] == "motorway"}
    for key, way_id, station in profiles:
        start, mid, finish = np.array(roads[key]["pts"])
        along = finish - start
        along /= np.linalg.norm(along)
        bent = mid + along * ((station - (mid - ORIGIN) @ AXIS) / (along @ AXIS))
        cols = []
        for side in (-.63, .63):
            x, z = bent + np.array([along[1], -along[0]]) * 7 * side
            cols.append([round(x, 3), round(z, 3), round(R.at(x, z), 3)])
        spans[key] = dict(way=way_id, hw=7., walk_m=0., thick=2.55, paint=7,
                          y=[deck((p - ORIGIN) @ AXIS) for p in (start, finish)],
                          piers=[dict(cols=cols, dir=along.tolist(), top=deck(station))], under=UNDER)
