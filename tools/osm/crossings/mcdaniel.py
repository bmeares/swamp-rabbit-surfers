"""McDaniel Avenue over the Reedy and the south-bank SRT (SC NBI 868)."""
import numpy as np
import path_grade as pg


def apply(R, world, spans):
    roads = [r["pts"] for r in world["roads"] if r.get("name") == "McDaniel Avenue"
             and r["class"] == "tertiary"]
    deck, = [q for q in roads if q == [[751., 441.7], [750.1, 454.3], [749.5, 463.2], [748.9, 470.5]]]
    south, = [q for q in roads if q[:2] == [deck[-1], [744.5, 520.9]]]
    trail, = [world["trail"][i] for i in world["srt"] if [742.8, 468.1] in world["trail"][i]]
    # The original joint is over the trail. Carry the slab one quarter
    # of the first tangent to a dry abutment. Leave the traffic graph intact.
    top = -15.25
    key = pg.key_of(deck[0], deck[-1])
    end = [747.8, 483.1]
    spans[key] = {
        "way": 37058791, "hw": 4., "walk_m": 1.5, "med": 1, "thick": .9,
        "y": [top, top], "piers": [], "under": [],
        "ribbons": {key: [*deck, end], pg.key_of(south[0], south[-1]): [end, *south[1:]]},
    }

    pg.open_river(R, {"pts": deck, "auth": {"river": [-39, 39]}}, world)
    j, i, x, z = R.box(688, 360, 800, 528)
    h = R.h[j, i]
    # Hold the 4 m path level through the underpass, easing up to both bends.
    d, u = pg.nearest_on(*pg.polyline_frame(trail), x, z)
    wt = (1 - pg.smoothstep(7.6, 9, d)) * pg.smoothstep(11, 31, u) * (1 - pg.smoothstep(110, 124, u))
    bed = np.interp(u, [15, 25, 37, 66, 81, 111, 125], [-17.52, -18.12, -18.85, -20.6, -20.6, -18.67, -18.4])
    # open_river protects the trail even where the old bank filled the
    # channel. Finish the cut to the bed upstream and leave the outer edge
    # of the path above water on the next 4 m terrain row.
    h = np.where((z >= 448) & (z <= 460) & (x >= 716) & (x <= 780), -22.875, h)
    h += wt * (bed - .22 * (z == 464) - h) * (z >= 464)

    # Feather the shelf downstream where the path leaves the south bank.
    bar = np.interp(x, [756, 760, 772, 784], [-20.82, -21.1, -21.8, -22.88])
    h = np.where((z == 464) & (x >= 756) & (x <= 784), bar, h)

    # The north run includes both Ridgeland legs. Keep the west footpath
    # level at the fork and return to grade before the southern crossing.
    side = x - (751. - .08 * (z - 442))
    strip = 1 - pg.smoothstep(9, 21, abs(side))
    north = pg.smoothstep(360, 376, z) * (1 - pg.smoothstep(444, 449, z))
    south_wt = pg.smoothstep(476, 480, z) * (1 - pg.smoothstep(504, 520, z))
    grade = np.interp(z, [372, 399, 420, 428, 438, 488, 503, 518],
                      [-16., -15.8, -15.9, -15.79, top, top, -15.86, -15.75])
    grade -= .096 * np.maximum(0, side - 2) * (1 - pg.smoothstep(375, 389, z))
    north *= strip * (1 - pg.smoothstep(760, 764, x - np.maximum(0, z - 368)))
    south_wt *= pg.smoothstep(5.8, 8, d) * (1 - pg.smoothstep(8.5, 13, abs(side) + 3 * pg.smoothstep(504, 512, z)))
    R.h[j, i] = h + (north + south_wt) * (grade - h)
