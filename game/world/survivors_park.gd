extends RefCounted
## Cancer Survivors Park. The SRT crosses the Reedy below the pavilion.
## Both the city bridge record and the two-level park use the same survey
## frame. The old boardwalk marker is in the middle of the river.
const HIT := Vector2(278.6226, 431.1530)
const AXIS := Vector2(.697396, .716686)
const HALF := 21.
const WEST := -13.0734375
const EAST := -11.7296875
const COURT := Vector2(310.15, 452.85)
const ROOF_CENTER := Vector2(310.4963, 454.4926) # centroid of the county footprint
const LEVEL := -8.18
const RIM := 10.35
const SIDES := 80
const BASE := Vector3(COURT.x, EAST, COURT.y)
# The outside verge of gis_414_0 at the first bend of trail 52.
const ENTRY := Vector2(319.9623, 440.8666)
const ENTRY_Y := -9.977813
# The mapped channel beside trail 59, in world x/z metres.
const REEDY := [Vector2(285.,409.6), Vector2(284.,424.1), Vector2(270.2,442.2),
		Vector2(265.,449.1), Vector2(261.4,456.9)]
const PATH := "res://world/market/survivors_"

# Leap of Faith Overlook (OSM way 396567003), at the hairpin of trail 58.
# The timber legs keep the trail's centre line. The platform is traced from
# the City's leaf-off 2017 aerial. The survey ring is its edge, not a path.
const LEAP_TRAIL := 58
const LEAP_NAME := "Leap of Faith Overlook"
const LEAP := Vector2(270., 520.)
const LEAP_Y := -3.69
# The city's own line of the boardwalk (gis_411) loops out past the
# platform, over the bank. Its paving stops at the two timber joints.
const LEAP_WALK := "gis_411_0"
const LEAP_UPPER := "leap_upper"
const LEAP_JOINTS := [[Vector2(257.30, 517.79), Vector2(.97151, .23698)],  # centre, bearing toward the deck
	[Vector2(257.70, 522.47), Vector2(.98094, .19431)]]
# From the two western paving joints to the level overlook. Stations in
# world metres follow trail 58 around the bend. The upper joint is just
# east of the side landing in the 2017 imagery. The lower is at the start
# of the parallel straight. Both runs keep the 3.6 m City walk width.
const LEAP_RAMPS := [
	[Vector3(224.71,-3.78,511.46), Vector3(231.,-3.75,511.42), Vector3(237.7,-3.72,511.37),
		Vector3(242.3,-3.71,511.94), Vector3(246.6,-3.70,513.3), Vector3(250.7,-3.695,515.22),
		Vector3(254.8,-3.69,517.05), Vector3(257.3,LEAP_Y,517.79)],
	[Vector3(224.44,-2.39,521.78), Vector3(229.4,-2.65,518.71), Vector3(232.8,-2.82,517.6),
		Vector3(236.1,-2.97,517.14), Vector3(239.5,-3.12,517.28), Vector3(242.9,-3.26,517.96),
		Vector3(248.,-3.46,519.76), Vector3(252.8,-3.62,521.37), Vector3(257.7,LEAP_Y,522.47)]]
const LEAP_HW := 1.8
const CHURCH_ENTRY := Vector2(175.7,524.4)
const PLAZA_TURN := Vector3(222., -11.07, 421.3) # trail 58, where City lines 410 and 411 meet
const LEAP_AREA := Rect2(256., 513.5, 20.7, 14.) # level platform and its two short legs
const LEAP_CORRIDOR := Rect2(205., 508., 73., 26.) # includes both paved run-ins
# Clip the draped trail and shoulders all the way to the paving. The
# western cuts sit on the normals of the first two timber cross-sections.
const LEAP_SPAN: Array[PackedVector2Array] = [
	[Vector2(224.68,508.), Vector2(277.5,508.), Vector2(277.5,528.), Vector2(224.81,528.)],
	[Vector2(222.48,518.6), Vector2(230.,514.), Vector2(237.,528.), Vector2(227.,525.94)]]
const LEAP_EDGE: PackedVector2Array = [
	Vector2(257.76,515.90), Vector2(259.72,516.53), Vector2(269.60,517.71), # river side
	Vector2(269.35,516.40), Vector2(270.20,515.10), Vector2(272.,514.75), Vector2(273.90,515.55),
	Vector2(275.30,517.50), Vector2(275.55,520.), Vector2(274.90,522.90), Vector2(273.30,525.20),
	Vector2(270.60,526.15), Vector2(267.77,525.79), Vector2(260.11,524.78), Vector2(257.32,524.38), # hill side
	Vector2(258.08,520.56), Vector2(260.69,521.22), Vector2(265.63,521.87), # the open slot between the legs
	Vector2(265.90,521.35), Vector2(265.19,520.81), Vector2(259.08,520.07), Vector2(256.84,519.68)]
