"""Arena scenery and soft toys."""

from toys import (
    BARK,
    BRASS,
    CREAM,
    HONEY,
    INK,
    OAK,
    RUST,
    TEAL,
    TINT,
    WOOD,
    Toy,
    X,
    Y,
    Z,
    cos,
    np,
    pi,
    sin,
)


def lily(k):
    t = Toy()
    top = ["72aa45", "499a61", "85b346"][k - 1]
    edge = ["acd55d", "9fcb65", "c4d959"][k - 1]

    def pad(p, a, i):
        # Small folded cleft and gently scalloped perimeter.
        r = np.hypot(p[:, 0], p[:, 2]) / 2.4
        notch = np.exp(-((np.angle(np.exp(1j * (a - pi * 1.5))) / 0.106) ** 2))
        variation = (
            0.012 * np.cos(8 * a + k)
            + 0.015 * np.sin(5 * a)
            - (0.37 + 0.024 * k) * notch
        ) * r**1.2
        p[:, 0] *= 1 + variation
        p[:, 2] *= 1 + variation
        p[:, 1] += (
            0.017 * np.sin(a * (3 + k) + k) + 0.014 * np.cos(a * (10 - k))
        ) * r**4
        return p

    rows = [
        (-0.282, 1.84),
        (-0.264, 2.15),
        (-0.197, 2.339),
        (-0.105, 2.388),
        (-0.017, 2.397),
        (0.042, 2.364),
        (0.052, 2.299),
        (0.014, 2.208),
        (-0.006, 2.06),
        (0, 1.64),
        (0.005, 0.95),
        (0.01, 0.33),
    ]
    t.loft(
        (0, 0, 0),
        rows,
        [
            (c, 0.75)
            for c in [
                "32664b",
                "38714d",
                "408851",
                "4f9344",
                top,
                edge,
                edge,
                top,
                top,
                top,
                top,
                edge,
            ]
        ],
        64,
        warp=pad,
    )
    for j in range(7 + k):
        a = 2 * pi * j / (7 + k) + 0.17
        if abs(a - 1.5 * pi) < 0.2:
            continue
        path = [
            (r * cos(a + 0.08 * r), 0.01 - r * 0.006, r * sin(a + 0.08 * r))
            for r in (0.09, 0.66, 1.17, 1.67, 2.035)
        ]
        t.tube(path, [0.017, 0.025, 0.022, 0.017, 0.006], (edge, 0.75), 6, side=Y)
    # Dew and paired smaller drops on the outside edge.
    for j in range(k + 1):
        a = 0.94 + j * 1.49
        for offset, radius in [(0, 0.083), (0.094, 0.047)]:
            t.oval(
                (1.86 * cos(a + offset), 0.015, 1.86 * sin(a + offset)),
                (radius, 0.047, radius),
                ("a1dbac", 0.5),
                9,
                5,
            )
    if k == 3:
        for j in range(10):
            a = j * pi / 5
            t.oval(
                (1.85 + 0.19 * cos(a), 0.029, 0.78 + 0.19 * sin(a)),
                (0.099, 0.238, 0.044),
                ["e36c80", "fb95ac", "ffb4bd", "ffd6cb", "fff1e1"],
                10,
                4,
                (cos(a), 0.2, sin(a)),
                side=(-sin(a), 0, cos(a)),
            )
        for j in range(7):
            a = j * 2 * pi / 7 + 0.17
            t.oval(
                (1.85 + 0.142 * cos(a), 0.056, 0.78 + 0.142 * sin(a)),
                (0.074, 0.164, 0.037),
                "ffe5d3",
                9,
                4,
                (cos(a), 0.32, sin(a)),
                side=(-sin(a), 0, cos(a)),
            )
        t.oval((1.85, 0.063, 0.78), (0.148, 0.078, 0.148), HONEY, 14, 6)
    return t


def foam_block():
    t = Toy()
    t.box((0, 0, 0), (1, 0.6, 0.6), TINT, 0.087, steps=4, bevel=4)
    for s in (-1, 1):
        for x in (-0.334, 0.334):
            t.box((x, 0, s * 0.296), (0.045, 0.012, 0.36), ("dcddea", 0.75), 0.026, Z)
        t.box((s * 0.495, 0, 0), (0.223, 0.013, 0.074), ("dedbe4", 0.75), 0.031, X)
    return t


