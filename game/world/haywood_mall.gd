extends RefCounted
## Haywood Mall (700 Haywood Rd, Greenville, SC) and its northeast parking deck,
## oriented for Greenlink Route 509 riders arriving at Stop 1112 (509_39) and
## approaches from Woods Crossing Rd, Mall Connector Rd, Haywood Rd & I-385.
##
## Built on the two surveyed architectural grids (Greenville County GIS
## buildings.geojson features 32956 & 63448, SC RFA orthoimagery):
##   - 1980 Main Grid (-62.25 deg): +X NNE along concourse, +Z ESE toward Stop 1112
##   - 1995 East Grid (+2.20 deg):  +X E along Dillard's wing, +Z S toward SE lot
## Shares one pickwick.gdshader material across two visibility-ranged triangle
## batches (Massing + Entrances), one verified "HAYWOOD MALL" Label3D sign,
## simple BoxShape3D colliders, and the parking fields, front drives, planted islands
## and bay rows traced from the City of Greenville's 2026 orthophoto.

const SHAPES = preload("res://world/civic_mesh.gd")
const FONTS = preload("res://ui/ui_fonts.gd")

# 1980 Main Mall Grid: origin near Center Court
const ORIGIN := Vector2(6200.0, -470.0)
const ALONG := Vector2(0.46561452, -0.88498764)   # cos/sin(-62.25 deg): +X NNE
const OUT := Vector2(0.88498764, 0.46561452)      # +Z ESE toward Stop 509_39
const FRAME := Basis(Vector3(ALONG.x, 0.0, ALONG.y), Vector3.UP, Vector3(OUT.x, 0.0, OUT.y))

# 1995 Dillard's East Wing Grid: +2.20 deg
const E_ORIGIN := Vector2(6401.0, -534.0)
const E_ALONG := Vector2(0.99926291, 0.03838784)  # +X East
const E_OUT := Vector2(-0.03838784, 0.99926291)   # +Z South
const E_FRAME := Basis(Vector3(E_ALONG.x, 0.0, E_ALONG.y), Vector3.UP, Vector3(E_OUT.x, 0.0, E_OUT.y))

# Material palette (pickwick.gdshader alpha channels:
#   <0.25 emissive lamps, 0.25..0.50 glass w/ night glow, 0.50..0.75 running-bond brick, >=0.75 plain)
const BRICK_TAN := Color("9d75579e")       # inline mall, Food Court, JCPenney, SW wing (mid earth brick)
const BRICK_BUFF := Color("b08e6b9e")      # Belk upper body (warm sandstone-earth brick)
const BRICK_EARTH := Color("784d399e")     # Macy's 1980 brick & Belk lower plinth
const BRICK_WARM := Color("8d60489e")      # Main Entrance & SW contrast masonry
const PRECAST := Color("dcd1bc")           # Dillard's precast & horizontal bands
const PRECAST_SHADE := Color("c7baa3")     # cornice coping & pilasters
const STONE_A := Color("7c7267")           # stacked ledgestone entrance piers
const STONE_B := Color("675f57")
const STONE_CAP := Color("d2c6b2")
const TIMBER := Color("6f472e")            # chalet portico heavy timber beams
const TIMBER_SOFFIT := Color("885b3d")     # portico timber underside
const COPPER_ROOF := Color("9d5a3b")       # weathered bronze/copper pitched canopy roof
const BRONZE := Color("363330")            # mullions, knee braces, fascia, bollards
const ROOF_TPO := Color("e4e0d5")          # white membrane mall roofs
const ROOF_DECK := Color("c4bfb4")         # concrete parking deck spandrels & top
const DECK_PIER := Color("d3cec3")         # concrete deck columns
const DECK_SHADOW := Color("3c4045")       # recessed open parking deck bays
const SAGE_METAL := Color("98a49a")        # Food Court skylight hipped surround
const GLASS := Color("2e4d5a66")           # storefront & vestibule glazing
const GLASS_HI := Color("6b909a66")        # glazing specular bands
const SKYLIGHT := Color("59829266")        # roof skylights & clerestory dormers
const SIGN_BG := Color("f2ede1")           # verified cream Simon "HAYWOOD MALL" panel
const SIGN_INK := Color("222e36")
const LAMP_GLOW := Color("fff0c42e")       # canopy downlights & lot floodlights
const HVAC_BODY := Color("96999b")
const HVAC_DARK := Color("565b5f")
const PLANTER_GREEN := Color("4f7443")     # stylized evergreen entry bed foliage

# Main-grid architectural wings: [l, r, b, f, top_abs_y, wall_tint, plinth_tint]
const MAIN_WINGS := [
	[-196.4, -102.2, -87.5,  15.9, 47.6, BRICK_TAN, BRICK_EARTH],   # SW anchor (former Sears)
	[-127.3, -102.2,  15.9,  25.9, 44.8, BRICK_WARM, BRICK_EARTH],  # SW SE vestibule
	[-102.2,  -38.5, -87.5,  24.8, 46.8, BRICK_TAN, BRICK_WARM],    # Food Court & south inline
	[ -93.0,  -71.7,  24.8,  39.6, 45.2, BRICK_WARM, STONE_B],      # Main Entrance 2 pavilion
	[ -38.5,  115.0, -78.0,  25.0, 47.4, BRICK_TAN, BRICK_WARM],    # Center Court & main spine
	[ -38.5,  -29.2,  25.0,  53.9, 45.6, BRICK_WARM, BRICK_EARTH],  # Belk SW connector step
	[ -29.2,   74.0,  25.0, 113.5, 49.4, BRICK_BUFF, BRICK_EARTH],  # Belk SE anchor (faces Stop 1112)
	[ -26.7,   56.5,-151.0, -78.0, 49.0, BRICK_EARTH, BRICK_EARTH], # Macy's west anchor
	[  59.2,  101.5,-101.5, -77.5, 44.6, Color("b86e4c"), STONE_B], # NW dining pavilion
	[ 115.0,  187.2, -73.2,  26.9, 48.6, BRICK_TAN, BRICK_EARTH],   # JCPenney north anchor
	[  74.0,  144.0,  25.0,  68.0, 47.0, BRICK_TAN, BRICK_WARM],    # East concourse link
	[  74.0,  134.0,  68.0, 110.0, 47.0, BRICK_TAN, BRICK_WARM],    # East rotunda gallery
]

# East-grid wing (Dillard's 1995 expansion): [l, r, b, f, top_abs_y]
const EAST_WING := [-61.0, 59.0, -38.5, 39.5, 50.2]

# NW Parking Deck (Main Grid) & NE Wedge Parking Deck (World XZ, CCW)
const DECK_NW := [195.6, 286.9, -64.4, 17.2, 43.8]
const DECK_NE_TOP := 44.2
const DECK_NE_RING := [
	Vector2(6339.3, -575.6), Vector2(6446.7, -570.4), Vector2(6448.8, -617.0),
	Vector2(6365.8, -706.8), Vector2(6346.8, -712.1), Vector2(6338.2, -618.5),
]