# The trail's level shelf ended in a ten metre cliff under the overlook.
# With the trail on posts, the hillside keeps the slope of the survey.
# Rows run south from (260, 512), columns east, four metres apart.
const LEAP_BANK := [
	[-6., -8.1, -9.2, -10.6, -14.],
	[-4.6, -5.7, -6.7, -7.5, -8.4],
	[-4.15, -4.8, -5.6, -6.3, -7.3],
	[-3.95, -4.35, -4.9, -5.6, -6.5],
	[-3.9, -4., -4.4, -4.9, -5.6]]

# The west-bank concrete garden walk (city.Trails 408 and 409, OSM
# 818157223). The City records split at the side landing. Its original
# survey node is common to both, before the two polylines are simplified.
const GATE := Vector2(240.2, 400.7)
const NORTH_BEND := Vector2(233.5, 414.3)
const FORK := Vector2(232.96, 417.79)
const ALONG := Vector2(-.45, .89302855)
# Match the adjoining stone path. The maps give centre lines only. Fit
# the landings between the plaza and the first stone riser at <= 6%.
const WALK_HW := 1.45
const FORK_Y := -11.84
const UPPER := Vector2(226.75, 431.15)
const LOWER := Vector2(237., 426.1)  # leave a half-metre verge beside the side landing
const UPPER_Y := -11.07
const LOWER_Y := -11.68
const BENDS_ID := "gis_409_0"
const SPUR_ID := "survivors_landing"

# The 4 m contour mesh crosses the bends like a flight of stairs, then
# falls five metres below the return. Fit a bank beneath the paving on
# both the 4 m ground and the 8 m streamed display grid. Leave the trail
# on the west and the river and pavilion to the east on their own grades.
static func _garden_bank(img: Image, origin: Vector2, px: float):
	var a := Vector2i(((Vector2(224., 416.) - origin) / px).ceil())
	var b := Vector2i(((Vector2(240., 436.) - origin) / px).floor())
	for j in range(maxi(0, a.y), mini(b.y + 1, img.get_height())):
		for i in range(maxi(0, a.x), mini(b.x + 1, img.get_width())):
			var p := origin + Vector2(i, j) * px
			if p.x < 228. and p.y < 432.: continue
			if p.x < 232. and p.y < 424.: continue
			if p.y > 432. and absf(p.x - 232.) > .5: continue
			# The paved circle downhill (OSM 1148927231) shares these
			# raster cells. Retain the landing above it on stone walls.
			if p.x >= 240. and p.y <= 424.: continue
			if p.x >= 236. and p.y == 416.: continue
			if p == Vector2(232., 424.): continue  # 8 m SRT verge
			var level := FORK_Y - .40 - smoothstep(235., 244., p.x) * .7
			level -= smoothstep(428., 436., p.y) * lerpf(1.8, .35, smoothstep(230., 240., p.x))
			if p.x < 228.: level = UPPER_Y - .48  # just clear the outside of the bend
			img.set_pixel(i, j, Color(level, 0., 0.))

# The streamed terrain draws every second sample from the world grid.
# The simple fallback draws every eighth, starting at the raster origin.
# Extend the same walls to both so a saved district works on either grid.
static func garden_footing(tr, at: Vector2) -> float:
	return minf(_grid_y(tr, at, tr.px * 2., Vector2.ZERO), _grid_y(tr, at, tr.px * 8., tr.origin))

static func _grid_y(tr, at: Vector2, cell: float, origin: Vector2) -> float:
	var nw := origin + ((at - origin) / cell).floor() * cell
	var t := (at - nw) / cell
	var side := nw + (Vector2.RIGHT if t.x > t.y else Vector2.DOWN) * cell
	return tr.height(nw.x, nw.y) * (1. - maxf(t.x,t.y)) + tr.height(side.x, side.y) * absf(t.x-t.y) \
			+ tr.height(nw.x + cell, nw.y + cell) * minf(t.x,t.y)

static func _station(p: Vector2, y: float) -> Vector3:
	return Vector3(p.x, y, p.y)

# Carry one grade through the surveyed waypoints between two level ends.
static func _ramp(points: Array, via: Array, end: Vector2, y: float):
	var start: Vector3 = points.back()
	var p := Vector2(start.x, start.z)
	var length := 0.
	var distances := []
	for q: Vector2 in via:
		length += p.distance_to(q)
		distances.append(length)
		p = q
	length += p.distance_to(end)
	for i in via.size():
		points.append(_station(via[i], lerpf(start.y, y, distances[i] / length)))
	points.append(_station(end, y))

# An arc on each surveyed hairpin keeps the inner paving edge from
# folding over the returning lane. Keep the turn itself level.
static func _bend(points: Array, center: Vector2, y: float, a: float, b: float, via := []):
	for i in 9:
		var angle := deg_to_rad(lerpf(a, b, i / 8.))
		var p := center + Vector2.from_angle(angle) * 1.68
		if i == 0: _ramp(points, via, p, y)
		else: points.append(_station(p, y))

