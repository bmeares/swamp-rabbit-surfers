extends RefCounted
# Authored routes for the Trail Network chapter, in world x/z metres. Trail
# routes follow the Swamp Rabbit Trail graph (data/story_routes.json); the slow
# zones and the neighbors' spots were checked clear of buildings, trees and road
# lanes in the actual streamed world. Nothing here changes static geometry: every prop
# is spawned at runtime by the task modules.

# Green: the county's Swamp Rabbit Trail north-west from the board's trail point (the trail graph's own vertices).
const GREEN := [Vector2(-1218.6, -810.6), Vector2(-1233.4, -824.8), Vector2(-1245.9, -837.2), Vector2(-1258.5, -849.6), Vector2(-1271.0, -862.0),
	Vector2(-1283.5, -874.3), Vector2(-1296.1, -886.7), Vector2(-1308.6, -899.1), Vector2(-1321.3, -912.5), Vector2(-1333.9, -926.0), Vector2(-1346.6, -939.4),
	Vector2(-1350.9, -944.0), Vector2(-1363.4, -957.2), Vector2(-1374.3, -968.6), Vector2(-1385.7, -981.5)]
# The five neighbors stand at their own spots beside it: arc length along GREEN and metres to the left (the street side,
# away from the river). Each wish draws a dotted "missing link" from them toward the place they named.
const NEIGHBOR_S := [38.0, 80.0, 122.0, 164.0, 206.0]
const NEIGHBOR_SIDE := 4.4
const WISH_LINK_M := 17.0
# Blue: board to the South Hudson Street trailhead, across the Unity bridge on the east bank.
const BLUE := [Vector2(-1218.6, -810.6), Vector2(-1188.2, -781.4), Vector2(-1177.7, -768.8), Vector2(-1152.2, -798.8), Vector2(-1141.9, -789.5),
	Vector2(-1108.1, -754.7), Vector2(-1093.5, -741.2), Vector2(-1067.4, -719.5), Vector2(-1040.0, -699.4), Vector2(-983.4, -661.7), Vector2(-976.9, -656.8),
	Vector2(-961.3, -643.0), Vector2(-947.2, -627.6), Vector2(-938.9, -616.9), Vector2(-918.2, -581.5), Vector2(-909.9, -570.9), Vector2(-899.6, -562.3),
	Vector2(-893.9, -558.7), Vector2(-882.1, -553.3), Vector2(-870.0, -549.8), Vector2(-866.2, -548.2), Vector2(-862.6, -546.0), Vector2(-859.4, -543.2),
	Vector2(-854.4, -536.4), Vector2(-850.3, -518.7), Vector2(-845.2, -510.6), Vector2(-838.5, -504.0)]
# Where the Blue ride slows: the river bridge and the trailhead arrival.
const SLOW_ZONES := [{"at": Vector2(-1165.0, -783.8), "radius": 14.0, "label": "BRIDGE"}, {"at": Vector2(-852.0, -527.0), "radius": 13.0, "label": "TRAILHEAD"}]
# Gold: the city link, from the South Hudson Street trailhead back along the west bank to the board, where it meets the
# county's trail and Ty and Calin wait.
const GOLD := [Vector2(-838.5, -504.0), Vector2(-830.3, -499.3), Vector2(-843.8, -475.0), Vector2(-866.5, -477.8), Vector2(-887.4, -478.3), Vector2(-906.8, -480.1),
	Vector2(-913.9, -481.3), Vector2(-927.4, -484.7), Vector2(-934.1, -487.0), Vector2(-953.9, -495.5), Vector2(-972.8, -507.3), Vector2(-984.5, -516.5),
	Vector2(-994.6, -526.1), Vector2(-1008.2, -543.1), Vector2(-1016.4, -555.9), Vector2(-1023.2, -568.7), Vector2(-1027.5, -579.6), Vector2(-1030.6, -589.5),
	Vector2(-1035.9, -614.1), Vector2(-1038.2, -621.5), Vector2(-1041.0, -628.7), Vector2(-1044.5, -635.7), Vector2(-1048.5, -642.4), Vector2(-1053.1, -648.6),
	Vector2(-1058.1, -654.5), Vector2(-1102.0, -696.3), Vector2(-1117.2, -708.7), Vector2(-1134.6, -720.4), Vector2(-1142.1, -726.2), Vector2(-1155.9, -738.9),
	Vector2(-1166.7, -751.1), Vector2(-1174.5, -762.7), Vector2(-1177.7, -768.8), Vector2(-1188.2, -781.4), Vector2(-1218.6, -810.6)]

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

# The farthest point ahead, up to `most` metres, that can be ridden at in a straight line without leaving the path: a marker
# there never points across the bend of a river or past the end of a bridge.
static func lead(route: Array, s: float, most := 25.0, stray := 1.0) -> float:
	var far := most
	while far > 6.0:
		var a := at(route, s); var b := at(route, s + far)
		var straight := true
		for k in range(1, ceili(far / 3.0)):
			var q := at(route, s + k * 3.0)
			if q.distance_to(Geometry2D.get_closest_point_to_segment(q, a, b)) > stray: straight = false; break
		if straight: break
		far -= 3.0
	return s + far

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