# --- Parking, traced from the City of Greenville 2026 orthophoto. World metres, flat x,z lists. ---
# CAPS: x, z, half length, half width, degrees (planted row ends).
# ROWS: x0, z0, x1, z1 (mall end), stripe slant -1/0/1, first tree pit, pits, flags
#   (1: bays on the + side only, 2: on the - side only, 4: accessible bays at the mall end, 8: walk along the axis).
# DRIVES: the painted two-way lanes across the lots. STUBS: driveways from the public roads. OPENINGS: where lots and
# driveways meet the ring road (its curb band and yellow line break there).
const LOTS := [
	[6205,-388,6178,-368,6165,-362,6160,-338,6170,-318,6156,-290,6160,-262,6170,-251,6203.5,-266.5,6207,-257.5,6209,-253.5,6215,-257,6213,-260.5,6210,-269.5,6261,-298,6278,-305,6274,-296,6277,-290.5,6283,-294,6282,-296,6287,-309,6325.5,-324,6297,-386,6287,-392,6236,-412],
	[6372,-454,6342.5,-451,6333,-448,6319,-453,6287,-392,6297,-386,6325.5,-324,6349,-336,6402,-364.5,6407.5,-355,6413.5,-358.5,6408,-368,6414,-371,6430,-384,6441,-397,6453,-424,6458.5,-430,6461.5,-428,6468.5,-425,6471.5,-431,6464.5,-434,6461,-436.5,6456,-450.5,6431,-461.5,6418,-462],
	[6322,-461,6340,-455,6418,-468,6441,-464,6458,-456,6474,-443.5,6476,-446,6478.5,-443.5,6484,-449.5,6474.5,-458,6473,-456,6456,-466,6456,-494,6337,-499],
	[6366.5,-334,6370.5,-324,6330,-304,6282,-281,6270,-263,6279,-256,6329,-279,6382,-308,6468,-354,6463,-377,6457,-381,6449,-362,6377,-327.5,6373,-337],
	[6464,-563,6463,-478,6470,-468,6490,-468,6490,-476,6506,-482,6508,-498,6514,-500,6515,-530,6510,-531,6506,-549,6518,-549,6516,-556,6503,-556,6503,-563],
	[6010,-657.5,6013.5,-649,6008,-648,5987,-618,5980,-607,5974,-611,5970,-605,5976.5,-601.5,5967,-586,5962,-586.5,5959.5,-588,5956,-582,5960,-579.5,5967.5,-579,5973.5,-578,5976,-574.5,5973,-571,5967,-572.5,5950,-545,5948,-539,5936.5,-539,5927,-519,5922,-501,5916,-502.5,5914.5,-495.5,5921,-494,5921.5,-489,5926,-489,5928.5,-484,5932.5,-421,5937,-419,5928.5,-414.5,5922.5,-414,5924,-407,5930,-408,5934,-392,5939.5,-364,5932.5,-363.5,5934,-356.5,5941,-357,5944,-341,5971,-341,6012,-354,6014.5,-348.5,6014.5,-348,6016,-346,6024,-351,6043,-379,6066,-420,6079,-446,6084,-458,6092,-486,6087,-501,6063,-511,6054,-520,6071,-548,6080,-571,6076,-597,6063,-624,6038,-640,6020.5,-649.5,6015,-662.5,6010,-666,6006,-660],
	[5950,-309,5959.5,-287.5,5956,-287.5,5952,-285.5,5955.5,-279,5958,-280.5,5963,-280,5966,-274,5976,-261,5988,-248,5999,-242,5995,-235.5,6001,-232,6005,-239,6016,-233,6046,-223,6087,-225,6141.5,-236.5,6143,-229.5,6149.5,-231,6147.5,-244.5,6149,-252,6143,-268,6119,-284,6062,-315,6040,-352,6030,-360,6024,-351,6016,-346,6012,-351,5971,-338,5969,-331,5960,-325,5954,-312],
	[6257,-783,6258.5,-789,6252,-790.5,6250,-784,6221,-787,6201,-785.5,6200,-793,6193,-792.5,6194,-785,6183,-784,6146,-777,6136.5,-774,6134,-778.5,6133.5,-781.5,6126.5,-779.5,6128,-775.5,6130,-772,6111,-766,6085,-753,6080.5,-758,6075.5,-754,6080,-748.5,6068,-737,6052,-717,6047,-717.5,6044.5,-719,6040.5,-713.5,6045,-710.5,6047,-710.5,6038,-697,6026,-672.5,6018,-678,6014.5,-672.5,6031.5,-660.5,6035,-657,6052,-652,6075,-636,6096,-623,6101,-613,6107,-596,6122,-588,6152,-592,6190,-606,6225,-671,6232,-676,6247,-720,6260,-766],
]
const BEDS := [
	[6078.5,-649.5,6088,-643,6102,-632,6109,-624,6126.5,-607,6128,-598,6120,-600,6113,-607,6109,-617,6103,-627],
	[6148.5,-638,6165,-624,6164,-622.5,6161,-623,6149,-634],
	[6130.5,-623,6133,-623,6144,-613,6141,-611],
	[6169,-290.5,6172.5,-290.5,6172.5,-279,6177.5,-270,6182,-269,6181,-267,6176,-267.5,6169,-280,6168,-287],
	[6329,-347,6347,-337.5,6326.5,-329.5,6323.5,-336],
	[6126,-252,6131,-253,6135,-243.5,6132,-238,6119,-234,6124,-238,6130,-246],
]
const CAPS := [
	6120,-636,3.5,1.7,40, 6131.5,-647.5,5,1.4,85, 6155.3,-649.7,4.5,1.5,-15, 6179,-629,4.5,1.3,-40, 6189,-643,5.5,1.6,-80, 6197,-657.5,4,1.8,-65, 6205.5,-675,5.5,2,-75, 6213,-690,4.5,2,-55,
	6222.5,-703,6,1.4,-72, 6229,-719,4.5,2,-60, 6238,-734.5,6,1.7,-75, 6242.4,-748,4.8,1.8,-55, 6131,-603,4,2.6,-65, 6053.5,-612.5,8,2.4,60, 6061,-587.5,6,2.6,50, 6052,-577,6,3,40,
	6048,-555.5,7.5,2.5,28, 6047,-540,5.5,2.4,-80, 6036.5,-526,6,1.3,-30, 6038,-508,4,1.7,-15, 6053,-495,4,3,0, 6067,-478,5,3,-15, 6070,-461,5.5,1.6,-78, 6062,-442,5,1.8,-60,
	6053.5,-420,6,1.5,-65, 6037,-398.5,4.5,2.8,-60, 6028,-378,6.5,2.2,-62, 5941.5,-479,5,2,65, 5997,-509.5,6,1.4,-20, 5951,-495,6,1.3,-20, 5933,-523,4.5,2,-75, 6034,-329,14.5,2.7,32,
	6003,-332.5,6.5,1.4,-15, 6030.3,-310.3,5,1.9,25, 6046.2,-302.7,5.2,1.6,30, 6060.5,-296.5,5.5,1.9,20, 6076.4,-288.7,4.6,1.6,34, 6091,-282,4,1.3,15, 6106,-272.5,5,1.7,38,
	6120.5,-264.5,4.5,2,30, 6182,-304.5,4.5,1.8,-25, 6193.6,-330.2,5,1.5,-58, 6203.5,-345.5,4.5,2.6,0, 6211,-366,6,1.5,-62, 6223.5,-380.5,5.5,1.9,-28, 6238,-390,4.5,1.7,-28,
	6258,-387,6,1.9,22, 6282.5,-374,3.2,1.6,0, 6307,-378,5,1.9,30, 6291.5,-314,3.4,1.2,-22, 6327.5,-364,5,2.2,48, 6308.3,-391.5,5,1.6,-80, 6316,-407,5,1.6,-65, 6324,-421,5,1.6,-80,
	6333.5,-434,5.5,1.2,-30, 6360,-440,4,1.7,-30, 6384,-445,7.5,1.3,-14, 6413,-449.5,4,2,-25, 6413,-374.5,4,2,-60, 6475.5,-544,5.2,0.8,90, 6474.7,-525,5.2,0.8,90, 6473.7,-506.5,5.2,0.8,90,
	6472.7,-487,5.2,0.8,90,
]
const ROWS := [
	6061,-666,6077,-651,1,0,0,0, 6085,-645,6126,-608,1,0,0,2, 6063,-688,6117,-639,-1,0,0,0, 6123,-634,6136,-622,-1,0,0,0, 6068,-705,6128,-651,1,0,0,0, 6134,-646,6147,-634,1,0,0,0,
	6077,-720,6152,-653,-1,24,4,0, 6159,-647,6175,-632,-1,0,0,0, 6079,-741,6185,-647,1,33,4,0, 6095,-750,6193,-662,-1,11,9,0, 6108,-762,6202,-677,1,24,8,0, 6127,-765,6209,-693,-1,27,4,0,
	6147,-771,6218,-706,1,0,0,0, 6165,-777,6225,-722,-1,0,0,0, 6189,-779,6234,-738,1,0,0,0, 6210,-780,6240,-752,-1,0,0,0, 6031,-629,6049,-618.5,1,0,0,0, 5998,-623,6054,-595,-1,0,0,0,
	5990,-609,6045,-579.5,1,0,0,0, 5981,-596,6039,-564,-1,0,0,0, 5992,-570,6042,-543,1,0,0,0, 5983,-557,6031,-531,-1,0,0,0, 5970,-572.5,5951,-541.5,0,0,0,2, 5946,-478.5,6034,-507,-1,0,0,0,
	5941,-457,6046,-489.5,-1,0,0,0, 5943,-441,6060,-476,1,0,0,0, 5946,-424,6066,-460.5,-1,0,0,0, 5935,-402,6058,-440,1,23,4,0, 5938,-386,6048,-419,-1,14,8,4,
	5941,-369.5,6032,-397.5,1,20,7,0, 5945,-352.5,6023,-376.5,-1,13,6,0, 5977,-344.5,6008,-354,-1,0,0,2, 5929,-484,5935,-420,0,0,0,2, 6018,-290,6028,-309,1,0,0,4,
	6030.5,-277,6044,-302,-1,0,0,0, 6036,-249,6058,-292,1,25,2,0, 6050,-240,6075,-287,-1,1,5,0, 6068,-240,6089,-280,1,1,4,0, 6085,-236,6103,-269,-1,1,2,0, 6107,-240,6118,-260,1,7,2,0,
	6177,-272,6173.5,-288,1,0,0,1, 6198,-272,6183,-300,-1,0,0,0, 6212,-286,6194,-326,1,0,0,0, 6226,-296,6205,-339.5,-1,0,0,0, 6240,-301.5,6213,-362,1,0,0,0, 6253,-309,6225.5,-376,-1,0,0,4,
	6272,-313,6241,-385.5,1,0,0,0, 6289,-316,6261,-382,-1,0,0,0, 6306,-320,6284.5,-370,1,0,0,0, 6322,-330.5,6301.5,-378,0,0,0,8, 6216,-272.5,6258,-296,0,0,0,2,
	6360,-343.5,6331,-361,-1,0,0,0, 6374,-356,6311.5,-389.5,1,0,0,0, 6396,-363,6319,-403.5,-1,0,0,0, 6409,-374.5,6327,-418,1,0,0,0, 6427,-385.5,6338,-430.5,-1,0,0,0,
	6428,-404.5,6364,-437,1,0,0,0, 6435,-417,6388,-442,-1,0,0,0, 6444,-432,6416,-447.5,1,0,0,0, 6455,-450.5,6432,-461,0,0,0,2, 6439.5,-399,6451,-423,0,0,0,2, 6503,-562.5,6476,-562.5,0,0,0,2,
	6504,-542.8,6478,-543.4,0,0,0,0, 6501,-524.8,6477,-525,0,0,0,0, 6500,-505.6,6476,-506,0,0,0,0, 6505,-486.4,6475,-487,0,0,0,0, 6514,-529,6513.5,-500,0,0,0,1,
	6284,-259.5,6460,-351,0,0,0,2, 6290,-284,6362,-320,0,0,0,1,
]
const DRIVES := [
	[6210,-259,6203,-278,6187,-315,6186,-328,6195,-349,6203.5,-364,6214.5,-380,6228,-393,6242,-400,6256,-400,6272,-394,6290,-387,6297,-389,6307,-408,6317,-429.5,6326,-442,6343,-447.5,6370,-450.5,6416,-457,6428,-453.5,6441,-446,6463,-431],
	[6012.5,-660,6019,-645,6035,-634,6057.5,-620,6069,-595,6073,-571,6064,-549,6047,-524,6047,-513.5,6057.5,-504.5,6080,-495,6084,-485,6076,-456,6060,-419,6036,-378.5,6021.5,-359.5,6017.5,-346,6014.5,-333,6019,-323,6031,-317,6073.5,-297,6120,-275,6137,-265,6143,-252,6145.5,-234],
	[6021,-672,6032,-664,6053,-657,6078,-641,6091,-633.5,6100,-624,6105.5,-612,6111,-600,6122,-593.5,6137,-598.5,6147,-610,6158,-615.5,6172,-618.5,6185,-627,6197,-642,6209,-661,6224,-694,6241,-725,6250,-752,6253.5,-783],
]
const RING_SE := [6477.8,-598.9,6504,-572,6519.5,-552,6525,-536,6525.4,-523.3,6524.6,-514.2,6523.5,-505,6518.5,-489,6509.5,-473,6496,-459.5,6484.2,-450,6478.3,-442.9,6474.5,-438,6471.8,-432.1,6468,-423.7,6464.5,-416,6459.6,-405.6,6455,-396,6443,-381,6425.5,-365.5,6414.3,-359.2,6406.3,-354.6,6399,-350.5,6373.8,-337.5,6365.7,-333.3,6337.5,-318.8,6295,-300,6284,-294.3,6275.8,-290.1,6262,-283,6249.7,-276.1,6241.7,-271.5]
const STUBS := [
	[6510,-359,6492,-391,6467,-407,6459,-411],
	[6249,-268,6256,-245],
	[6531,-518,6563,-524],
	[5977,-727,6027,-702],
	[5893,-594,5946,-578],
	[5874,-434,5908,-450],
]
const LAMPS := [6081,-739.5,6132.5,-693,6165.5,-754,6218,-706,5981,-569.5,5984,-490.5,5970,-431.5,6028.5,-413,5953,-373,5971.5,-309.5,6039.5,-293,6098.5,-260,6289,-316,6246,-320,6393,-402.5,6374,-356,6502.5,-543,6499.5,-486]
const OPENINGS := [6042.6,-716.3,6078,-756,6130,-780.3,6196.5,-792.8,5972.1,-608.2,5957.6,-585.1,5915.2,-498.9,5923.3,-410.4,5933.2,-359.8,5953.9,-282.3,5998.1,-233.6,6279.9,-292.2,6410.3,-356.9,6369.8,-335.4,6212,-255.3,6469.9,-427.9,6008.1,-663,6146.3,-230.4,6016.3,-675.2,6255.4,-789.8,6461.5,-409.8,6245.7,-273.8,6525.2,-518.7,6031.5,-699.4,5951.2,-574.8,5915.2,-451,6481.1,-446.6]
const STOP_WALK := [6297.5,-386,6325.5,-323,6327.3,-318.8]  # Belk's corner to the ring road crosswalk
const STOP_PAD := [6326.5,-321.7,6337.5,-326.9]
const PIT_STEP := 9.6
# What grows on the row ends, by CAPS index. The others are bare mulch or grass.
const CAP_PLANTS := {"southern_magnolia_medium": [15, 16, 20, 21], "crepe_myrtle_young": [7, 9, 10, 23],
	"hedge": [4, 5, 6, 13, 14, 17, 19, 24, 25, 32, 59, 60, 61, 62]}