static func _profile(id: String, stations: Array, trail := false) -> Dictionary:
	var pts := PackedVector2Array()
	var h := PackedFloat32Array()
	var length := 0.
	for i in stations.size() - 1:
		var a: Vector3 = stations[i]
		var b: Vector3 = stations[i + 1]
		var span := Vector2(b.x - a.x, b.z - a.z).length()
		length += span
		var count := ceili(span / 1.05)
		for k in range(0 if i == 0 else 1, count + 1):
			var v := a.lerp(b, float(k) / count)
			pts.append(Vector2(v.x, v.z))
			h.append(v.y)
	var normals := PackedVector2Array()
	# Spread turns over two metres on the wider through paths.
	var reach := 2 if trail else 1
	for i in pts.size():
		var direction := (pts[mini(i + reach, pts.size() - 1)] - pts[maxi(0, i - reach)]).normalized()
		# Ease into the common cross-section over the last two metres.
		# A single sharp change pinches the inside edge of the ramp.
		if not trail and id != SPUR_ID:
			var d := pts[i].distance_to(FORK)
			direction = ALONG.slerp(direction, smoothstep(WALK_HW + .01, WALK_HW + 2., d))
		normals.append(Vector2(-direction.y, direction.x))
	if id == SPUR_ID:
		for i in pts.size():
			normals[i] = ALONG.slerp(normals[i], smoothstep(0., 3., pts[0].distance_to(pts[i])))
	var walk := {"id": id, "kind": "walk", "P": pts, "N": normals, "h": h, "hw": LEAP_HW if trail else WALK_HW,
		"len": length, "ds": length / (pts.size() - 1)}
	walk["park_walk" if trail else "garden_walk"] = true
	return walk

# Fit after the district overlap pass. The way out of the plaza and
# the stone walk keep their original grades. Both through legs and the
# short spur share the same level landing, including its two outer corners.
static func garden_walks(profiles: Array) -> Array:
	var approach: Dictionary
	var stone: Dictionary
	for pf in profiles:
		if pf.id == "gis_408_0": approach = pf
		if pf.id == "gis_426_0": stone = pf
	if approach.is_empty() or stone.is_empty(): return []
	# A level landing a path-width deep before the first stone riser.
	var toe := ceili(2. * WALK_HW / stone.ds)
	for k in toe:
		stone.h[k] = stone.h[toe]
		stone.fl[k] = stone.h[toe]
	var north := []
	for i in 8: north.append(_station(approach.P[i], approach.h[i]))
	# Carry the approach grade 10 cm into the plaza so the surveyed
	# entrance is on the slab even at the outer edge of the turn.
	north[0] = north[0].lerp(north[1], -.1)
	_ramp(north, [Vector2(235.2, 410.9), NORTH_BEND], FORK - ALONG * WALK_HW, FORK_Y)
	north.append(_station(FORK, FORK_Y))
	var south := [_station(FORK, FORK_Y), _station(FORK + ALONG * WALK_HW, FORK_Y)]
	_bend(south, UPPER, UPPER_Y, -142., -321.,
			[Vector2(231.53, 420.25), Vector2(230.2, 422.9), Vector2(228.2, 426.2)])
	_bend(south, LOWER, LOWER_Y, -128., 45., [Vector2(231.3, 428.56)])
	_ramp(south, [Vector2(233., 431.3)], stone.P[0], stone.h[0])
	var arm := [_station(FORK + ALONG.orthogonal() * WALK_HW, FORK_Y),
			_station(approach.P[-1] + (approach.P[-1] - FORK).normalized() * .12, FORK_Y)]
	var bends := _profile(BENDS_ID, south)
	bends.N[-1] = stone.N[0]
	return [_profile(approach.id, north), bends, _profile(SPUR_ID, arm)]

# The Church Street route is step-free all the way to Turning Point Plaza.
# Follow trail 58 where the GIS and trail lines diverge enough to put a
# passing lane outside the concrete. Keep both paving-to-timber joints.
static func _outer_leg(leg: int, tie: Vector2, y: float) -> Dictionary:
	if leg == 1:
		var hill := [_station(tie, y)]
		_ramp(hill, [Vector2(204.2,532.2), Vector2(198.7,533.2), Vector2(193.,533.4),
				Vector2(187.5,533.), Vector2(182.6,531.), Vector2(180.6,529.5), Vector2(176.64,525.12)],
				CHURCH_ENTRY, .767)
		return _profile(LEAP_UPPER, hill, true)
	var west := [PLAZA_TURN]
	_ramp(west, [Vector2(212.2,447.5), Vector2(205.,464.)], Vector2(204.6,466.5), -8.23)
	_ramp(west, [Vector2(205.25,469.3), Vector2(208.7,473.6), Vector2(211.8,477.9),
			Vector2(212.9,481.), Vector2(212.95,484.), Vector2(211.8,486.2)], Vector2(210.,488.6), -7.25)
	_ramp(west, [Vector2(208.1,490.3), Vector2(197.1,495.6), Vector2(195.2,497.3),
			Vector2(194.,499.6), Vector2(193.5,502.), Vector2(194.,506.1), Vector2(196.3,510.9),
			Vector2(197.9,512.9), Vector2(202.3,515.9), Vector2(204.8,516.45)], tie, y)
	return _profile(LEAP_WALK, west, true)

