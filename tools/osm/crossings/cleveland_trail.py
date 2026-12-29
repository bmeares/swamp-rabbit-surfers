"""SRT crossings beside Cleveland Street, south of Cleveland Park.

City of Greenville 2026 Pictometry, GPATS City of Greenville Intersection
Safety Analysis (PDF pp. 48-49), OSM ways 1292753744 and 1309953680. Levels in
game metres estimated from the original county contours (data/elevation/
heightmap_4m.png), before the trail was flattened, and tied into the graded
road and trail on the 4 m grid.
"""
import numpy as np

from path_grade import smoothstep


def _faris(R):
    # The trail turns from the north sidewalk onto the marked crossing
    # 13 m east of the junction. Both sidewalks shared the original street
    # grade. Leaving the levelled trail 5 m below it made a ramp both ways.
    j, i, x, z = R.box(1770, 1550, 2020, 1810)
    x, z = x - 1833.5, z - 1664.7
    u, v = .884*x - .467*z, .467*x + .884*z  # east along Faris, south along Cleveland

    # Preserve the crest on Faris. Ease Cleveland's downhill grade through
    # the shared junction and resume it south of the second curb ramp.
    cleveland = np.interp(v, [-39, -17, 0, 16, 113, 138],
                            [.58, -1.47, -1.87, -2.26, -9.69, -11.1])
    faris = np.interp(u, [15, 65, 105, 162, 180], [-1.87, -3.13, -4., -6.8, -6.88])
    level = cleveland + (faris - cleveland)*smoothstep(17, 41, u)

    # Cover every triangle touching the ribbons. The east approach curves
    # south. Fade to the existing grades before the Reedy bridge approach.
    bend = np.interp(u, [0, 70, 100, 130, 155, 180], [0, -1, 1.5, 6, 13, 22])
    east = (1 - smoothstep(14, 22, abs(v - bend + 3))) * (1 - smoothstep(159, 175, u))
    south = (1 - smoothstep(13, 21, abs(u - 3))) * (1 - smoothstep(112, 138, v))
    # Two building frontages start 17 m east of the road centreline.
    # Return to the original terrain before reaching their foundations.
    south *= 1 - smoothstep(13, 15.5, u)*smoothstep(18, 27, v)
    weight = np.maximum(east, south)*smoothstep(-19, -8, u)*smoothstep(-43, -30, v)
    R.h[j, i] += weight * (level - R.h[j, i])


def _winterberry(R, street):
    # The zebra crossing at Winterberry and the trail end near Pleasantburg
    # are on the same sustained climb. Carry the grade across both lanes,
    # including the south half that was draping down the trail embankment.
    j, i, x, z = R.box(2690, 2710, 2950, 2810)
    dx, dz = x - 2738.5, z - 2782.9
    s = .982*dx - .19*dz  # zero at Winterberry Court
    level = np.interp(s, [-32, -20, -5, 0, 16, 140, 195, 205],
                         [-15.76, -16.03, -16.11, -16.02, -15.34, -6.71, -2.46, -1.82])
    # Leave the pond bank and the SC 291 centreline outside the blend.
    d = z - np.interp(x, *zip(*street))
    weight = (1 - smoothstep(12, 19, abs(d + 2.5))) * smoothstep(-30, -15, dx)
    weight *= 1 - smoothstep(188, 197, dx)

    # Join the side street beyond the crosswalk, clear of the east frontage.
    side = 1 - smoothstep(6.5, 7.5, abs(dx - .15*dz))
    ramp = np.interp(-dz, [10, 29, 52], [-16.04, -16.94, -18.05])
    level += (ramp - level)*side*smoothstep(10, 19, -dz)
    weight = np.maximum(weight, side*smoothstep(9, 14, -dz)*(1 - smoothstep(32, 52, -dz)))
    R.h[j, i] += weight * (level - R.h[j, i])


def _tech_truss(R):
    # The trail truss parallels Cleveland Street (OSM 165885989). The
    # game's 30 m trail truss samples its ends 15 m either side of the
    # channel. The south end sampled the riverbank 5 m below the approach.
    # Restore the dry landings before terrain.gd derives the deck pads.
    j, i, x, z = R.box(2016, 2004, 2080, 2080)
    x, z = x - 2048.53, z - 2042.8
    s, t = .472*x + .882*z, .882*x - .472*z
    level = np.interp(s, [-32, -15, 15, 28], [-20.26, -20.20, -20.55, -20.55])
    weight = (1 - smoothstep(4.8, 5.6, abs(t))) * (1 - smoothstep(24, 33, abs(s)))
    weight *= smoothstep(11, 12, abs(s))
    R.h[j, i] += weight * (level - R.h[j, i])


def apply(R, world, spans):
    # Verify the marked crossing and the trail terminal before using the
    # local frames. These are terrain edits only. Keep the existing truss.
    crossing = [[1839.3, 1647.9], [1850.2, 1668.8]]
    bridge = [[2035.9, 2019.2], [2061.9, 2067.8]]
    lines = (world["trail"][i] for i in world["srt"])
    trail, = (line for line in lines if line and line[-1] == [2913.9, 2744.5])
    if (not any(trail[k:k + 2] == crossing for k in range(len(trail) - 1))
            or not any(trail[k:k + 2] == bridge for k in range(len(trail) - 1))
            or [2745.8, 2776.8] not in trail):
        raise ValueError("Resurvey the SRT at East Faris Road, Greenville Tech and Winterberry Court")
    corner = [2738.5, 2782.9]
    roads = [r for r in world["roads"] if r["pts"] and not r.get("bridge")]
    for name, start in [("East Faris Road", [1833.5, 1664.7]), ("Winterberry Court", corner)]:
        if not any(r.get("name") == name and r["pts"][0] == start for r in roads):
            raise ValueError(f"Resurvey the SRT crossing of {name}")
    roads = [r["pts"] for r in roads if r.get("name") == "Cleveland Street"]
    west, = (line for line in roads if line[0] == [2706.5, 2778.5] and line[-1] == corner)
    east, = (line for line in roads if line[0] == corner and line[-1] == [2939.8, 2744.9])
    _faris(R)
    _winterberry(R, west[:-1] + east)
    _tech_truss(R)