const BAY_DEPTH := 5.5

static func m2w(lx: float, lz: float) -> Vector2:
	return ORIGIN + ALONG * lx + OUT * lz

static func e2w(lx: float, lz: float) -> Vector2:
	return E_ORIGIN + E_ALONG * lx + E_OUT * lz

static func _rect_poly_m(l: float, r: float, b: float, f: float) -> PackedVector2Array:
	return PackedVector2Array([m2w(l, b), m2w(r, b), m2w(r, f), m2w(l, f)])

static func _rect_poly_e(l: float, r: float, b: float, f: float) -> PackedVector2Array:
	return PackedVector2Array([e2w(l, b), e2w(r, b), e2w(r, f), e2w(l, f)])

static func _register_solid(w, ring: PackedVector2Array) -> void:
	w._index_poly(ring)
	if w._area(ring) >= 6000.0:
		w.corridor_large[ring] = true

static func reserve(w) -> void:
	# 1. Index every mall wing & parking deck into bld_grid + corridor_large
	#    so trees, corridor buildings, parking curbs and parked cars stay clear.
	for wing in MAIN_WINGS:
		var l: float = wing[0]; var r: float = wing[1]
		var b: float = wing[2]; var f: float = wing[3]
		var top_y: float = wing[4]
		var ring := _rect_poly_m(l, r, b, f)
		_register_solid(w, ring)
		var solid := BoxShape3D.new()
		var base_y := 26.5
		solid.size = Vector3(r - l, top_y - base_y, f - b)
		var c2 := m2w((l + r) * 0.5, (b + f) * 0.5)
		w._collide(solid, Transform3D(FRAME, Vector3(c2.x, (top_y + base_y) * 0.5, c2.y)))

	# Dillard's East Wing
	var dl: float = EAST_WING[0]; var dr: float = EAST_WING[1]
	var db: float = EAST_WING[2]; var df: float = EAST_WING[3]
	var dtop: float = EAST_WING[4]
	_register_solid(w, _rect_poly_e(dl, dr, db, df))
	var dsolid := BoxShape3D.new()
	dsolid.size = Vector3(dr - dl, dtop - 26.5, df - db)
	var dc2 := e2w((dl + dr) * 0.5, (db + df) * 0.5)
	w._collide(dsolid, Transform3D(E_FRAME, Vector3(dc2.x, (dtop + 26.5) * 0.5, dc2.y)))

	# NW Parking Deck
	var nl: float = DECK_NW[0]; var nr: float = DECK_NW[1]
	var nb: float = DECK_NW[2]; var nf: float = DECK_NW[3]
	var ntop: float = DECK_NW[4]
	_register_solid(w, _rect_poly_m(nl, nr, nb, nf))
	var nsolid := BoxShape3D.new()
	nsolid.size = Vector3(nr - nl, ntop - 26.5, nf - nb)
	var nc2 := m2w((nl + nr) * 0.5, (nb + nf) * 0.5)
	w._collide(nsolid, Transform3D(FRAME, Vector3(nc2.x, (ntop + 26.5) * 0.5, nc2.y)))

	# NE Wedge Parking Deck (two overlapping clean boxes inside the wedge polygon)
	var ne_ring := PackedVector2Array(DECK_NE_RING)
	_register_solid(w, ne_ring)
	for box_spec in [
		[Vector2(6393.0, -598.0), Vector2(104.0, 48.0), 0.038],
		[Vector2(6373.0, -648.0), Vector2(68.0, 56.0), 0.038],
	]:
		var s := BoxShape3D.new()
		s.size = Vector3(box_spec[1].x, DECK_NE_TOP - 26.5, box_spec[1].y)
		w._collide(s, Transform3D(Basis(Vector3.UP, -box_spec[2]), Vector3(box_spec[0].x, (DECK_NE_TOP + 26.5) * 0.5, box_spec[0].y)))

	# Main Entrance 2 twin stone piers (canopy walk stays open underneath!)
	for px: float in [-88.3, -76.3]:
		var pier := BoxShape3D.new()
		pier.size = Vector3(1.5, 8.2, 1.5)
		var p2 := m2w(px, 44.2)
		var gy: float = w.terrain.height(p2.x, p2.y)
		w._collide(pier, Transform3D(FRAME, Vector3(p2.x, gy + 3.8, p2.y)))

	# Concrete entrance sidewalk aprons fronting Main Entrance 1, Main Entrance 2, and Belk SE
	var aprons := [
		_rect_poly_m(-128.0, -93.0, 25.6, 31.2),   # Main Entrance 1 apron
		_rect_poly_m(-96.0, -68.0, 39.2, 47.6),    # Main Entrance 2 timber portico plaza
		_rect_poly_m(-30.0, 74.5, 113.2, 119.4),   # Belk SE sidewalk & portico apron
		_rect_poly_m(-39.0, -29.0, 53.5, 115.0),   # Belk SW return walkway
		_rect_poly_e(58.5, 64.5, -24.0, 24.0),     # Dillard's east entry apron
	]
	w._polys("plaza", aprons, w.Y.main_walk, w.COL.road)

	# Keep the entrance aprons clear
	w._cw_add(m2w(-96.0, 43.4), m2w(-68.0, 43.4), 4.2, "zone")
	w._cw_add(m2w(-30.0, 116.3), m2w(74.5, 116.3), 3.2, "zone")
	_reserve_parking(w)