# Cut the loop out after the overlap pass. Keep the existing timber
# run-ins up to their surveyed ties at x = 208.34 and 210.58. Fit the
# through paths to the same position, normal and height at each tie.
static func leap_walks(profiles: Array) -> Array:
	var index := profiles.find_custom(func(path): return path.id == LEAP_WALK)
	if index < 0: return []
	var whole: Dictionary = profiles[index]
	var tip := 0
	for k in whole.P.size():
		if whole.P[k].x > whole.P[tip].x: tip = k
	# Stay flush with the garden walk until its outside edge clears the plaza.
	var plaza := [Vector3(243.9,-12.795,394.2), Vector3(241.35,-12.70,396.6),
			Vector3(238.8,-12.70,399.), Vector3(236.6,-12.572,401.1)]
	_ramp(plaza, [Vector2(230.6,406.8), Vector2(227.5,411.1), Vector2(224.8,415.3)],
			Vector2(PLAZA_TURN.x, PLAZA_TURN.z), PLAZA_TURN.y)
	var north := _profile("gis_410_0", plaza, true)
	# The stone paving continues from the garden crossing to the
	# flared west abutment. Meet its 4.32 m sill on the same axis.
	var approach := _profile("survivors_west", [Vector3(242.05,-12.726,389.6),
			Vector3(242.6,-12.742,391.8), Vector3(243.9,-12.751,394.2),
			Vector3(248.6,-12.834,400.3), _station(HIT - AXIS*33.5, WEST)], true)
	approach.hw = 2.16
	var out := [north, approach]
	for p in profiles:
		if p.id == "gis_5_0":
			# The north branch joins trail 28 at its edge. Turn the final
			# cross-section parallel to the trail, clear of both lanes.
			for key in ["P", "N", "h"]: p[key] = p[key].slice(0, -2)
			p.len -= 2. * p.ds
			p.N[-1] = -FALLS_EDGE
			p.N[-2] = p.N[-2].slerp(-FALLS_EDGE, .5)
			for j in 4: p.h[-1-j] = -11.57 + .012*j
			out.append(p)
		if p.id == "gis_413_0":
			# End the side path at the verge of trail 28. Its first two
			# sections intruded into the northbound passing lane.
			for key in ["P", "N", "h"]: p[key] = p[key].slice(2)
			p.len -= 2. * p.ds
			out.append(p)
		if p.id == "gis_407_0": # share the landing with the garden and the other plaza exit
			p.park_walk = true
			for i in range(8, 13): p.h[i] = -12.70
			for i in range(p.h.size() - 4, p.h.size()): p.h[i] = -12.79
	for leg in 2:
		var ramp: Array = LEAP_RAMPS[leg]
		var joint := Vector2(ramp[0].x, ramp[0].z)
		var inward := joint.direction_to(Vector2(ramp[1].x, ramp[1].z))
		var pts := PackedVector2Array([joint])
		var normals := PackedVector2Array([-inward.orthogonal()])
		var h := PackedFloat32Array([ramp[0].y])
		var k := tip
		var run := 0.
		while k >= 0 and k < whole.P.size():
			var p: Vector2 = whole.P[k]
			if p.x < joint.x - .45 or pts.size() > 1:
				run += pts[-1].distance_to(p)
				pts.append(p)
				normals.append(whole.N[k] * (1. if leg == 0 else -1.))
				h.append(whole.h[k])
				if p.x <= (208.5 if leg == 0 else 210.7): break
			k += -1 if leg == 0 else 1
		var end := pts.size() - 1
		var path := _outer_leg(leg, pts[end], h[end])
		var distance := 0.
		for i in range(1,end):
			distance += pts[i-1].distance_to(pts[i])
			h[i] = lerpf(h[0],h[end],distance/run)
		if leg == 0:
			north.N[-1] = path.N[0]
			pts.reverse()
			normals.reverse()
			h.reverse()
			path.P = path.P.slice(0, -1) + pts
			path.N = path.N.slice(0, -1) + normals
			path.h = path.h.slice(0, -1) + h
		else:
			for i in normals.size(): normals[i] = -normals[i]
			path.P = pts + path.P.slice(1)
			path.N = normals + path.N.slice(1)
			path.h = h + path.h.slice(1)
		path.len += run
		path.ds = path.len / (path.P.size() - 1)
		out.append(path)
	return out

