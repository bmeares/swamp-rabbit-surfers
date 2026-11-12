extends RefCounted
# Authored routes for the Trail Network chapters, in world x/z metres. Trail
# routes follow the Swamp Rabbit Trail graph (data/story_routes.json); the Orange
# spur and slow zones were checked clear of buildings, trees and road lanes in
# the actual streamed world. Nothing here changes static geometry: every prop
# is spawned at runtime by the task modules.

# Green: the counting stretch, from the board's trail point north-west.
const COUNT := [Vector2(-1218.6, -810.6), Vector2(-1233.4, -824.8), Vector2(-1308.6, -899.1), Vector2(-1334.0, -926.0)]
# Orange: the player's sketch exercise, a practice link from the trail toward a
# nearby neighborhood (not a stated plan). Points 1..3 are the three decision
# posts (straight, left, right); the last point is the sketch's end.
const ORANGE := [Vector2(-1334.0, -926.0), Vector2(-1352.5, -907.7), Vector2(-1369.6, -890.8), Vector2(-1351.3, -872.3), Vector2(-1371.2, -852.6)]
# Blue: board to the South Hudson Street trailhead, across the Unity bridge on the east bank.
const BLUE := [Vector2(-1218.6, -810.6), Vector2(-1188.2, -781.4), Vector2(-1177.7, -768.8), Vector2(-1152.2, -798.8), Vector2(-1141.9, -789.5),
	Vector2(-1108.1, -754.7), Vector2(-1093.5, -741.2), Vector2(-1067.4, -719.5), Vector2(-1040.0, -699.4), Vector2(-983.4, -661.7), Vector2(-976.9, -656.8),
	Vector2(-961.3, -643.0), Vector2(-947.2, -627.6), Vector2(-938.9, -616.9), Vector2(-918.2, -581.5), Vector2(-909.9, -570.9), Vector2(-899.6, -562.3),
	Vector2(-893.9, -558.7), Vector2(-882.1, -553.3), Vector2(-870.0, -549.8), Vector2(-866.2, -548.2), Vector2(-862.6, -546.0), Vector2(-859.4, -543.2),
	Vector2(-854.4, -536.4), Vector2(-850.3, -518.7), Vector2(-845.2, -510.6), Vector2(-838.5, -504.0)]
# Where the Blue ride slows: the river bridge and the trailhead arrival.
const SLOW_ZONES := [{"at": Vector2(-1165.0, -783.8), "radius": 14.0, "label": "BRIDGE"}, {"at": Vector2(-852.0, -527.0), "radius": 13.0, "label": "TRAILHEAD"}]
# Gold: back to the board on the west bank, the trail's direct line.
const GOLD := [Vector2(-838.5, -504.0), Vector2(-830.3, -499.3), Vector2(-843.8, -475.0), Vector2(-866.5, -477.8), Vector2(-887.4, -478.3), Vector2(-906.8, -480.1),
	Vector2(-913.9, -481.3), Vector2(-927.4, -484.7), Vector2(-934.1, -487.0), Vector2(-953.9, -495.5), Vector2(-972.8, -507.3), Vector2(-984.5, -516.5),
	Vector2(-994.6, -526.1), Vector2(-1008.2, -543.1), Vector2(-1016.4, -555.9), Vector2(-1023.2, -568.7), Vector2(-1027.5, -579.6), Vector2(-1030.6, -589.5),
	Vector2(-1035.9, -614.1), Vector2(-1038.2, -621.5), Vector2(-1041.0, -628.7), Vector2(-1044.5, -635.7), Vector2(-1048.5, -642.4), Vector2(-1053.1, -648.6),
	Vector2(-1058.1, -654.5), Vector2(-1102.0, -696.3), Vector2(-1117.2, -708.7), Vector2(-1134.6, -720.4), Vector2(-1142.1, -726.2), Vector2(-1155.9, -738.9),
	Vector2(-1166.7, -751.1), Vector2(-1174.5, -762.7), Vector2(-1177.7, -768.8), Vector2(-1188.2, -781.4), Vector2(-1218.6, -810.6)]
const GOLD_CHECKPOINTS := [0.25, 0.5, 0.75, 1.0]
# Calin's drive: the streets have to go around the river (about 1.8 km).
const CALIN := [Vector2(-830.0, -469.7), Vector2(-766.9, -584.8), Vector2(-749.9, -622.5), Vector2(-694.7, -754.5), Vector2(-666.0, -828.8), Vector2(-880.0, -983.5),
	Vector2(-906.0, -1000.7), Vector2(-1139.6, -1170.9), Vector2(-1144.0, -1175.1), Vector2(-1145.4, -1186.3), Vector2(-1139.5, -1224.5), Vector2(-1143.3, -1234.7),
	Vector2(-1152.7, -1246.5), Vector2(-1159.7, -1249.9), Vector2(-1180.6, -1254.2), Vector2(-1194.3, -1265.7), Vector2(-1200.2, -1258.8), Vector2(-1221.8, -1203.0),
	Vector2(-1235.8, -1175.0), Vector2(-1254.9, -1146.5), Vector2(-1278.2, -1117.7), Vector2(-1316.8, -1076.9), Vector2(-1415.7, -988.1), Vector2(-1423.9, -982.2),
	Vector2(-1393.7, -950.2), Vector2(-1386.7, -939.0), Vector2(-1383.9, -929.5), Vector2(-1384.0, -919.6), Vector2(-1396.2, -837.4), Vector2(-1370.9, -836.9),
	Vector2(-1345.9, -834.0), Vector2(-1330.8, -831.5), Vector2(-1313.5, -825.7), Vector2(-1294.4, -810.5), Vector2(-1235.8, -753.0)]
const RIVAL_STOP_NAMES := ["South Hudson Street", "Welborn Street", "Mayberry Street"]

static func length(route: Array) -> float:
	var total := 0.0
	for i in route.size() - 1: total += (route[i] as Vector2).distance_to(route[i + 1])
	return total

static func at(route: Array, s: float) -> Vector2:
	s = maxf(0.0, s)
	for i in route.size() - 1:
		var a: Vector2 = route[i]; var b: Vector2 = route[i + 1]; var d := a.distance_to(b)
		if s <= d or i == route.size() - 2: return a.lerp(b, clampf(s / maxf(d, .001), 0.0, 1.0))
		s -= d
	return route[-1]

static func tangent(route: Array, s: float) -> Vector2:
	var a := at(route, s - 1.5); var b := at(route, s + 1.5)
	return (b - a).normalized() if a.distance_to(b) > .01 else Vector2(0, -1)

# Arc length of the closest point to p, and its distance: {s, off}. `from`/`to`
# limit the search window so a rider is never placed on a later leg nearby.
static func project(route: Array, p: Vector2, from := 0.0, to := INF) -> Dictionary:
	var best := {"s": from, "off": INF}
	var walked := 0.0
	for i in route.size() - 1:
		var a: Vector2 = route[i]; var b: Vector2 = route[i + 1]; var d := a.distance_to(b)
		if walked + d >= from and walked <= to:
			var q := Geometry2D.get_closest_point_to_segment(p, a, b)
			var s := clampf(walked + a.distance_to(q), from, to)
			var off := p.distance_to(at(route, s))
			if off < float(best.off): best = {"s": s, "off": off}
		walked += d
	return best

static func vertex_s(route: Array, index: int) -> float:
	var total := 0.0
	for i in mini(index, route.size() - 1): total += (route[i] as Vector2).distance_to(route[i + 1])
	return total