def foam_ball():
    t = Toy()
    t.oval((0, 0, 0), 0.25, TINT, 24, 16)
    for s in (-1, 1):
        t.ring((0, s * 0.098, 0), 0.224, 0.014, CREAM, n=24)
        t.oval((0, s * 0.237, 0), (0.065, 0.014, 0.065), CREAM, 14, 5)
        t.oval((0, s * 0.243, 0), (0.039, 0.01, 0.039), TINT, 12, 5)
    return t


def stand():
    t = Toy()
    for i in range(3):
        y = 0.45 * (i + 1)
        z = (i - 1) * 0.85
        for j in range(3):
            t.box(
                (0, y - 0.064, z + (j - 1) * 0.282),
                (6, 0.128, 0.278),
                [OAK, "d38950", "c97d48"][j],
                0.031,
            )
        t.box((0, y - 0.169, z - 0.356), (5.86, 0.129, 0.117), TEAL, 0.026)
        t.box((0, y - 0.169, z + 0.326), (5.85, 0.148, 0.121), WOOD, 0.034)
        for x in (-2.7, -0.9, 0.9, 2.7):
            t.box((x, (y - 0.114) / 2, z), (0.186, y - 0.114, 0.248), BARK, 0.035)
            t.box((x, y - 0.175, z), (0.21, 0.121, 0.737), WOOD, 0.034)
            t.rod((x, y - 0.17, z - 0.389), (x, y - 0.17, z - 0.438), 0.042, BRASS, 8)
    for x in (-2.7, 0.0, 2.7):
        t.box((x, 1.037, 1.166), (0.164, 2.074, 0.146), WOOD, 0.037)
        t.box((x, 2.078, 1.166), (0.201, 0.072, 0.19), HONEY, 0.039)
        if x:
            t.rod((x, 0.086, 1.159), (x, 0.773, 0.049), 0.074, WOOD, 8)
    for x in (-2.7, -0.9, 0.9, 2.7):
        t.rod((x, 0.127, -0.876), (x, 0.127, 0.915), 0.081, WOOD, 8)
    for s in (-1, 1):
        t.rod((s * 2.71, 0.16, 1.171), (s * 1.01, 1.184, 1.171), 0.073, WOOD, 8)
    t.box((0, 1.983, 1.16), (5.92, 0.151, 0.163), TEAL, 0.038)
    t.box((0, 1.741, 1.16), (5.91, 0.112, 0.115), OAK, 0.031)
    for x in (-2.7, 0, 2.7):
        t.rod((x, 1.98, 1.055), (x, 1.98, 1.264), 0.041, BRASS, 8)
    return t


def arch():
    t = Toy()
    for s in (-1, 1):
        x = s * 7.436
        t.box((x, 2.577, 0), (0.568, 5.154, 0.67), WOOD, 0.067)
        t.box((x, 0.38, 0), (0.87, 0.76, 0.944), TEAL, 0.091)
        t.box((x, 0.773, 0), (0.846, 0.128, 0.899), HONEY, 0.055)
        t.box((x, 4.576, 0), (0.802, 0.94, 0.843), TEAL, 0.077)
        t.box((x, 5.069, 0), (0.872, 0.179, 0.917), OAK, 0.08)
        t.oval((x, 5.248, 0), 0.216, BRASS, 12, 8)
        for z in (-0.346, 0.346):
            t.box((x, 2.483, z), (0.188, 2.923, 0.057), OAK, 0.031)
            t.oval((x, 4.563, z * 1.16), (0.219, 0.222, 0.061), BRASS, 12, 7)
        t.box((x, 0.115, 0), (0.786, 0.23, 1.38), BARK, 0.084)
        t.rod((x, 0.738, -0.323), (x, 0.112, -0.577), 0.091, OAK, 9)
        t.rod((x, 0.738, 0.323), (x, 0.112, 0.577), 0.091, OAK, 9)
    t.rod((0, 4.024, -0.251), (0, 4.024, 0.251), 0.157, BRASS, 12)
    for s in (-1, 1):
        t.oval((0, 4.024, 0.254 * s), (0.103, 0.104, 0.029), TEAL, 12, 6)
    t.box((0, 4.566, 0), (14.624, 0.835, 0.328), CREAM, 0.046)
    for y in (4.079, 5.056):
        t.box((0, y, 0), (14.682, 0.144, 0.525), WOOD, 0.041)
    for i in range(34):
        t.box(
            ((i - 16.5) * 0.412, 4.566 + (-1) ** i * 0.207, 0),
            (0.409, 0.408, 0.349),
            INK,
            0.012,
            steps=1,
        )
    # Two parabolic spans of folded pennants.
    for s in (-1, 1):

        def pt(q, s=s):
            return (s * 7.161 * q, 4.036 - 0.483 * 4 * q * (1 - q), 0)

        t.tube([pt(i / 20) for i in range(21)], 0.029, BARK, 6, side=Z)
        for j in range(11):
            q = (j + 0.5) / 11
            t.loft(
                pt(q),
                [
                    (-0.536, 0.025, 0.014, 0.053, 0.076),
                    (-0.057, 0.227, 0.035),
                    (0, 0.238, 0.034),
                ],
                [TEAL, HONEY, RUST, "85ae53"][j % 4],
                8,
                (s * 0.27 * (1 - 2 * q), 1, 0),
                power=0.58,
            )
    return t