# City 2019 aerial and the 2018 Random Connections photo walk. The
# accessible loop sweeps around the lawn. The direct path beside the
# waterfall is a staircase. Its two level ends are part of the loop.
static func lawn_walks(profiles: Array) -> Array:
	var lawn := [Vector3(323.6,-10.12,450.2), Vector3(326.7,-10.12,451.), Vector3(331.1,-10.12,450.6)]
	_ramp(lawn, [Vector2(338.2,453.2), Vector2(343.2,453.1), Vector2(348.9,451.8),
			Vector2(352.3,451.7)], Vector2(358.4,452.8), -9.56)
	_ramp(lawn, [Vector2(361.7,455.4), Vector2(363.7,458.4)], Vector2(364.6,461.7), -9.47)
	_ramp(lawn, [Vector2(364.35,465.1), Vector2(363.1,467.8), Vector2(361.35,470.2),
			Vector2(359.,472.), Vector2(356.35,473.3)], Vector2(341.,474.2), -11.12)
	_ramp(lawn, [Vector2(334.9,474.5), Vector2(330.5,474.3), Vector2(323.6,471.9)],
			Vector2(319.2,469.), -11.59)
	lawn.append(Vector3(317.1,-11.59,466.7))
	var loop := _profile("gis_404_0", lawn, true)
	# Both paths finish at the same cross-section below the stairs.
	var bank := [Vector3(309.45,-11.921,466.26)]
	_ramp(bank, [Vector2(311.7,466.)], Vector2(315.1,466.37), -11.59)
	bank.append(lawn.back())
	var low := _profile("gis_424_0", bank, true)
	low.N[-1] = low.N[-1].slerp(-loop.N[-1], .5)
	loop.N[-1] = -low.N[-1]
	# Two flights with a landing on the bend, five 14.7 cm risers each.
	var stairs := _profile("gis_423_0", [lawn.back(), Vector3(319.3,-11.59,464.6),
			Vector3(321.7,-10.855,460.7), Vector3(322.65,-10.855,458.7),
			Vector3(323.8,-10.12,454.1), lawn.front()], true)
	for p in profiles:
		match p.id:
			"gis_414_0": # hold the northern entry to the pavilion at its original height
				p.park_walk = true
				for i in 6: p.h[i] = lerpf(lawn.front().y, p.h[6], i / 6.)
				stairs.N[-1] = p.N[0]
			"gis_406_0": # Cleveland Street entrance
				p.park_walk = true
				for i in 7: p.h[i] = lerpf(-9.56, p.h[7], maxf(0., (i - 2.) / 5.))
	return [loop, low, stairs]

# The asphalt ribbon sits above terrain, but the concrete has physical
# collision at its finished grade. Taper both the ribbon and the rider.
const LAWN_ENTRIES := Rect2(300.,438.,73.,36.)
const FALLS_JOIN := Vector2(188.2,334.7)
const FALLS_EDGE := Vector2(0.96090695,0.27687150)
const PLAZA_ENTRY := Rect2(236.,386.,15.,16.)

# Trail 28 is drawn 20 cm above its ground collider. Continue the
# ground under the last few metres of the side walk so a rider turning
# onto the trail never drops from the concrete to the terrain.
static func falls_support(v: Vector3) -> Vector3:
	var p := Vector2(v.x, v.z)
	if p.distance_squared_to(FALLS_JOIN) < 36.:
		# Ease out over the four sections that approach the turn. The
		# last cross-section is aligned with the asphalt, not the path.
		var d := (p - FALLS_JOIN).dot(Vector2(-.351, -.936))
		if (p - FALLS_JOIN).dot(FALLS_EDGE.orthogonal()) < .1: d = 0.
		else: d = maxf(d, 1.)
		v.y = minf(v.y, -11.91 + .09 * d)
	return v

static func near_entry(p: Vector2) -> bool:
	return LAWN_ENTRIES.has_point(p) or PLAZA_ENTRY.has_point(p) or p.distance_squared_to(CHURCH_ENTRY) < 36.

static func entry_lift(p: Vector2, lift: float) -> float:
	if p.distance_squared_to(CHURCH_ENTRY) < 36.:
		return lerpf(.014, lift, clampf((p.distance_to(CHURCH_ENTRY) - .2) / 5.8, 0., 1.))
	if PLAZA_ENTRY.has_point(p):
		var nearest := Geometry2D.get_closest_point_to_segment(p, Vector2(242.,391.4), Vector2(243.9,394.2))
		return lerpf(.025, lift, smoothstep(1.55, 3.8, p.distance_to(nearest)))
	# The two paved ends on the lawn (424 and 406) and the side entry from trail 49.
	var distance := minf(p.distance_to(Vector2(309.45,466.26)),
			minf(p.distance_to(Vector2(331.4,448.84)), p.distance_to(Vector2(364.1,445.6))))
	return lerpf(.03, lift, smoothstep(.9, 3.1, distance))

# MB.quad splits along 0-2. In either triangle, one cross-edge is level.
# Project perpendicular to that edge to match the paving even where the
# two ends of a slab turn through different angles.
static func paving_y(p: Vector2, slab: Array) -> float:
	var q: PackedVector2Array = slab[6]
	var d := q[2] - q[0]
	var v := p - q[0]
	var across := q[1] - q[0]
	if d.cross(v) * d.cross(across) < 0.: across = q[2] - q[3]
	return lerpf(slab[2], slab[3], clampf(v.cross(across) / d.cross(across), 0., 1.))

