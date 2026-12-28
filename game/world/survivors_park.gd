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

static func _profile(id: String, stations: Array) -> Dictionary:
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
	for i in pts.size():
		var direction := (pts[mini(i + 1, pts.size() - 1)] - pts[maxi(0, i - 1)]).normalized()
		# Ease into the common cross-section over the last two metres.
		# A single sharp change pinches the inside edge of the ramp.
		if id != SPUR_ID:
			var d := pts[i].distance_to(FORK)
			direction = ALONG.slerp(direction, smoothstep(WALK_HW + .01, WALK_HW + 2., d))
		normals.append(Vector2(-direction.y, direction.x))
	if id == SPUR_ID:
		for i in pts.size():
			normals[i] = ALONG.slerp(normals[i], smoothstep(0., 3., pts[0].distance_to(pts[i])))
	return {"id": id, "kind": "walk", "P": pts, "N": normals, "h": h, "hw": WALK_HW,
		"len": length, "ds": length / (pts.size() - 1), "garden_walk": true}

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
		if not Rect2(223., 400., 19., 37.).has_point(p): continue
		if p.y < NORTH_BEND.y and Geometry2D.get_closest_point_to_segment(p, GATE, NORTH_BEND).distance_to(p) > 2.4: continue
		if world._falls_walk_near(p, 0.): plants.remove_at(i)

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

# The old 30 m span ended in the trough at the foot of each bank. Grade
# the actual landing shelves on the 4 m terrain raster, including the knots
# on either side of a diagonal. Keep the channel and both shores open.
static func grade(terrain: Node) -> void:
	var image: Image = terrain.img
	if image == null: return
	var origin: Vector2 = terrain.origin
	var step: float = terrain.px
	_garden_bank(image, origin, step)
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
	district.collision_count += 2
	# Use the district's normal walk clipping and ground lookup. The same
	# records are restored from the static detail cache on a warm launch.
	var mesh: Mesh = park.get_node("Detail").mesh
	district.bench_segs.append_array(mesh.get_meta("walks"))
	if district.terrain.has_method("falls_bench_register"):
		district.terrain.falls_bench_register(district.bench_segs)
