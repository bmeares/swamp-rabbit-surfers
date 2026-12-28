extends RefCounted
## The three laps as polygons with rounded corners: [x, z, radius, height, half width]. +x is east, +z is south; places on the lap are named by a point near them.
const T := preload("res://games/cup/track.gd")
static func v(x: float, z: float) -> Vector2: return Vector2(x, z)

static func of(id: String) -> Dictionary: return {"trail": trail, "main": street, "falls": falls}[id].call()

## Unity Park and the Swamp Rabbit Trail. The creek runs from north to south; the lap crosses it three times.
static func trail() -> Dictionary: return {
	"start": v(-6, 62), "water": -1.6, "wall": "fence",
	"corners": [[-100, 62, 24, .6, 6.8], [86, 62, 25, .6, 6.8], [86, -14, 10, 1.6, 7.0], [64, -14, 10, 1.8, 7.0], [64, 30, 13, 2.0, 6.4], [-36, 30, 14, 2.2, 6.2],
		[-36, -46, 15, 1.6, 6.4], [46, -46, 11, 1.4, 6.8], [46, -70, 11, 1.2, 6.8], [-100, -70, 22, 1.0, 6.4], [-100, -34, 14, .9, 6.6], [-132, -16, 14, 1.2, 6.6], [-132, 14, 14, 1.2, 6.6], [-100, 32, 14, .8, 6.6]],
	"cuts": [{"corners": [[-101, -46, 0, 1, 3.0], [-99, -14, 40, .9, 2.4], [-101, 16, 40, .9, 2.4], [-100, 44, 0, .7, 3.0]], "skin": T.DIRT, "verge": .9}],
	"skins": [[v(24, 30), v(-13, 30), T.DECK], [v(12, -70), v(-58, -70), T.PLANK], [v(6, 62), v(27, 62), T.DECK]],
	"gaps": [{"at": v(3, -46), "len": 11.0}],
	"ramps": [{"at": v(-5, -46), "len": 8.0, "high": 1.5}, {"at": v(30, 62), "len": 6.0, "high": .9, "x": 4.4, "wide": 1.9}],
	# Out of the hairpin, stay left for the speed strip or cross to the right for the depot roof.
	"launch": {"at": v(10, -70), "x": 3.3, "wide": 3.0, "len": 10.5, "high": 1.8, "lift": 22.3, "roof": "depot", "reach": 23.5, "depth": 12.0},
	"pads": [{"at": v(-16, -46), "x": 0.0}, {"at": v(86, 18), "x": -3.6}, {"at": v(-21, -70), "x": -3.0}, {"at": v(-80, -70), "x": 2.6}, {"at": v(-50, 62), "x": 3.4}, {"at": v(-100, 0), "way": 1}],
	"crates": [{"at": v(50, 62), "row": [-.8, -.27, .27, .8]}, {"at": v(-36, 8), "row": [-.7, 0.0, .7]}, {"at": v(26, -70), "row": [-.7, 0.0, .7]}, {"at": v(-132, 0), "row": [-.6, 0.0, .6]}],
	"creek": [v(28, -150), v(14, -100), v(-10, -78), v(2, -46), v(14, -18), v(2, 12), v(6, 30), v(6, 46), v(18, 66), v(26, 92), v(20, 150)], "creek_wide": 7.5}