# Scatter runs before the district is built. Use its survey index after
# the last random draw, so clearing the concrete leaves other parks alone.
static func clear_garden_walks(world, plants: Array):
	for i in range(plants.size()-1, -1, -1):
		var pos: Vector3 = plants[i].origin
		var p := Vector2(pos.x, pos.z)
		if (p.distance_squared_to(FALLS_JOIN) < 36. or PLAZA_ENTRY.has_point(p)) and world._falls_walk_near(p, .35):
			plants.remove_at(i)
			continue
		if LEAP_CORRIDOR.has_point(p) and leap_near(p, .3):
			plants.remove_at(i)
			continue
		if not Rect2(223., 400., 19., 37.).has_point(p): continue
		if p.y < NORTH_BEND.y and Geometry2D.get_closest_point_to_segment(p, GATE, NORTH_BEND).distance_to(p) > 2.4: continue
		if world._falls_walk_near(p, 0.): plants.remove_at(i)

# Use the higher end of each nearby span for crown clearance. The
# walking surface itself follows its two exact triangles (paving_y).
static func _leap_clearance(p: Vector2, margin: float) -> float:
	if not LEAP_CORRIDOR.grow(margin).has_point(p): return -INF
	var y := -INF
	for ramp: Array in LEAP_RAMPS:
		for k in ramp.size()-1:
			var a := Vector2(ramp[k].x,ramp[k].z)
			var b := Vector2(ramp[k+1].x,ramp[k+1].z)
			if Geometry2D.get_closest_point_to_segment(p,a,b).distance_to(p) < LEAP_HW + margin:
				y = maxf(y,maxf(ramp[k].y,ramp[k+1].y))
	if y >= LEAP_Y or not LEAP_AREA.grow(margin).has_point(p): return y
	if Geometry2D.is_point_in_polygon(p, LEAP_EDGE): return LEAP_Y
	for i in LEAP_EDGE.size():
		var q := Geometry2D.get_closest_point_to_segment(p, LEAP_EDGE[i], LEAP_EDGE[(i + 1) % LEAP_EDGE.size()])
		if q.distance_squared_to(p) < margin * margin: return LEAP_Y
	return y

static func leap_near(p: Vector2, margin: float) -> bool:
	return is_finite(_leap_clearance(p, margin))

# The deck stands up to 4.6 m over the bank, level with the crowns of the
# trees rooted below it. Returns the vertical stretch that lifts a crown
# LEAP_CROWN over the boards (1 = clear already), or 0 when only leaving the
# tree out keeps the rail and the river view open. `lo` = lowest leaf height
# per half-metre ring at scale 1 (world_builder.crown_lo). Uses no rng.
const LEAP_CROWN := 3.2
static func leap_crown(p: Vector2, foot: float, lo: PackedFloat32Array, s: float) -> float:
	if lo.is_empty() or not LEAP_CORRIDOR.grow(lo.size() * .5 * s).has_point(p): return 1.
	var lift := 1.
	for k in lo.size():
		var y := _leap_clearance(p, (k + 1) * .5 * s)
		if is_finite(y): lift = maxf(lift, (y + LEAP_CROWN - foot) / maxf(lo[k] * s, .1))
	return lift if lift <= 1.3 else 0.

# Ease the trail shelf down towards the river under the long spans.
# Rows start at (224,504) on the same 4 m lattice as the platform.
const RAMP_BANK := [
	[-5., -7., -9.5, -9.6, -10., -10.4, -11., -12., -14.],
	[-4.3, -5.6, -6.8, -6.7, -6.6, -6.7, -6.9, -7.3, -8.],
	[-4.1, -4.6, -4.85, -4.8, -4.7, -4.57, -4.46, -4.6, -5.1],
	[-3.9, -3.98, -3.94, -3.89, -3.9, -4., -4.18, -4.17, -4.18],
	[-3.97, -3.73, -3.65, -3.65, -3.82, -3.83, -3.96, -4., -4.],
	[-2.95, -3.64, -3.60, -3.56, -3.54, -3.66, -3.75, -3.88, -3.92]]

static func _leap_bank(img: Image, origin: Vector2, px: float):
	# At the western joints the 8 m terrain diagonal can poke through
	# the outer edge of the paving. Seat both shoulders below the walk.
	_lower_bank(img, origin, px, Vector2(216.,512.), [[-4.24,-4.09],[-4.27,-4.11]])
	_lower_bank(img, origin, px, Vector2(216.,528.), [[-2.16,-2.27],[-1.96,-2.10]])
	_lower_bank(img, origin, px, Vector2(224.,504.), RAMP_BANK)
	_lower_bank(img, origin, px, Vector2(260.,512.), LEAP_BANK)