static func _pts(flat: Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in range(0, flat.size(), 2): out.append(Vector2(flat[i], flat[i + 1]))
	return out

# One bay row: axis start, direction, normal, pitch, bays, slant shift per metre, pits, flags.
static func _row(i: int) -> Dictionary:
	var a := Vector2(ROWS[i], ROWS[i + 1])
	var b := Vector2(ROWS[i + 2], ROWS[i + 3])
	var pitch := 3.12 if ROWS[i + 4] else 2.75
	var f := (b - a).normalized()
	return {"a": a, "f": f, "n": Vector2(-f.y, f.x), "pitch": pitch, "bays": int(a.distance_to(b) / pitch),
		"slant": ROWS[i + 4] * .577, "pit": float(ROWS[i + 5]), "pits": int(ROWS[i + 6]), "flags": int(ROWS[i + 7])}

static func _sides(row: Dictionary) -> Array:
	return [1.0] if row.flags & 1 else ([-1.0] if row.flags & 2 else [1.0, -1.0])

# k bays along the row, v metres off its axis (stripes lean by the slant).
static func _bay(row: Dictionary, k: float, v: float) -> Vector2:
	return row.a + row.f * (k * row.pitch + v * row.slant) + row.n * v

static func _pits() -> Array:
	var out := []
	for i in range(0, ROWS.size(), 8):
		var row := _row(i)
		for j in row.pits: out.append([row.a + row.f * (row.pit + PIT_STEP * j), row.f * 1.4, row.n * 1.4])
	return out

static func _crossings() -> Array:
	return [
		PackedVector2Array([Vector2(6327.2, -319.0), Vector2(6330.5, -311.2)]),  # ring road, by Stop 509_39
		PackedVector2Array([Vector2(6294.8, -391.8), Vector2(6297.4, -385.8)]),  # front drive, at Belk's corner
		PackedVector2Array([m2w(-82.3, 50.2), m2w(-82.3, 56.8)]),  # Main Entrance 2
		PackedVector2Array([m2w(23.0, 119.7), m2w(23.0, 126.6)]),  # Belk
		PackedVector2Array([Vector2(6067.9, -446.4), Vector2(6074.5, -443.6)]),  # west side
	]

static func _ways(w, flats: Array, width: float) -> void:
	var lines := flats.map(_pts)
	w._ribbons("roads_unclassified", lines, width, w.Y.roads, w.COL.road)
	for line: PackedVector2Array in lines:
		w._index_line(line, width * .5 + 1.0)
		for i in line.size() - 1: w._cw_add(line[i], line[i + 1], width * .5, "roads_unclassified")

static func _reserve_parking(w) -> void:
	# The southeast ring road is missing from the map; the rest of it is mapped as a plain unnamed way. Both get the
	# double yellow and the pale curb bands, broken at every driveway.
	_ways(w, [RING_SE], 8.5)
	var site := Rect2(5880, -800, 640, 575)
	var paint: Dictionary = w._arterial_paint.get_or_add("roads_unclassified", {})
	var openings := _pts(OPENINGS)
	for drawn: Array in w._passes:
		if drawn[0] != "roads_unclassified": continue
		for line: PackedVector2Array in drawn[1]:
			if line.size() < 3 or not site.has_point(line[0]) or not site.has_point(line[-1]): continue
			for i in line.size() - 1:
				var open := false
				for p in openings: open = open or p.distance_to(Geometry2D.get_closest_point_to_segment(p, line[i], line[i + 1])) < 1.0
				if not open: paint[w._paint_key(line[i], line[i + 1])] = 2
	_ways(w, STUBS, 6.5)
	# The front drives are paint on the lots' own asphalt: only keep cars, trees and curbs off them.
	for flat in DRIVES:
		var line := _pts(flat)
		for i in line.size() - 1: w._cw_add(line[i], line[i + 1], 3.2, "roads_tertiary")
	# The concrete walk through the bays from Stop 509_39 to Belk's corner, and the marked crossings
	for walk in [_pts(STOP_WALK), _pts(STOP_PAD)]:
		w._ribbons("plaza", [walk], 3.0, w.Y.main_walk, w.COL.road)
		for i in walk.size() - 1: w._cw_add(walk[i], walk[i + 1], 1.5, "zone")
	w._ribbons("crosswalk", _crossings(), 3.4, w.Y.roads + w.CROSSWALK_ROAD_LIFT, w.COL.road)
	# Young maples in the pits, and the row ends' own planting. Turned by position: no draw from the city's shared rng.
	for pit in _pits(): _plant(w, "red_maple_young", pit[0], .72)
	for kind: String in CAP_PLANTS:
		for i: int in CAP_PLANTS[kind]:
			var at := Vector2(CAPS[i * 5], CAPS[i * 5 + 1])
			if kind != "hedge": _plant(w, kind, at, .9)
			else:
				var along: Vector2 = Vector2.from_angle(deg_to_rad(CAPS[i * 5 + 4])) * (CAPS[i * 5 + 2] - 1.0)
				for j in 5: _plant(w, "shrub_hedge", at + along * (j * .5 - 1.0), .95)

static func _plant(w, kind: String, p: Vector2, size: float) -> void:
	var h := hash(Vector2i((p * 10.0).round()))
	var basis := Basis(Vector3.UP, (h % 628) * .01).scaled(Vector3.ONE * size * (.92 + (h % 5) * .04))
	w.nature.get_or_add(kind, []).append(Transform3D(basis, w._plant_at(p)))
	w._inv_cells.get_or_add(Vector2i((p / 8.0).floor()), PackedVector2Array()).append(p)
	if kind == "southern_magnolia_medium":
		var trunk := CylinderShape3D.new()
		trunk.radius = .3
		trunk.height = 4.0
		w._collide(trunk, Transform3D(Basis(), w._plant_at(p, 2.0)))

static func parking() -> Array:
	var holes := BEDS.map(_pts)
	for i in range(0, CAPS.size(), 5):
		var xf := Transform2D(deg_to_rad(CAPS[i + 4]), Vector2(CAPS[i], CAPS[i + 1]))
		var a: float = CAPS[i + 2]; var b: float = CAPS[i + 3]
		holes.append(xf * PackedVector2Array([Vector2(-a, 0), Vector2(b - a, -b), Vector2(a - b, -b), Vector2(a, 0), Vector2(a - b, b), Vector2(b - a, b)]))
	for pit in _pits(): holes.append(PackedVector2Array([pit[0] - pit[1], pit[0] - pit[2], pit[0] + pit[1], pit[0] + pit[2]]))
	# The bays fill from the mall outward, as on the aerial. _corridor_bay_clear drops any too near a road, tree or walk.
	var cars := []
	for i in range(0, ROWS.size(), 8):
		var row := _row(i)
		var lo := 1.6 if row.flags & 8 else 0.0
		var full := 72.0 if Vector2(ROWS[i + 2], ROWS[i + 3]).distance_to(m2w(-82.3, 44.0)) < 80.0 else 38.0  # busiest by the Main Entrance
		for side: float in _sides(row):
			for k: int in row.bays:
				var near: float = (k + .5) / row.bays
				if row.flags & 4 and k >= row.bays - 5 or hash(Vector3i(i, k, int(side))) % 100 >= int(full * near * near * near + 1.5): continue
				var p := _bay(row, k + .5, side * (lo + 3.0))
				if p.distance_to(m2w(-82.3, 44.0)) < 28.0: continue  # the sign and its crossing stay in view
				cars.append([p.x, p.y, (row.a - _bay(row, 0, side)).angle()])
	var lots := LOTS.map(func(flat): return {"k": "lot", "ring": _pts(flat), "holes": holes, "cars": []})
	lots[0].cars = cars
	return lots

# Every bay line in one draped, blended surface: only bays that lie wholly on the finished asphalt are drawn.
static func _stripes(w, root: Node3D) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_normal(Vector3.UP)
	for i in range(0, ROWS.size(), 8):
		var row := _row(i)
		var lo := 1.6 if row.flags & 8 else 0.0
		for side: float in _sides(row):
			st.set_uv2(Vector2(row.pit / row.pitch, row.pits * signf(side * row.slant)))
			var last := []  # the bay line before: ground points at the axis, half way and the open end
			for k: int in row.bays + 1:
				var line := []
				for v: float in [1.7, 5.4]:
					var p := _bay(row, k, side * (lo + v))
					if not w._on_parking(p) or w.in_carriageway(p, .15): line = [null]
				if line.is_empty():
					for v: float in [0.0, BAY_DEPTH * .5, BAY_DEPTH]:
						var p := _bay(row, k, side * (lo + v))
						line.append(Vector3(p.x, w._surface_sample(p) + w.PARKING_LIFT + .045, p.y))
				if line.size() == 3 and last.size() == 3:
					st.set_color(Color(.10, .27, .62) if row.flags & 4 and k > row.bays - 5 else Color(.92, .91, .87))
					var bend := maxf(absf(last[0].y + last[2].y - 2.0 * last[1].y), absf(line[0].y + line[2].y - 2.0 * line[1].y)) * .5
					for v: float in [.25, .5, .75]:
						var p := _bay(row, k - .5, side * (lo + v * BAY_DEPTH))
						var edge: float = (lerpf(last[0].y, last[2].y, v) + lerpf(line[0].y, line[2].y, v)) * .5
						bend = maxf(bend, absf(edge - w._surface_sample(p) - w.PARKING_LIFT - .045))
					var q := [[last[0], k - 1, 0.0], [line[0], k, 0.0], [line[2], k, BAY_DEPTH], [last[2], k - 1, BAY_DEPTH]]
					if bend < .020:
						for c: int in ([0, 1, 2, 0, 2, 3] if side > 0 else [0, 2, 1, 0, 3, 2]):
							st.set_uv(Vector2(q[c][1], q[c][2]))
							st.add_vertex(q[c][0])
					else:  # the ground bends inside this bay: follow its triangles exactly
						var g := q.map(func(c): return [Vector2(c[0].x, c[0].z), c[1], c[2], row.pit / row.pitch, row.pits * signf(side * row.slant)])
						w._tri_terrain_grid(st, g[0], g[1], g[2], w.PARKING_LIFT + .045, false, false, true)
						w._tri_terrain_grid(st, g[0], g[2], g[3], w.PARKING_LIFT + .045, false, false, true)
						st.set_uv2(Vector2(row.pit / row.pitch, row.pits * signf(side * row.slant)))
				last = line
	# The front drives' solid yellow centre line, broken at the crossings (UV2.y -.25: no worn bay around it)
	st.set_color(Color(.92, .62, .12))
	for flat in DRIVES:
		var line := _pts(flat)
		for pass_i in 2:  # round the traced corners
			var soft := PackedVector2Array([line[0]])
			for i in line.size() - 1: soft.append_array([line[i].lerp(line[i + 1], .25), line[i].lerp(line[i + 1], .75)])
			soft.append(line[-1])
			line = soft
		for i in line.size() - 1:
			var steps := ceili(line[i].distance_to(line[i + 1]) / 4.0)
			var out := (line[i + 1] - line[i]).normalized().orthogonal() * .2
			for s in steps:
				var a := line[i].lerp(line[i + 1], float(s) / steps)
				var b := line[i].lerp(line[i + 1], float(s + 1) / steps)
				var mid := (a + b) * .5
				if not w._on_parking(mid) or _crossings().any(func(c): return mid.distance_to(Geometry2D.get_closest_point_to_segment(mid, c[0], c[1])) < 2.8): continue
				var q := [[a + out, .5, .2, 0.0, -.25], [b + out, .5, .2, 0.0, -.25], [b - out, .5, -.2, 0.0, -.25], [a - out, .5, -.2, 0.0, -.25]]
				w._tri_terrain_grid(st, q[0], q[1], q[2], w.PARKING_LIFT + .045, false, false, true)
				w._tri_terrain_grid(st, q[0], q[2], q[3], w.PARKING_LIFT + .045, false, false, true)
	st.index()
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://world/haywood_stripes.gdshader")
	var node := SHAPES.emit(root, st, "BayStripes", mat, 780.0) as MeshInstance3D
	node.transform = root.transform.affine_inverse()
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

# --- Geometry builders (all coordinates in HaywoodMall root local frame = Main Grid at y=0) ---

static func _m3(lx: float, y: float, lz: float) -> Vector3:
	return Vector3(lx, y, lz)

static func _w_to_local(p: Vector2, y: float) -> Vector3:
	var d := p - ORIGIN
	return Vector3(d.dot(ALONG), y, d.dot(OUT))

static func _e_to_local(lx: float, y: float, lz: float) -> Vector3:
	return _w_to_local(e2w(lx, lz), y)

static func _quad_uv(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, tint: Color) -> void:
	var u := a.distance_to(b)
	var v := a.distance_to(d)
	SHAPES.quad(st, a, b, c, d, tint, [Vector2.ZERO, Vector2(u, 0.0), Vector2(u, v), Vector2(0.0, v)])

static func _box_m(st: SurfaceTool, x0: float, x1: float, y0: float, y1: float, z0: float, z1: float,
		wall: Color, roof := ROOF_TPO, plinth := Color.TRANSPARENT, band := PRECAST_SHADE) -> void:
	# Four UV-mapped vertical walls, optional darker base plinth, crisp top cornice coping, flat roof
	var h := y1 - y0
	var split := y0 + minf(h * 0.34, 4.2)
	var faces := [
		[Vector3(x0, 0, z1), Vector3(x1, 0, z1)], # +Z (SE)
		[Vector3(x1, 0, z0), Vector3(x0, 0, z0)], # -Z (NW)
		[Vector3(x0, 0, z0), Vector3(x0, 0, z1)], # -X (SW)
		[Vector3(x1, 0, z1), Vector3(x1, 0, z0)], # +X (NE)
	]
	for f in faces:
		var a: Vector3 = f[0]; var b: Vector3 = f[1]
		if plinth.a > 0.01 and split > y0 + 0.4:
			_quad_uv(st, a + Vector3.UP * y0, b + Vector3.UP * y0, b + Vector3.UP * split, a + Vector3.UP * split, plinth)
			_quad_uv(st, a + Vector3.UP * split, b + Vector3.UP * split, b + Vector3.UP * y1, a + Vector3.UP * y1, wall)
		else:
			_quad_uv(st, a + Vector3.UP * y0, b + Vector3.UP * y0, b + Vector3.UP * y1, a + Vector3.UP * y1, wall)
	# Roof deck (recessed 0.55m inside parapet)
	SHAPES.quad(st, Vector3(x0, y1 - 0.55, z1), Vector3(x1, y1 - 0.55, z1),
		Vector3(x1, y1 - 0.55, z0), Vector3(x0, y1 - 0.55, z0), roof)
	# Crisp parapet coping rim around all 4 top edges
	var w := x1 - x0; var d := z1 - z0
	SHAPES.box(st, Vector3((x0 + x1) * 0.5, y1 + 0.14, z1), Vector3(w + 0.4, 0.34, 0.42), band)
	SHAPES.box(st, Vector3((x0 + x1) * 0.5, y1 + 0.14, z0), Vector3(w + 0.4, 0.34, 0.42), band)
	SHAPES.box(st, Vector3(x0, y1 + 0.14, (z0 + z1) * 0.5), Vector3(0.42, 0.34, d + 0.4), band)
	SHAPES.box(st, Vector3(x1, y1 + 0.14, (z0 + z1) * 0.5), Vector3(0.42, 0.34, d + 0.4), band)

static func _poly_prism(st: SurfaceTool, ring: Array, y0: float, y1: float, wall: Color, top: Color) -> void:
	# Extrudes a world-XZ convex polygon into Main-Grid local space
	var pts := []
	for p: Vector2 in ring:
		pts.append(_w_to_local(p, 0.0))
	var n := pts.size()
	for i in n:
		var a: Vector3 = pts[i]
		var b: Vector3 = pts[(i + 1) % n]
		_quad_uv(st, a + Vector3.UP * y0, b + Vector3.UP * y0, b + Vector3.UP * y1, a + Vector3.UP * y1, wall)
	var c := Vector3.ZERO
	for p: Vector3 in pts: c += p
	c /= float(n)
	for i in n:
		var a: Vector3 = pts[i] + Vector3.UP * y1
		var b: Vector3 = pts[(i + 1) % n] + Vector3.UP * y1
		var m: Vector3 = c + Vector3.UP * y1
		if (a - m).cross(b - m).y < 0.0:
			SHAPES.quad(st, m, b, a, a, top)
		else:
			SHAPES.quad(st, m, a, b, b, top)

static func _parking_deck_facade(st: SurfaceTool, ring: Array, y0: float, y1: float) -> void:
	# 3-tier open concrete parking deck: solid bottom spandrel, 2 recessed shadow bands,
	# horizontal precast spandrel ribbons, vertical structural piers, top parapet & roof deck.
	var pts := []
	for p: Vector2 in ring:
		pts.append(_w_to_local(p, 0.0))
	var n := pts.size()
	# Solid recessed dark interior core (inset slightly)
	var c := Vector3.ZERO
	for p: Vector3 in pts: c += p
	c /= float(n)
	var inset_pts := []
	for p: Vector3 in pts:
		inset_pts.append(p.lerp(c, 0.025))
	for i in n:
		var a: Vector3 = inset_pts[i]; var b: Vector3 = inset_pts[(i + 1) % n]
		_quad_uv(st, a + Vector3.UP * y0, b + Vector3.UP * y0, b + Vector3.UP * (y1 - 0.5), a + Vector3.UP * (y1 - 0.5), DECK_SHADOW)
	# Horizontal concrete spandrel tiers + vertical piers along every perimeter edge
	var bands := [[y0, y1 - 8.2], [y1 - 6.8, y1 - 5.3], [y1 - 3.9, y1 - 2.4], [y1 - 1.1, y1 + 0.25]]
	for i in n:
		var a: Vector3 = pts[i]; var b: Vector3 = pts[(i + 1) % n]
		var edge := b - a
		var L := edge.length()
		if L < 1.0: continue
		var along := edge / L
		var out_n := Vector3(-along.z, 0.0, along.x) # outward normal
		if out_n.dot(a - c) < 0.0: out_n = -out_n
		for bnd in bands:
			var lo: float = bnd[0]; var hi: float = bnd[1]
			if hi <= lo: continue
			_quad_uv(st, a + Vector3.UP * lo, b + Vector3.UP * lo, b + Vector3.UP * hi, a + Vector3.UP * hi, ROOF_DECK)
			# Top cap of each spandrel ribbon
			var a_in := a - out_n * 0.45; var b_in := b - out_n * 0.45
			SHAPES.quad(st, a + Vector3.UP * hi, b + Vector3.UP * hi, b_in + Vector3.UP * hi, a_in + Vector3.UP * hi, DECK_PIER)
		# Vertical concrete columns every ~10m
		var cols := maxi(2, int(round(L / 10.5)))
		for ci in cols + 1:
			var p := a.lerp(b, float(ci) / float(cols))
			var col_w := along * 0.42
			var col_d := out_n * 0.22
			_quad_uv(st, p - col_w + col_d + Vector3.UP * y0, p + col_w + col_d + Vector3.UP * y0,
				p + col_w + col_d + Vector3.UP * y1, p - col_w + col_d + Vector3.UP * y1, DECK_PIER)
	# Top concrete parking surface
	for i in n:
		var a: Vector3 = pts[i] + Vector3.UP * (y1 - 0.95)
		var b: Vector3 = pts[(i + 1) % n] + Vector3.UP * (y1 - 0.95)
		var m: Vector3 = c + Vector3.UP * (y1 - 0.95)
		if (a - m).cross(b - m).y < 0.0:
			SHAPES.quad(st, m, b, a, a, Color("b8b4aa"))
		else:
			SHAPES.quad(st, m, a, b, b, Color("b8b4aa"))

static func _hvac_unit(st: SurfaceTool, at: Vector3, size: Vector3) -> void:
	SHAPES.box(st, at + Vector3.UP * (size.y * 0.5), size, HVAC_BODY)
	SHAPES.box(st, at + Vector3.UP * (size.y + 0.08), Vector3(size.x + 0.16, 0.16, size.z + 0.16), PRECAST_SHADE)
	SHAPES.box(st, at + Vector3.UP * (size.y + 0.22), Vector3(size.x * 0.62, 0.14, size.z * 0.62), HVAC_DARK)

static func _build_massing(st: SurfaceTool) -> void:
	# 1. All 12 Main-Grid mall wings (walls sunk to Y=27.0m, well below 30.9m min site ground)
	for wing in MAIN_WINGS:
		_box_m(st, wing[0], wing[1], 27.0, wing[4], wing[2], wing[3], wing[5], ROOF_TPO, wing[6], PRECAST_SHADE)

	# 2. Belk horizontal precast belt course & vertical brick pilasters along SE & SW facades
	SHAPES.box(st, Vector3(22.4, 48.2, 113.65), Vector3(103.6, 0.72, 0.45), PRECAST)
	SHAPES.box(st, Vector3(22.4, 41.8, 113.65), Vector3(103.4, 0.48, 0.36), PRECAST_SHADE)
	for xi in range(-24, 72, 12):
		if xi >= 8 and xi <= 38: continue # leave center SE entrance portico clean
		SHAPES.box(st, Vector3(float(xi), 42.2, 113.68), Vector3(1.15, 13.4, 0.42), PRECAST_SHADE)
	# Belk SW return facade (faces Bus Stop 509_39 & Woods Crossing Rd!)
	SHAPES.box(st, Vector3(-29.38, 48.2, 83.7), Vector3(0.42, 0.72, 59.8), PRECAST)
	SHAPES.box(st, Vector3(-29.38, 41.8, 83.7), Vector3(0.36, 0.48, 59.6), PRECAST_SHADE)
	for zi in range(58, 112, 11):
		SHAPES.box(st, Vector3(-29.40, 42.2, float(zi)), Vector3(0.42, 13.4, 1.1), PRECAST_SHADE)
	# Belk SW connector step belt course + inline Food Court / SW Anchor facade pilasters & cornice bands
	SHAPES.box(st, Vector3(-33.85, 44.5, 54.08), Vector3(9.6, 0.52, 0.36), PRECAST_SHADE)
	SHAPES.box(st, Vector3(-55.1, 45.6, 24.98), Vector3(33.2, 0.55, 0.38), PRECAST_SHADE)
	for xi in range(-68, -40, 9):
		SHAPES.box(st, Vector3(float(xi), 40.8, 25.02), Vector3(0.95, 11.4, 0.36), BRICK_EARTH)
	SHAPES.box(st, Vector3(-161.8, 46.4, 16.08), Vector3(68.8, 0.62, 0.40), PRECAST_SHADE)
	SHAPES.box(st, Vector3(-161.8, 40.8, 16.08), Vector3(68.6, 0.42, 0.34), PRECAST_SHADE)
	for xi in range(-190, -130, 12):
		SHAPES.box(st, Vector3(float(xi), 41.2, 16.12), Vector3(1.1, 12.2, 0.38), PRECAST_SHADE)
	# Belk rooftop penthouse
	_hvac_unit(st, Vector3(24.0, 48.9, 68.0), Vector3(12.0, 2.8, 10.5))
	_hvac_unit(st, Vector3(45.0, 48.9, 44.0), Vector3(8.5, 2.1, 7.5))

	# 3. Food Court stepped hipped-metal & pyramid glass skylight cupola (at lx=-81, lz=+8)
	var fc_x := -81.0; var fc_z := 8.0; var fc_y := 46.3
	SHAPES.box(st, Vector3(fc_x, fc_y + 1.1, fc_z), Vector3(28.0, 2.2, 22.0), SAGE_METAL)
	# Hipped surround rising from (28x22) to (13x10)
	var lo_pts := [
		Vector3(fc_x - 14.0, fc_y + 2.2, fc_z + 11.0), Vector3(fc_x + 14.0, fc_y + 2.2, fc_z + 11.0),
		Vector3(fc_x + 14.0, fc_y + 2.2, fc_z - 11.0), Vector3(fc_x - 14.0, fc_y + 2.2, fc_z - 11.0),
	]
	var hi_pts := [
		Vector3(fc_x - 6.5, fc_y + 4.4, fc_z + 5.0), Vector3(fc_x + 6.5, fc_y + 4.4, fc_z + 5.0),
		Vector3(fc_x + 6.5, fc_y + 4.4, fc_z - 5.0), Vector3(fc_x - 6.5, fc_y + 4.4, fc_z - 5.0),
	]
	var apex := Vector3(fc_x, fc_y + 7.1, fc_z)
	for i in 4:
		var j := (i + 1) % 4
		SHAPES.quad(st, lo_pts[i], lo_pts[j], hi_pts[j], hi_pts[i], SAGE_METAL)
		SHAPES.quad(st, hi_pts[i], hi_pts[j], apex, apex, SKYLIGHT)
		SHAPES.beam(st, hi_pts[i], apex, 0.22, BRONZE)

	# 4. Center Court stepped penthouse & linear concourse skylight vaults
	SHAPES.box(st, Vector3(-12.0, 48.4, -24.0), Vector3(36.0, 2.6, 30.0), PRECAST)
	SHAPES.box(st, Vector3(-12.0, 49.85, -24.0), Vector3(36.6, 0.35, 30.6), PRECAST_SHADE)
	for oz in [-7.0, 0.0, 7.0]:
		SHAPES.box(st, Vector3(-12.0, 50.4, -24.0 + oz), Vector3(22.0, 1.35, 3.6), SKYLIGHT)
		SHAPES.box(st, Vector3(-12.0, 51.15, -24.0 + oz), Vector3(22.2, 0.22, 3.8), BRONZE)
	# Concourse linear clerestory vaults running toward Food Court & JCPenney
	for span in [[-55.0, -32.0, -24.0], [32.0, 102.0, -22.0]]:
		var mx: float = (span[0] + span[1]) * 0.5
		var ml: float = span[1] - span[0]
		SHAPES.box(st, Vector3(mx, 48.1, span[2]), Vector3(ml, 1.5, 6.2), PRECAST_SHADE)
		SHAPES.box(st, Vector3(mx, 49.25, span[2]), Vector3(ml - 1.0, 1.0, 4.4), SKYLIGHT)

	# 5. East Skylight Gallery circular rotunda dome skylight (at world 6313,-514)
	var rot_c := _w_to_local(Vector2(6313.0, -514.0), 46.6)
	var r_out := 10.5
	var r_top := 4.8
	for i in 10:
		var a0 := TAU * float(i) / 10.0
		var a1 := TAU * float(i + 1) / 10.0
		var p0 := rot_c + Vector3(cos(a0) * r_out, 0.0, sin(a0) * r_out)
		var p1 := rot_c + Vector3(cos(a1) * r_out, 0.0, sin(a1) * r_out)
		var q0 := rot_c + Vector3(cos(a0) * r_out, 1.6, sin(a0) * r_out)
		var q1 := rot_c + Vector3(cos(a1) * r_out, 1.6, sin(a1) * r_out)
		var t0 := rot_c + Vector3(cos(a0) * r_top, 4.2, sin(a0) * r_top)
		var t1 := rot_c + Vector3(cos(a1) * r_top, 4.2, sin(a1) * r_top)
		var cap := rot_c + Vector3(0.0, 5.4, 0.0)
		SHAPES.quad(st, p0, p1, q1, q0, PRECAST)
		SHAPES.quad(st, q0, q1, t1, t0, SKYLIGHT)
		SHAPES.quad(st, t0, t1, cap, cap, SKYLIGHT)
		SHAPES.beam(st, q0, cap, 0.18, BRONZE)

	# 6. Dillard's 3-level East Wing (1995 Grid, +2.2 deg, roof Y=50.2m) + 5+5 roof dormer monitors!
	var dl: float = EAST_WING[0]; var dr: float = EAST_WING[1]
	var db: float = EAST_WING[2]; var df: float = EAST_WING[3]
	var dtop: float = EAST_WING[4]
	var d_ring := [e2w(dl, db), e2w(dr, db), e2w(dr, df), e2w(dl, df)]
	_poly_prism(st, d_ring, 27.0, dtop, PRECAST, ROOF_TPO)
	# Horizontal precast cornice & mid-level belt course around Dillard's + rhythmic south pilasters
	for band_y in [49.7, 44.2]:
		var b_pts := [e2w(dl - 0.3, db - 0.3), e2w(dr + 0.3, db - 0.3), e2w(dr + 0.3, df + 0.3), e2w(dl - 0.3, df + 0.3)]
		for i in 4:
			var a := _w_to_local(b_pts[i], band_y)
			var b := _w_to_local(b_pts[(i + 1) % 4], band_y)
			_quad_uv(st, a, b, b + Vector3.UP * 0.65, a + Vector3.UP * 0.65, PRECAST_SHADE)
	for pi in range(-50, 56, 15):
		var pa := _e_to_local(float(pi) - 0.65, 31.0, df + 0.28)
		var pb := _e_to_local(float(pi) + 0.65, 31.0, df + 0.28)
		_quad_uv(st, pa, pb, pb + Vector3.UP * 19.0, pa + Vector3.UP * 19.0, PRECAST_SHADE)
	# Signature Dillard's roof dormer/clerestory monitors (5 south + 5 north, visible in SC RFA ortho!)
	for side_z in [-28.5, 28.5]:
		for i in 5:
			var ex := -40.0 + float(i) * 20.0
			var c0 := _e_to_local(ex - 4.4, dtop - 0.1, side_z - 3.6)
			var c1 := _e_to_local(ex + 4.4, dtop - 0.1, side_z - 3.6)
			var c2 := _e_to_local(ex + 4.4, dtop - 0.1, side_z + 3.6)
			var c3 := _e_to_local(ex - 4.4, dtop - 0.1, side_z + 3.6)
			var up := Vector3.UP * 2.5
			var pk0 := _e_to_local(ex - 4.4, dtop + 3.6, side_z)
			var pk1 := _e_to_local(ex + 4.4, dtop + 3.6, side_z)
			var front_c := SKYLIGHT if side_z > 0.0 else PRECAST_SHADE
			var back_c := PRECAST_SHADE if side_z > 0.0 else SKYLIGHT
			SHAPES.quad(st, c3, c2, c2 + up, c3 + up, front_c)
			SHAPES.quad(st, c1, c0, c0 + up, c1 + up, back_c)
			SHAPES.quad(st, c0, c3, c3 + up, c0 + up, PRECAST)
			SHAPES.quad(st, c2, c1, c1 + up, c2 + up, PRECAST)
			SHAPES.quad(st, c3 + up, c2 + up, pk1, pk0, Color("8a8f92"))
			SHAPES.quad(st, c1 + up, c0 + up, pk0, pk1, Color("777c80"))
	# Dillard's east entrance arched/framed portico
	var de_pts := [e2w(59.0, -11.0), e2w(63.2, -11.0), e2w(63.2, 11.0), e2w(59.0, 11.0)]
	_poly_prism(st, de_pts, 30.0, 44.6, PRECAST_SHADE, PRECAST)
	var dg0 := _e_to_local(63.28, 35.5, -7.8)
	var dg1 := _e_to_local(63.28, 35.5, 7.8)
	_quad_uv(st, dg0, dg1, dg1 + Vector3.UP * 6.4, dg0 + Vector3.UP * 6.4, GLASS)

	# 7. Macy's, JCPenney & SW Anchor rooftop mechanical penthouses & brick pilasters
	_hvac_unit(st, Vector3(15.0, 48.5, -116.0), Vector3(14.0, 2.8, 12.0))
	_hvac_unit(st, Vector3(152.0, 48.1, -24.0), Vector3(15.0, 3.0, 14.0))
	_hvac_unit(st, Vector3(-152.0, 47.1, -36.0), Vector3(12.0, 2.6, 11.0))
	# Macy's west pilasters facing Haywood Rd
	for mx in range(-18, 52, 11):
		SHAPES.box(st, Vector3(float(mx), 41.0, -151.25), Vector3(1.4, 16.0, 0.5), BRICK_WARM)

	# 8. Two-Part 3-Tier Concrete Parking Decks (NW behind JCPenney + NE Wedge behind Dillard's)
	var nw_ring := [
		m2w(DECK_NW[0], DECK_NW[2]), m2w(DECK_NW[1], DECK_NW[2]),
		m2w(DECK_NW[1], DECK_NW[3]), m2w(DECK_NW[0], DECK_NW[3]),
	]
	_parking_deck_facade(st, nw_ring, 27.5, DECK_NW[4])
	_parking_deck_facade(st, DECK_NE_RING, 27.5, DECK_NE_TOP)
	# Concrete stair/elevator towers rising above the two parking decks
	SHAPES.box(st, Vector3(241.0, 41.5, -66.2), Vector3(8.5, 11.5, 5.2), DECK_PIER)
	SHAPES.box(st, Vector3(241.0, 47.4, -66.2), Vector3(9.0, 0.35, 5.6), BRONZE)
	var ne_tower := _w_to_local(Vector2(6447.0, -597.0), 42.0)
	SHAPES.box(st, ne_tower, Vector3(7.5, 11.5, 7.5), DECK_PIER)

static func _storefront_glazing(st: SurfaceTool, l: float, r: float, y0: float, y1: float, z: float, bays: int, dir_z := 1.0) -> void:
	# Multi-bay glazed entrance storefront with mullions, transom bar, and specular diagonals
	if dir_z >= 0.0:
		_quad_uv(st, Vector3(l, y0, z), Vector3(r, y0, z), Vector3(r, y1, z), Vector3(l, y1, z), GLASS)
	else:
		_quad_uv(st, Vector3(r, y0, z), Vector3(l, y0, z), Vector3(l, y1, z), Vector3(r, y1, z), GLASS)
	var step := (r - l) / float(bays)
	var h := y1 - y0
	for i in range(0, bays, 2):
		var p := Vector3(l + step * (float(i) + 0.14), y0 + 0.15, z + 0.03 * dir_z)
		var u := Vector3.RIGHT * step * 0.24
		var v := Vector3(step * 0.36, h - 0.30, 0.0)
		SHAPES.quad(st, p, p + u, p + u + v, p + v, GLASS_HI)
	for i in bays + 1:
		var x := l + step * float(i)
		SHAPES.box(st, Vector3(x, (y0 + y1) * 0.5, z + 0.07 * dir_z), Vector3(0.11, h, 0.16), BRONZE)
	# Transom & mid rails
	for ry in [y0 + 0.12, y0 + 2.55, y1 - 0.10]:
		SHAPES.box(st, Vector3((l + r) * 0.5, ry, z + 0.08 * dir_z), Vector3(r - l + 0.16, 0.13, 0.16), BRONZE)

static func _chalet_portico(st: SurfaceTool, root: Node3D, w, cx: float, front_z: float,
		span: float, depth: float, verified_sign: bool) -> void:
	# Signature Haywood Mall mountain-chalet entrance portico:
	# twin stacked-ledgestone piers, heavy-timber knee braces & pitched copper-edge
	# gable canopy, tall recessed glass vestibule, planters, bollards, and (only at
	# Main Entrance 2) the photographically verified "HAYWOOD MALL" sign panel.
	var p_center := m2w(cx, front_z + depth * 0.45)
	var gy: float = w.terrain.height(p_center.x, p_center.y)
	var half := span * 0.5
	var pier_z := front_z + depth * 0.62
	var pier_top := gy + 6.9
	var eave_y := gy + 8.35
	var ridge_y := gy + 10.65

	# 1. Twin stacked-ledgestone masonry piers with horizontal stone-course variation
	for side: float in [-1.0, 1.0]:
		var px := cx + side * (half - 1.1)
		SHAPES.box(st, Vector3(px, gy + 2.95, pier_z), Vector3(1.55, 7.9, 1.55), STONE_A)
		for band in range(6):
			var by := gy + 0.65 + float(band) * 1.12
			SHAPES.box(st, Vector3(px, by, pier_z), Vector3(1.62, 0.28, 1.62), STONE_B if band % 2 == 0 else STONE_A)
		SHAPES.box(st, Vector3(px, pier_top + 0.18, pier_z), Vector3(1.88, 0.36, 1.88), STONE_CAP)
		# Dark vertical timber/steel post rising from pier cap to roof truss
		SHAPES.box(st, Vector3(px, (pier_top + eave_y) * 0.5 + 0.3, pier_z), Vector3(0.42, 2.1, 0.42), TIMBER)
		# Diagonal knee braces supporting the soaring chalet canopy overhang
		SHAPES.beam(st, Vector3(px, pier_top + 0.55, pier_z), Vector3(px + side * 1.9, eave_y + 0.15, pier_z), 0.24, BRONZE)
		SHAPES.beam(st, Vector3(px, pier_top + 0.55, pier_z), Vector3(px - side * 1.6, eave_y + 0.35, pier_z), 0.24, BRONZE)
		SHAPES.beam(st, Vector3(px, pier_top + 0.55, pier_z), Vector3(px, eave_y + 0.15, pier_z + 2.1), 0.22, BRONZE)
		SHAPES.beam(st, Vector3(px, pier_top + 0.55, pier_z), Vector3(px, eave_y + 0.15, front_z + 0.3), 0.22, BRONZE)

	# 2. Soaring pitched heavy-timber mountain-chalet gable canopy (open underneath!)
	var z_back := front_z - 0.5
	var z_front := front_z + depth + 1.4
	var x_l := cx - half - 2.2
	var x_r := cx + half + 2.2
	# Underside timber soffit & exposed heavy rafters
	SHAPES.quad(st, Vector3(x_l, eave_y, z_back), Vector3(cx, ridge_y - 0.32, z_back),
		Vector3(cx, ridge_y - 0.32, z_front), Vector3(x_l, eave_y, z_front), TIMBER_SOFFIT)
	SHAPES.quad(st, Vector3(cx, ridge_y - 0.32, z_back), Vector3(x_r, eave_y, z_back),
		Vector3(x_r, eave_y, z_front), Vector3(cx, ridge_y - 0.32, z_front), TIMBER_SOFFIT)
	# Top weathered copper-terracotta standing-seam pitched roof planes
	SHAPES.quad(st, Vector3(x_l, eave_y + 0.34, z_front), Vector3(cx, ridge_y, z_front),
		Vector3(cx, ridge_y, z_back), Vector3(x_l, eave_y + 0.34, z_back), COPPER_ROOF)
	SHAPES.quad(st, Vector3(cx, ridge_y, z_front), Vector3(x_r, eave_y + 0.34, z_front),
		Vector3(x_r, eave_y + 0.34, z_back), Vector3(cx, ridge_y, z_back), COPPER_ROOF)
	# Front & rear bronze fascia gable beams + heavy timber tie beam
	for gz in [z_front, z_back]:
		SHAPES.beam(st, Vector3(x_l, eave_y + 0.16, gz), Vector3(cx, ridge_y - 0.12, gz), 0.34, BRONZE)
		SHAPES.beam(st, Vector3(cx, ridge_y - 0.12, gz), Vector3(x_r, eave_y + 0.16, gz), 0.34, BRONZE)
	for gx in [x_l, x_r]:
		SHAPES.beam(st, Vector3(gx, eave_y + 0.16, z_back), Vector3(gx, eave_y + 0.16, z_front), 0.32, BRONZE)
	SHAPES.beam(st, Vector3(cx, ridge_y - 0.18, z_back), Vector3(cx, ridge_y - 0.18, z_front), 0.42, TIMBER)
	SHAPES.beam(st, Vector3(cx - half + 0.4, eave_y + 0.05, pier_z), Vector3(cx + half - 0.4, eave_y + 0.05, pier_z), 0.38, TIMBER)
	# Exposed cross purlins & warm recessed evening downlights under the canopy
	for pi in 4:
		var pz := lerpf(z_back + 1.2, z_front - 1.2, float(pi) / 3.0)
		SHAPES.beam(st, Vector3(x_l + 0.6, eave_y + 0.02, pz), Vector3(cx, ridge_y - 0.40, pz), 0.18, TIMBER)
		SHAPES.beam(st, Vector3(cx, ridge_y - 0.40, pz), Vector3(x_r - 0.6, eave_y + 0.02, pz), 0.18, TIMBER)
	for lx_off in [-3.4, 0.0, 3.4]:
		SHAPES.box(st, Vector3(cx + lx_off, eave_y + 0.35, pier_z - 1.4), Vector3(0.65, 0.10, 0.65), LAMP_GLOW)

	# 3. Recessed stone-framed vestibule & tall double-door glass storefront
	SHAPES.box(st, Vector3(cx, gy + 3.1, front_z + 0.35), Vector3(span + 1.2, 6.6, 0.75), STONE_B)
	_storefront_glazing(st, cx - half + 0.9, cx + half - 0.9, gy + 0.04, gy + 5.15, front_z + 0.76, 6)
	# Push bars on twin entry double doors
	for dx in [-2.1, 2.1]:
		SHAPES.box(st, Vector3(cx + dx, gy + 1.12, front_z + 0.92), Vector3(1.1, 0.07, 0.09), SIGN_BG)

	# 4. Photographically verified "HAYWOOD MALL" framed entrance sign (Main Entrance 2 only!)
	if verified_sign:
		var sign_w := span - 3.6
		var sign_h := 2.45
		var sign_y := gy + 5.65
		var sign_z := pier_z + 0.12
		# Suspended bronze sign frame + crisp cream Simon panel (matching Wikimedia File:Haywood Entrance.jpg)
		SHAPES.box(st, Vector3(cx, sign_y, sign_z), Vector3(sign_w + 0.34, sign_h + 0.34, 0.28), BRONZE)
		SHAPES.box(st, Vector3(cx, sign_y, sign_z + 0.05), Vector3(sign_w, sign_h, 0.22), SIGN_BG)
		# Steel hanger rods to timber tie beam
		for sx in [-sign_w * 0.35, sign_w * 0.35]:
			SHAPES.box(st, Vector3(cx + sx, (sign_y + sign_h * 0.5 + eave_y) * 0.5, sign_z), Vector3(0.08, eave_y - (sign_y + sign_h * 0.5), 0.08), BRONZE)
		var lbl := Label3D.new()
		lbl.name = "HaywoodMallEntranceSign"
		lbl.text = "HAYWOOD MALL"
		lbl.font = FONTS.caps()
		lbl.font_size = 96
		lbl.pixel_size = (sign_w * 0.84) / lbl.font.get_string_size("HAYWOOD MALL", HORIZONTAL_ALIGNMENT_LEFT, -1, 96).x
		lbl.position = Vector3(cx, sign_y + 0.04, sign_z + 0.19)
		lbl.modulate = SIGN_INK
		lbl.outline_size = 0
		lbl.double_sided = false
		lbl.visibility_range_end = 280.0
		root.add_child(lbl)

		# Flanking sloped greenhouse-style glass storefront bay (left of Main Entrance 2,
		# visible in Wikimedia File:Haywood Mall (8118201226).jpg)
		var gl_l := cx - half - 10.5; var gl_r := cx - half - 0.8
		SHAPES.box(st, Vector3((gl_l + gl_r) * 0.5, gy + 0.42, front_z + 0.9), Vector3(gl_r - gl_l, 0.95, 1.9), BRICK_TAN)
		_storefront_glazing(st, gl_l + 0.15, gl_r - 0.15, gy + 0.88, gy + 3.45, front_z + 1.82, 4)
		SHAPES.quad(st, Vector3(gl_l, gy + 3.45, front_z + 1.82), Vector3(gl_r, gy + 3.45, front_z + 1.82),
			Vector3(gl_r, gy + 4.85, front_z + 0.12), Vector3(gl_l, gy + 4.85, front_z + 0.12), GLASS)
		for mi in 5:
			var mx := lerpf(gl_l, gl_r, float(mi) / 4.0)
			SHAPES.beam(st, Vector3(mx, gy + 3.45, front_z + 1.84), Vector3(mx, gy + 4.85, front_z + 0.14), 0.10, BRONZE)

	# 5. Low stacked-stone planter beds & dark entry bollards flanking the drop-off curb
	for side: float in [-1.0, 1.0]:
		var pl_x := cx + side * (half + 2.4)
		var pl_z := pier_z + 0.2
		var pgy: float = w.terrain.height(m2w(pl_x, pl_z).x, m2w(pl_x, pl_z).y)
		SHAPES.box(st, Vector3(pl_x, pgy + 0.35, pl_z), Vector3(3.2, 0.95, 2.2), STONE_A)
		SHAPES.box(st, Vector3(pl_x, pgy + 0.85, pl_z), Vector3(3.38, 0.12, 2.38), STONE_CAP)
		SHAPES.box(st, Vector3(pl_x, pgy + 1.22, pl_z), Vector3(2.7, 0.72, 1.7), PLANTER_GREEN)
	for bi in 5:
		var bx := lerpf(cx - half + 2.2, cx + half - 2.2, float(bi) / 4.0)
		var b_p := m2w(bx, pier_z + 2.0)
		var bgy: float = w.terrain.height(b_p.x, b_p.y)
		SHAPES.box(st, Vector3(bx, bgy + 0.45, pier_z + 2.0), Vector3(0.18, 0.95, 0.18), BRONZE)

static func _belk_portico(st: SurfaceTool, w) -> void:
	# Prominent SE anchor entrance portico facing Bus Stop 509_39 across the parking lot
	# (exact position lx in [+10, +36], lz=113.5..117.8 verified in SC RFA z19 ortho)
	var cx := 23.0; var fz := 113.5; var span := 25.0; var depth := 4.1
	var p := m2w(cx, fz + depth * 0.5)
	var gy: float = w.terrain.height(p.x, p.y)
	var top_y := gy + 7.2
	# Twin broad precast & brick entry wing piers + clean projecting canopy fascia
	for side: float in [-1.0, 1.0]:
		var px := cx + side * (span * 0.5 - 1.5)
		SHAPES.box(st, Vector3(px, gy + 3.2, fz + depth * 0.5), Vector3(3.0, 7.6, depth), PRECAST)
		SHAPES.box(st, Vector3(px, top_y + 0.18, fz + depth * 0.5), Vector3(3.25, 0.36, depth + 0.3), PRECAST_SHADE)
	# Deep projecting cantilevered canopy soffit & bronze cornice
	SHAPES.box(st, Vector3(cx, gy + 5.75, fz + depth * 0.55), Vector3(span + 1.4, 1.15, depth + 0.9), PRECAST)
	SHAPES.box(st, Vector3(cx, gy + 6.38, fz + depth + 0.45), Vector3(span + 1.6, 0.24, 0.22), BRONZE)
	# Recessed dark-bronze glazed double-height entrance vestibule
	_storefront_glazing(st, cx - 9.2, cx + 9.2, gy + 0.04, gy + 5.2, fz + 0.38, 8)
	# Warm under-canopy downlights
	for lx_off in [-6.0, -2.0, 2.0, 6.0]:
		SHAPES.box(st, Vector3(cx + lx_off, gy + 5.14, fz + depth * 0.65), Vector3(0.75, 0.08, 0.55), LAMP_GLOW)
	# Curbside protective bollards
	for bi in 6:
		var bx := lerpf(cx - 8.5, cx + 8.5, float(bi) / 5.0)
		var bp := m2w(bx, fz + depth + 1.05)
		SHAPES.box(st, Vector3(bx, w.terrain.height(bp.x, bp.y) + 0.45, fz + depth + 1.05), Vector3(0.18, 0.95, 0.18), BRONZE)

static func _anchor_portico(st: SurfaceTool, w, cx: float, fz: float, dir_z: float, span: float) -> void:
	# Clean stylized entrance portico for secondary anchor faces (Macy's W, JCPenney N, SW Anchor)
	var p := m2w(cx, fz + dir_z * 1.8)
	var gy: float = w.terrain.height(p.x, p.y)
	var z_mid := fz + dir_z * 1.6
	SHAPES.box(st, Vector3(cx, gy + 5.4, z_mid), Vector3(span, 0.95, 3.4), PRECAST_SHADE)
	for side: float in [-1.0, 1.0]:
		SHAPES.box(st, Vector3(cx + side * (span * 0.5 - 0.9), gy + 2.5, z_mid), Vector3(1.6, 5.8, 3.2), PRECAST)
	var gz := fz + dir_z * 0.25
	_quad_uv(st, Vector3(cx - span * 0.36, gy + 0.05, gz), Vector3(cx + span * 0.36, gy + 0.05, gz),
		Vector3(cx + span * 0.36, gy + 4.85, gz), Vector3(cx - span * 0.36, gy + 4.85, gz), GLASS)

static func _light_pole(st: SurfaceTool, w, wp: Vector2) -> void:
	# Tall commercial mall parking-lot twin-head floodlight pole on a concrete base
	var gy: float = w.terrain.height(wp.x, wp.y)
	var p := _w_to_local(wp, gy)
	SHAPES.box(st, p + Vector3.UP * 0.45, Vector3(0.62, 1.1, 0.62), DECK_PIER)
	SHAPES.box(st, p + Vector3.UP * 5.8, Vector3(0.22, 10.6, 0.22), BRONZE)
	SHAPES.box(st, p + Vector3.UP * 11.1, Vector3(1.85, 0.18, 0.24), BRONZE)
	for sx in [-0.72, 0.72]:
		SHAPES.box(st, p + Vector3(sx, 11.02, 0.0), Vector3(0.56, 0.14, 0.36), BRONZE)
		SHAPES.box(st, p + Vector3(sx, 10.92, 0.0), Vector3(0.48, 0.06, 0.28), LAMP_GLOW)

static func _build_entrances(st: SurfaceTool, root: Node3D, w) -> void:
	# 1. Signature Main Entrance 2 portico (with verified "HAYWOOD MALL" sign & flanking glass bay)
	_chalet_portico(st, root, w, -82.3, 39.6, 14.2, 7.6, true)

	# 2. Secondary South Entrance 1 portico (between Food Court & SW anchor, no unverified text)
	_chalet_portico(st, root, w, -114.6, 25.9, 10.8, 5.4, false)

	# 3. Belk SE Entrance Portico (facing Stop 509_39 directly across the parking lot!)
	_belk_portico(st, w)

	# 3b. Subtle recessed inline clerestory/retail storefront bays right of Main Entrance 2
	for bay_x: float in [-64.0, -54.5, -45.5]:
		var bp := m2w(bay_x, 25.0)
		var bgy: float = w.terrain.height(bp.x, bp.y)
		_storefront_glazing(st, bay_x - 3.2, bay_x + 3.2, bgy + 0.9, bgy + 4.1, 24.92, 3)
		SHAPES.box(st, Vector3(bay_x, bgy + 4.35, 25.25), Vector3(6.8, 0.38, 0.85), BRONZE)

	# 4. Secondary anchor porticos (Macy's West, JCPenney North, NW dining awnings)
	_anchor_portico(st, w, 15.0, -151.0, -1.0, 18.0)
	# NW Dining Pavilion warm bronze patio awnings
	for ax: float in [66.0, 76.0, 86.0, 95.0]:
		var ap := m2w(ax, -101.5)
		var agy: float = w.terrain.height(ap.x, ap.y)
		SHAPES.box(st, Vector3(ax, agy + 3.6, -102.6), Vector3(6.8, 0.55, 2.2), BRONZE)
		_storefront_glazing(st, ax - 3.1, ax + 3.1, agy + 0.2, agy + 3.25, -101.58, 3, -1.0)

	# 5. Tall twin-head light poles where the 2026 aerial shows them, on the bay-row axes
	for i in range(0, LAMPS.size(), 2):
		_light_pole(st, w, Vector2(LAMPS[i], LAMPS[i + 1]))

static func build(w) -> Dictionary:
	var root := Node3D.new()
	root.name = "HaywoodMall"
	root.transform = Transform3D(FRAME, Vector3(ORIGIN.x, 0.0, ORIGIN.y))
	w.add_child(root)

	var mat := ShaderMaterial.new()
	mat.shader = preload("res://world/pickwick.gdshader")

	var st_mass := SurfaceTool.new()
	st_mass.begin(Mesh.PRIMITIVE_TRIANGLES)
	_build_massing(st_mass)
	st_mass.index()
	SHAPES.emit(root, st_mass, "Massing", mat, 1150.0)

	var st_ent := SurfaceTool.new()
	st_ent.begin(Mesh.PRIMITIVE_TRIANGLES)
	_build_entrances(st_ent, root, w)
	st_ent.index()
	SHAPES.emit(root, st_ent, "Entrances", mat, 380.0)
	_stripes(w, root)

	return {}
