extends RefCounted
# Act 1's downtown loop (b93): from Knox by the Bohemian lot north up Falls Street, west on Japanese Dogwood Lane
# beside Falls Park, up S Main Street past the Peace Center and City Hall, east on E McBee Avenue and back down
# Falls Street to the district gate: one ride, no doubling back (the first and last blocks of Falls Street are the
# loop's two ends). Points follow the street centrelines of data/story_routes.json (world xz). Each friend waits at
# the curb on the right of the street near their own corner of downtown.
const ROUTE := [
	Vector2(119.9, 95.0), Vector2(140.0, 86.0), Vector2(160.0, 70.0), Vector2(158.0, 63.0), Vector2(153.0, 49.0),
	Vector2(145.0, 21.0), Vector2(140.0, 3.0), Vector2(135.0, -15.0), Vector2(131.0, -30.0),
	Vector2(122.0, -28.0), Vector2(106.0, -32.0), Vector2(88.0, -39.0), Vector2(70.0, -45.0), Vector2(52.0, -52.0),
	Vector2(33.0, -59.0), Vector2(21.0, -63.0), Vector2(9.0, -67.0), Vector2(1.0, -72.0),
	Vector2(1.0, -82.0), Vector2(7.0, -91.0), Vector2(13.0, -101.0), Vector2(20.0, -115.0), Vector2(26.0, -133.0),
	Vector2(33.0, -151.0), Vector2(40.0, -169.0), Vector2(46.0, -187.0), Vector2(53.0, -205.0), Vector2(60.0, -223.0),
	Vector2(65.0, -236.0), Vector2(70.0, -250.0), Vector2(75.0, -264.0), Vector2(80.0, -277.0), Vector2(86.0, -292.0),
	Vector2(91.0, -306.0), Vector2(96.0, -320.0), Vector2(103.0, -339.0), Vector2(107.0, -348.0), Vector2(112.0, -361.0),
	Vector2(116.0, -373.0), Vector2(123.0, -391.0), Vector2(129.0, -409.0), Vector2(136.0, -426.0), Vector2(141.0, -439.0),
	Vector2(146.0, -452.0), Vector2(149.0, -462.0),
	Vector2(162.0, -457.0), Vector2(179.0, -451.0), Vector2(193.0, -446.0), Vector2(208.0, -440.0), Vector2(220.0, -436.0),
	Vector2(237.0, -430.0), Vector2(250.0, -425.0), Vector2(264.0, -420.0), Vector2(276.0, -415.0), Vector2(288.0, -411.0),
	Vector2(300.0, -406.0),
	Vector2(295.0, -398.0), Vector2(287.0, -385.0), Vector2(274.0, -368.0), Vector2(264.0, -354.0), Vector2(251.0, -337.0),
	Vector2(243.0, -328.0), Vector2(236.0, -317.0), Vector2(229.0, -303.0), Vector2(225.0, -292.0), Vector2(220.0, -276.0),
	Vector2(209.0, -249.0), Vector2(202.0, -229.0), Vector2(196.0, -211.0), Vector2(188.0, -191.0), Vector2(184.0, -179.0),
	Vector2(174.0, -150.0), Vector2(166.0, -130.0), Vector2(160.0, -113.0), Vector2(153.0, -96.0), Vector2(147.0, -78.0),
	Vector2(140.0, -60.0), Vector2(135.0, -45.0), Vector2(133.0, -36.0), Vector2(135.0, -15.0), Vector2(140.0, 3.0),
	Vector2(145.0, 21.0), Vector2(149.0, 35.0), Vector2(153.0, 49.0), Vector2(158.0, 63.0), Vector2(162.0, 72.0),
]
# Where each friend waits (world xz, beside the route) and what they do when they join.
const RALLY := [
	{"id": "ty_houck", "at": Vector2(72.0, -40.5), "line": "Trail crew, rolling!", "flourish": "trail"},
	{"id": "calin_owens", "at": Vector2(64.0, -43.5), "line": "Right behind you!", "flourish": "trail"},
	{"id": "mary_mcgowan", "at": Vector2(24.5, -112.0), "line": "Bells up, everybody!", "flourish": "bell"},
	{"id": "steve_eager", "at": Vector2(57.5, -202.5), "line": "Steve strums a riff and falls in.", "flourish": "strum"},
	{"id": "shannon_lavrine", "at": Vector2(107.5, -336.0), "line": "Tour's this way!", "flourish": "wave"},
	{"id": "main_st_mike", "at": Vector2(150.0, -449.0), "line": "Heads up: pizza!", "flourish": "pizza"},
	{"id": "tima_belge", "at": Vector2(256.0, -347.0), "line": "The kids are on the cargo bike!", "flourish": "kids"},
]
# The gate the parade rides home to (the "Future home" sign at Falls St and E Camperdown Way).
const HOME := Vector2(164.0, 73.0)