static func _lower_bank(img: Image, origin: Vector2, px: float, start: Vector2, rows: Array):
	var extent := Vector2i(rows[0].size()-1, rows.size()-1)
	var a := Vector2i(((start - origin) / px).ceil())
	var b := Vector2i(((start + Vector2(extent)*4. - origin) / px).floor())
	for j in range(maxi(0, a.y), mini(b.y + 1, img.get_height())):
		for i in range(maxi(0, a.x), mini(b.x + 1, img.get_width())):
			var p := (origin + Vector2(i, j) * px - start) / 4.
			var c := Vector2i(p).min(extent - Vector2i.ONE)
			var t := p - Vector2(c)
			var y := lerpf(lerpf(rows[c.y][c.x], rows[c.y][c.x + 1], t.x),
					lerpf(rows[c.y + 1][c.x], rows[c.y + 1][c.x + 1], t.x), t.y)
			if y < img.get_pixel(i, j).r: img.set_pixel(i, j, Color(y, 0., 0.))

# Include the north ramp, the switch onto the riverside court and the
# flared west abutment. Keep the existing trailhead kiosk on its verge.
static func reserved(p: Vector2) -> bool:
	if p.x < 248. or p.x > 327. or p.y < 399. or p.y > 466.: return false
	if p.distance_squared_to(COURT) < 12.65*12.65: return true
	if Rect2(306., 431.5, 16., 13.5).has_point(p): return true
	if Rect2(293., 444., 15., 20.).has_point(p):
		return p.distance_squared_to(Vector2(296.3782,463.1757)) > 2.1*2.1
	var d := p - HIT
	var s := d.dot(AXIS)
	return s >= -35. and s <= 24. and absf(d.cross(AXIS)) < (5.1 if s < -19. else 4.4)

static func crossing(hit: Vector2) -> bool:
	return HIT.distance_squared_to(hit) < 1.

# The lower walk is the normal route under the balcony. A camera, saved
# position or vehicle already on the roof keeps that level, up to the
# exact polygon edge. The flat north chord belongs to the ramp.
static func on_overlook(p: Vector2, near_y: float) -> bool:
	if near_y < (LEVEL+EAST)*.5 or absf(p.x-COURT.x)>RIM: return false
	var d := p-COURT
	if d.y < -RIM*cos(PI*.05) or d.length_squared()>RIM*RIM: return false
	var apothem := RIM*cos(PI/SIDES)
	if d.length_squared()<=apothem*apothem: return true
	var phi := fposmod(d.angle(),TAU/SIDES)-PI/SIDES
	return d.length()*cos(phi)<=apothem

# Seat the edges of the sloping walks below the concrete on the 4 m
# raster and the 8 m streamed triangles. Rows follow _lower_bank, west
# to east. Only the shoulders on the land side of the river are cut.
static func _walk_banks(img: Image, origin: Vector2, px: float):
	# The long diagonals above the plaza cross the hill to the west.
	_lower_bank(img, origin, px, Vector2(232,392), [[-12.72,-12.8],[-12.61,-12.77]])
	_lower_bank(img, origin, px, Vector2(224,400), [[-11.81,-12.44,-12.55],[-12.06,-12.25,-12.43]])
	_lower_bank(img, origin, px, Vector2(224,416), [[-11.84,-11.65],[-11.27,-11.38]])
	_lower_bank(img, origin, px, Vector2(208,432), [
		[-8.6,-10.26,-10.61],[-9.69,-10.,-10.25],[-9.68,-9.9,-10.55],
		[-9.44,-9.7,-9.77],[-9.4,-9.54,-9.65],[-9.16,-9.27,-9.15]])
	_lower_bank(img, origin, px, Vector2(200,456), [
		[-8.52,-8.78,-9.36,-9.04,-9.12],
		[-8.27,-8.61,-8.83,-8.55,-8.97],
		[-8.34,-8.48,-8.64,-8.33,-8.68],
		[-7.95,-8.29,-8.18,-7.95,-8.41],
		[-8.07,-8.11,-8.15,-7.84,-7.72],
		[-7.97,-7.92,-7.92,-7.84,-7.65],
		[-7.8,-7.72,-7.73,-7.68,-7.65]])
	_lower_bank(img, origin, px, Vector2(208,484), [[-7.41,-7.53,-7.54],[-7.3,-7.38,-7.38]])
	# Stay clear of the triangles under South Church Street.
	_lower_bank(img, origin, px, Vector2(176,520), [
		[.91,.88,.46,.23,.1],[.755,.55,.52,.1,-.11],
		[.43,.29,.02,0.,-.50],[.50,.20,-.01,-.28,-.54],[.34,.23,-.03,-.27,-.48]])
	# Lawn, the stair foot and the two entrances from Cleveland Street.
	_lower_bank(img, origin, px, Vector2(320,448), [
		[-10.12,-10.16,-10.21],[-10.23,-10.2,-10.2],
		[-10.86,-10.76,-10.38],[-11.04,-11.09,-10.64]])
	_lower_bank(img, origin, px, Vector2(312,464), [
		[-11.93,-11.73,-11.65,-11.29,-11.1],[-11.93,-11.66,-11.66,-11.58,-11.55],
		[-11.945,-11.56,-11.66,-11.5,-11.57]])
	_lower_bank(img, origin, px, Vector2(320,440), [[-10.06,-10.02,-10.04],[-10.01,-10.1,-10.02]])
	_lower_bank(img, origin, px, Vector2(348,448), [
		[-9.81,-9.78,-9.59,-9.61],[-9.86,-9.74,-9.67,-9.64],[-9.79,-9.72,-9.59,-9.62]])
	_lower_bank(img, origin, px, Vector2(360,456), [[-9.62,-9.56],[-9.52,-9.51]])

