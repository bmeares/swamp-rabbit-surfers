"""Swamp Rabbit Trail Green Line over Little Creek, 100 m west of Delta Drive.

City of Greenville 2026 Pictometry, OSM way 58670744 (asphalt bridge on the
former Greenville and Northern Railway bed) and USGS 3DEP elevations. County
hydrography (LITTLE CREEK) kept one 4 m raster row open in path_grade.py,
leaving a raw 4 ft contour lobe at 14.67 m across the trail (29% grade).
The native Little Creek span uses this railbed for contact. Carry it level
across the crossing and feather back into both banks.
"""
import numpy as np

from path_grade import smoothstep

SEGMENT = [[-3854.7, -6316.5], [-3829.0, -6202.0]]


def apply(R, world, spans):
    lines = (world["trail"][i] for i in world["srt"])
    if not any(line[k:k + 2] == SEGMENT for line in lines for k in range(len(line) - 1)):
        raise ValueError("Resurvey the SRT at Little Creek")
    a, b = np.asarray(SEGMENT[0], float), np.asarray(SEGMENT[1], float)
    axis = (b - a) / np.linalg.norm(b - a)
    j, i, x, z = R.box(-3878, -6326, -3822, -6272)
    dx, dz = x - a[0], z - a[1]
    s = dx * axis[0] + dz * axis[1]
    t = -dx * axis[1] + dz * axis[0]
    level = np.interp(s, [4., 30.], [13.74, 13.87])
    weight = smoothstep(2., 8., s) * (1. - smoothstep(26., 34., s))
    weight *= 1. - smoothstep(7.7, 14., np.abs(t))
    R.h[j, i] += weight * (level - R.h[j, i])