def podium():
    t = Toy()
    numbers = [
        [(-0.51, 0.51), (0, 0.86), (0, -0.82)],
        [
            (-0.57, 0.45),
            (-0.44, 0.73),
            (-0.12, 0.85),
            (0.26, 0.8),
            (0.48, 0.57),
            (0.47, 0.23),
            (0.29, -0.014),
            (-0.51, -0.78),
            (0.58, -0.78),
        ],
        [
            (-0.54, 0.69),
            (-0.22, 0.84),
            (0.18, 0.82),
            (0.46, 0.6),
            (0.42, 0.29),
            (0.19, 0.07),
            (-0.14, 0.025),
            (0.22, -0.042),
            (0.53, -0.24),
            (0.54, -0.52),
            (0.32, -0.757),
            (-0.055, -0.839),
            (-0.526, -0.702),
        ],
    ]
    for k, (x, h, c) in enumerate(
        [(0, 1.5, "ed9d30"), (-2.3, 1, TEAL), (2.3, 0.6, RUST)]
    ):
        t.box((x, h / 2 - 0.04, 0), (2.13, h - 0.092, 1.827), c, 0.091, bevel=3)
        t.box((x, 0.069, 0), (2.175, 0.138, 1.879), BARK, 0.06)
        t.box((x, h - 0.099, 0), (2.19, 0.07, 1.891), CREAM, 0.046)
        for j in range(5):
            t.box(
                (x, h - 0.049, (j - 2) * 0.38),
                (2.2, 0.098, 0.374),
                [OAK, "e59b59", "d68a4f"][j % 3],
                0.03,
            )
        r = min(h * 0.378, 0.449)
        for s in (-1, 1):
            t.rod((x, h / 2, s * 0.896), (x, h / 2, s * 0.934), r, BARK, 32)
            t.ring((x, h / 2, s * 0.946), r * 0.98, 0.024, BRASS, axis=Z, n=28)
            medal(t, numbers[k], x, h / 2, r, s, k == 0)
            for side in (-1, 1):
                t.oval(
                    (x + side * 0.841, h / 2, s * 0.909),
                    (0.061, 0.061, 0.034),
                    BRASS,
                    8,
                    5,
                )
    return t


def medal(t, path, x, y, r, s, foot):
    """Cut the numeral through a cream veneer so the dark wood beneath shows."""
    from shapely import (
        LineString,
        Point,
        constrained_delaunay_triangles,
        orient_polygons,
    )
    from toys import paint

    number = LineString(path).buffer(0.164, quad_segs=3)
    if foot:
        number = number.union(
            LineString([(-0.46, -0.8), (0.48, -0.8)]).buffer(0.161, quad_segs=3)
        )
    shape = Point(0, 0).buffer(1.248, quad_segs=8) - number

    def xyz(u, v, depth):
        return [x + u * r * 0.775 * s, y + v * r * 0.775, s * depth]

    vertices = []
    for tri in constrained_delaunay_triangles(shape).geoms:
        for u, v in list(orient_polygons(tri).exterior.coords)[:3]:
            vertices.append(xyz(u, v, 0.957))
    t.parts.append(
        (
            np.array(vertices),
            np.tile(paint(CREAM), (len(vertices), 1)),
            np.arange(len(vertices)).reshape(-1, 3),
        )
    )
    for ring in orient_polygons(shape).interiors:
        t.grid(
            [[xyz(u, v, d) for u, v in list(ring.coords)[:-1]] for d in (0.957, 0.929)],
            WOOD,
        )