# The old 30 m span ended in the trough at the foot of each bank. Grade
# the actual landing shelves on the 4 m terrain raster, including the knots
# on either side of a diagonal. Keep the channel and both shores open.
static func grade(terrain: Node) -> void:
	var image: Image = terrain.img
	if image == null: return
	var origin: Vector2 = terrain.origin
	var step: float = terrain.px
	_garden_bank(image, origin, step)
	_leap_bank(image, origin, step)
	var clear := 7. + step*sqrt(2.)
	var start := Vector2i(((Vector2(243., 390.) - origin) / step).floor())
	var end := Vector2i(((Vector2(335., 476.) - origin) / step).ceil())
	for j in range(maxi(0, start.y), mini(image.get_height(), end.y)):
		for i in range(maxi(0, start.x), mini(image.get_width(), end.x)):
			var p := origin + Vector2(i, j) * step
			# Leave every height sample that can support the 14 m water
			# ribbon alone, including the full diagonal of a raster cell.
			var channel := false
			for k in REEDY.size()-1:
				var q := Geometry2D.get_closest_point_to_segment(p,REEDY[k],REEDY[k+1])
				if q.distance_squared_to(p) <= clear*clear:
					channel = true
					break
			if channel: continue
			var d := p - HIT
			var s := d.dot(AXIS)
			var lateral := absf(d.cross(AXIS))
			var weight := smoothstep(13.2, 15.6, absf(s)) * (1. - smoothstep(6.6, 10.8, lateral))
			weight *= 1. - smoothstep(34., 42., absf(s))
			var old := image.get_pixel(i, j).r
			var y := lerpf(old, (WEST if s < 0. else EAST) - .2, weight)
			# The lower concourse is on the river side of the stone rotunda.
			# The north and east walks keep their own, higher grade.
			var edge := maxf(maxf(288. - p.x, p.x - 312.), maxf(444. - p.y, p.y - 464.))
			y = lerpf(y, EAST - .2, 1. - smoothstep(0., 5.5, edge))
			# At trail 47 a single low knot made the first city-walk
			# tread stand 22 cm proud in the passing lane.
			var turn := maxf(absf(p.x-308.)-4., absf(p.y-466.)-2.)
			y = lerpf(y, EAST - .2, 1. - smoothstep(0., 4., turn))
			# The northern sweep of the timber walk is clear of the lawn.
			var north := maxf(absf(p.x - 314.) - 6., absf(p.y - 436.) - 4.)
			y = lerpf(y, minf(y, -10.07), 1. - smoothstep(0., 3.8, north))
			if y != old: image.set_pixel(i, j, Color(y, 0., 0.))

	_walk_banks(image, origin, step)

# Only the walking surfaces and simplified guards/solids collide. The
# cables, flowers and individual stones are purely visual.
static func _piece(label: String, key: String, distance: float) -> Node3D:
	var root := Node3D.new()
	root.name = label
	for far in [false, true]:
		var item := MeshInstance3D.new()
		item.name = "Silhouette" if far else "Detail"
		item.mesh = load(PATH + key + ("_far.res" if far else ".res"))
		item.visibility_range_begin = distance if far else 0.
		item.visibility_range_begin_margin = 3. if far else 0.
		item.visibility_range_end = 365. if far else distance
		item.visibility_range_end_margin = 5. if far else 3.
		root.add_child(item)
		if far: continue
		for id in ["deck", "rails"]:
			var solid := StaticBody3D.new()
			solid.name = id
			var contact := CollisionShape3D.new()
			contact.shape = item.mesh.get_meta(id)
			solid.add_child(contact)
			root.add_child(solid)
	return root

# Preserve the standard srt_bridge_N origin and local axes for the
# camera, audio, trail queries and saved landmarks.
static func bridge(record: Array, id: String) -> Node3D:
	var span := _piece(id, "bridge", 108.)
	span.transform = record[0]
	return span

static func install(district: Node3D) -> void:
	var park := _piece("Cancer_Survivors_Park", "pavilion", 124.)
	park.position = BASE
	district.add_child(park)
	var leap := _piece("Leap_of_Faith_Overlook", "leap", 96.)
	leap.position = _station(LEAP, LEAP_Y)
	district.add_child(leap)
	district.collision_count += 4
	# Use the district's normal walk clipping and ground lookup. The same
	# records are restored from the static detail cache on a warm launch.
	for piece in [park, leap]:
		var mesh: Mesh = piece.get_node("Detail").mesh
		district.bench_segs.append_array(mesh.get_meta("walks"))
	if district.terrain.has_method("falls_bench_register"):
		district.terrain.falls_bench_register(district.bench_segs)
