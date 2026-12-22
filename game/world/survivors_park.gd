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