## Downtown at dusk.
static func street() -> Dictionary: return {
	"start": v(0, 50), "wall": "planter",
	"corners": [[0, 108, 17, 0, 7.0], [0, -85, 14, 3.5, 7.0], [80, -85, 13, 4.0, 6.4], [80, -25, 12, 3.0, 6.4], [30, -25, 10.5, 2.4, 7.0], [30, -2, 10.5, 2.0, 7.0], [134, -2, 11, 1.4, 7.0], [134, 22, 11, 1.2, 7.0],
		[44, 22, 12, 1.4, 6.4], [44, 64, 12, .9, 6.4], [110, 64, 13, .4, 6.6], [110, 108, 14, 0, 6.6]],
	"cuts": [{"corners": [[74, 21, 0, 1.4, 3.2], [64, 24, 6, 1.4, 2.8], [64, 60, 6, .9, 2.8], [76, 65, 0, .9, 3.2]], "skin": T.PAVER, "verge": .5}],
	"skins": [[v(48, -25), v(48, -2), T.PAVER], [v(0, 20), v(0, -30), T.PAVER]],
	"ramps": [{"at": v(84, -2), "len": 7.0, "high": 1.3, "x": 0.0, "wide": 2.6}, {"at": v(64, 40), "len": 5.0, "high": 1.0, "way": 1}],
	# The longest flight, or a crate under the hotel.
	"launch": {"at": v(0, 14), "x": -3.45, "wide": 3.0, "len": 12.0, "high": 2.2, "lift": 25.0, "roof": "hotel", "reach": 26.5, "depth": 15.2},
	"pads": [{"at": v(0, 20), "x": -3.45}, {"at": v(0, -52), "x": 3.0}, {"at": v(74, -2), "x": 0.0}, {"at": v(60, 108), "x": 3.0}, {"at": v(100, 22), "x": -3.2}],
	"crates": [{"at": v(0, -20), "row": [-.8, -.27, .27, .8]}, {"at": v(80, -56), "row": [-.7, 0.0, .7]}, {"at": v(112, 22), "row": [-.7, 0.0, .7]}, {"at": v(110, 86), "row": [-.7, 0.0, .7]}]}

## Down and up through Falls Park. The river runs from north to south and falls at z = 14.
static func falls() -> Dictionary: return {
	"start": v(100, 26), "water": -.9, "wall": "stone",
	"corners": [[100, 84, 22, 9, 6.8], [100, -70, 18, 11, 6.6], [40, -70, 10.5, 9.4, 7.0], [40, -47, 10.5, 8.0, 7.0], [80, -47, 10.5, 7.2, 7.0], [80, -24, 10.5, 6.5, 7.0], [26, -24, 13, 5.8, 6.6], [26, 36, 14, 2.6, 6.6],
		[-58, 36, 15, 2.4, 6.4], [-58, -34, 11.5, 5.2, 6.8], [-83, -34, 11.5, 6.0, 6.8], [-83, 82, 20, 8.6, 6.6], [-40, 82, 46, 9.2, 6.2], [-2, 100, 52, 9.6, 6.2], [44, 82, 46, 9.2, 6.2]],
	"cuts": [{"corners": [[50, -47, 0, 7.9, 3.4], [63, -46, 8, 7.6, 3.0], [63, -25, 8, 6.4, 3.0], [48, -24, 0, 6.1, 3.4]], "skin": T.DIRT, "verge": .8}],
	"skins": [[v(-42, 82), v(42, 82), T.DECK]],
	"gaps": [{"at": v(-3, 36), "len": 12.0}],
	"ramps": [{"at": v(6, 36), "len": 8.0, "high": 1.7}, {"at": v(100, -30), "len": 6.0, "high": .9, "x": -4.2, "wide": 1.9}],
	# Hold the inside line out of the turn for a crate in the air. Two boosts on the road below.
	"launch": {"at": v(-83, -7), "x": -3.3, "wide": 2.7, "len": 10.0, "high": 1.65, "lift": 21.8, "roof": "pavilion", "reach": 23.5, "depth": 12.0, "crate": true},
	"pads": [{"at": v(18, 36), "x": 0.0}, {"at": v(100, -10), "x": 3.0}, {"at": v(-83, 20), "x": 2.8}, {"at": v(-83, 48), "x": -2.8}, {"at": v(26, -4), "x": 2.8}],
	"walls": [[v(-83, -20), v(-83, 62), 0, "hedge"], [v(84, -24), v(40, -24), 0, "hedge"], [v(-16, 36), v(-44, 36), -1, "hedge"]],
	"crates": [{"at": v(100, 4), "row": [-.8, -.27, .27, .8]}, {"at": v(50, -24), "row": [-.7, 0.0, .7]}, {"at": v(-58, 6), "row": [-.7, 0.0, .7]}, {"at": v(-2, 98), "row": [-.7, 0.0, .7]}],
	"creek": [v(-20, -170), v(-14, -110), v(-22, -60), v(-10, -20), v(-6, 14), v(-9, 36), v(-14, 60), v(-2, 100), v(10, 170)], "creek_wide": 8.0}
