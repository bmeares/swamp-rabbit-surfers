# Small KGMU traffic layer. The OSM runway, apron, hangars, windsock and edge lights are
# built by world_builder; this node adds aircraft and their schedule without owning the map.
extends Node3D

const PLANE := preload("res://assets/v2/vehicles/airplane.glb")
const STATE_TIMES := {"parked": 28.0, "taxi_out": 24.0, "line_up": 8.0,
	"takeoff": 24.0, "climb": 36.0, "away": 55.0, "approach": 39.0,
	"landing": 26.0, "taxi_in": 25.0}
const CYCLE := ["parked", "taxi_out", "line_up", "takeoff", "climb", "away", "approach", "landing", "taxi_in"]

var main: Node3D
var world: Node3D
var runway := PackedVector2Array()
var apron := Transform3D.IDENTITY
var moving: Node3D
var airliners: Array[Node3D] = []
var static_planes: Array[Node3D] = []
var runway_lights: Array[MeshInstance3D] = []
var state := "parked"
var state_clock := 0.0
var _clock := 0.0
var _night := false
var _threshold_a := Vector2.ZERO
var _threshold_b := Vector2.ZERO
var _taxi_start := Vector2.ZERO
var _taxi_end := Vector2.ZERO
var taxi_route := PackedVector2Array()
var _approach := Vector2.ZERO
var _exit := Vector2.ZERO
var fbo := Vector3.ZERO

func setup(main_node: Node3D, world_node: Node3D, world_data: Dictionary, apron_xf: Transform3D):
	main = main_node
	world = world_node
	apron = apron_xf
	var rw: Array = world_data.get("runways", []).filter(func(r): return r.get("ref", "") == "01/19")
	if rw.is_empty():
		push_warning("KGMU traffic: runway 01/19 missing")
		return
	for p in rw[0].pts:
		runway.append(Vector2(float(p[0]), float(p[1])))
	# Keep the source order of runway 01/19; the local map Z axis does not
	# directly express geographic north. Traffic departs A -> B here.
	_threshold_a = runway[0]
	_threshold_b = runway[-1]
	var ap := Vector2(apron.origin.x, apron.origin.z)
	taxi_route = _taxi_path(world_data.get("taxiways", []), ap)
	if taxi_route.size() < 2:
		push_warning("KGMU traffic: no connected taxiway to runway 01/19")
		return
	# The player planes occupy the middle of the apron; begin traffic by its
	# taxiway throat so the parked and animated aircraft cannot overlap.
	taxi_route[0] = taxi_route[0].lerp(taxi_route[1], 0.75)
	_taxi_start = taxi_route[0]
	_taxi_end = taxi_route[-1]
	_approach = _threshold_a - (_threshold_b - _threshold_a).normalized() * 540.0
	_exit = _threshold_b + (_threshold_b - _threshold_a).normalized() * 690.0
	_make_aircraft()
	_make_threshold_lights()
	_make_surface_markings()
	_mark_fbo(world_data)
	_place_moving(_at_ground(_taxi_start) + Vector3.UP * 0.4, taxi_route[1] - taxi_route[0])

func _taxi_path(lines: Array, from: Vector2) -> PackedVector2Array:
	# Original OSM taxiway vertices form the graph. Nodes within 3 m are joined
	# across way boundaries; the long legs stay on their source centerlines.
	var points := PackedVector2Array()
	var links := []
	var cells := {}
	for line in lines:
		var previous := -1
		for raw in line:
			var q := Vector2(float(raw[0]), float(raw[1]))
			var id := points.size()
			points.append(q)
			links.append([])
			var cell := Vector2i((q / 3.0).floor())
			cells.get_or_add(cell, []).append(id)
			if previous >= 0:
				var d := q.distance_to(points[previous])
				links[id].append([previous, d])
				links[previous].append([id, d])
			previous = id
	for i in points.size():
		var cell := Vector2i((points[i] / 3.0).floor())
		for dx in [-1,0,1]:
			for dz in [-1,0,1]:
				for j in cells.get(cell + Vector2i(dx,dz), []):
					if j <= i: continue
					var d := points[i].distance_to(points[j])
					if d < 3.0:
						links[i].append([j,d])
						links[j].append([i,d])
	if points.is_empty(): return PackedVector2Array()
	var start := 0
	var best_start := INF
	var goals := {}
	for i in points.size():
		var d := points[i].distance_squared_to(from)
		if d < best_start:
			best_start = d
			start = i
		for r in runway:
			if points[i].distance_squared_to(r) < 16.0:
				goals[i] = true
				break
	var frontier := AStar2D.new()
	for i in points.size(): frontier.add_point(i, points[i])
	for i in points.size():
		for edge in links[i]:
			var j: int = edge[0]
			if j > i and not frontier.are_points_connected(i,j): frontier.connect_points(i,j)
	var goal := -1
	var route := PackedInt64Array()
	var shortest := INF
	for id in goals:
		var trial: PackedInt64Array = frontier.get_id_path(start, id)
		if trial.is_empty(): continue
		var distance := 0.0
		for k in range(1, trial.size()): distance += points[trial[k-1]].distance_to(points[trial[k]])
		if distance < shortest:
			shortest = distance
			goal = id
			route = trial
	if goal < 0: return PackedVector2Array()
	var out := PackedVector2Array([from])
	for id in route:
		if out[-1].distance_to(points[id]) > 0.2: out.append(points[id])
	return out

func _taxi_sample(t: float) -> Dictionary:
	var length := 0.0
	for i in range(1, taxi_route.size()): length += taxi_route[i-1].distance_to(taxi_route[i])
	var distance := clampf(t, 0.0, 1.0) * length
	for i in range(1, taxi_route.size()):
		var a: Vector2 = taxi_route[i-1]
		var b: Vector2 = taxi_route[i]
		var span := a.distance_to(b)
		if distance <= span or i == taxi_route.size()-1:
			var q := a.lerp(b, clampf(distance / maxf(span, 0.01), 0.0, 1.0))
			var before: Vector2 = taxi_route[maxi(i-2,0)]
			var after: Vector2 = taxi_route[mini(i+1,taxi_route.size()-1)]
			return {"point": q, "heading": (after-before).normalized()}
		distance -= span
	return {"point": taxi_route[-1], "heading": (taxi_route[-1]-taxi_route[-2]).normalized()}

func _mark_fbo(world_data: Dictionary):
	var terminal: Node3D = world.find_child("kgmu_terminal_*", true, false) if world else null
	fbo = terminal.global_position - terminal.global_basis.z * 17.0 if terminal else apron.origin + Vector3(-20, 0, -10)
	fbo.y = _ground(Vector2(fbo.x, fbo.z))
	# A grounded placard at the terminal walk, with Lena's own NPC nameplate at
	# her station. Avoid billboard text floating above the apron.
	var fbo_sign := Node3D.new()
	fbo_sign.name = "FBOFlightLessons"
	fbo_sign.position = fbo - (terminal.global_basis.z * -6.0 if terminal else Vector3.ZERO)
	fbo_sign.position.y = _ground(Vector2(fbo_sign.position.x,fbo_sign.position.z))
	if terminal: fbo_sign.rotation.y = terminal.global_rotation.y
	add_child(fbo_sign)
	var fbo_wood := StandardMaterial3D.new()
	fbo_wood.albedo_color = Color("#35545A")
	var fbo_board := MeshInstance3D.new()
	fbo_board.mesh = BoxMesh.new()
	fbo_board.mesh.size = Vector3(4.5,0.82,0.16)
	fbo_board.position.y = 2.25
	fbo_board.material_override = fbo_wood
	fbo_sign.add_child(fbo_board)
	for x in [-1.9,1.9]:
		var post := MeshInstance3D.new()
		post.mesh = BoxMesh.new()
		post.mesh.size = Vector3(0.13,2.1,0.13)
		post.position = Vector3(x,1.05,0)
		post.material_override = fbo_wood
		fbo_sign.add_child(post)
	var marker := Label3D.new()
	marker.text = "KGMU  ·  FLIGHT LESSONS"
	marker.font_size = 46
	marker.pixel_size = 0.004
	marker.modulate = Color("#F5EAD2")
	marker.outline_modulate = Color("#24404A")
	marker.position = Vector3(0,2.25,-0.1)
	marker.visibility_range_end = 160.0
	fbo_sign.add_child(marker)
	var best := INF
	var nearest := Vector2.ZERO
	var tangent := Vector2.RIGHT
	for road in world_data.get("roads", []):
		if not String(road.get("name", "")).begins_with("Airport Road"):
			continue
		for i in range(1, road.pts.size()):
			var a := Vector2(road.pts[i-1][0], road.pts[i-1][1])
			var b := Vector2(road.pts[i][0], road.pts[i][1])
			var q := Geometry2D.get_closest_point_to_segment(Vector2(fbo.x,fbo.z), a, b)
			if q.distance_squared_to(Vector2(fbo.x,fbo.z)) < best:
				best = q.distance_squared_to(Vector2(fbo.x,fbo.z))
				nearest = q
				tangent = (b-a).normalized()
	if best == INF:
		return
	var toward := (Vector2(fbo.x,fbo.z)-nearest).normalized()
	var sign_at := nearest + toward * 7.0
	var sign := Node3D.new()
	sign.name = "AirportRoadFlightLessonsSign"
	sign.position = _at_ground(sign_at)
	sign.rotation.y = atan2(-tangent.x,-tangent.y)
	add_child(sign)
	var wood := StandardMaterial3D.new()
	wood.albedo_color = Color("#354F53")
	var gold := StandardMaterial3D.new()
	gold.albedo_color = Color("#D9AC62")
	for x in [-1.6,1.6]:
		var post := MeshInstance3D.new()
		post.mesh = BoxMesh.new()
		post.mesh.size = Vector3(0.15,2.9,0.15)
		post.position = Vector3(x,1.45,0)
		post.material_override = wood
		sign.add_child(post)
	var board := MeshInstance3D.new()
	board.mesh = BoxMesh.new()
	board.mesh.size = Vector3(3.8,1.25,0.15)
	board.position = Vector3(0,2.58,0)
	board.material_override = wood
	sign.add_child(board)
	var heading := Label3D.new()
	heading.text = "DOWNTOWN AIRPORT\nFLIGHT LESSONS"
	heading.font_size = 53
	heading.pixel_size = 0.004
	heading.modulate = Color("#F7E7C4")
	heading.position = Vector3(0,2.58,-0.09)
	sign.add_child(heading)
	var cap := MeshInstance3D.new()
	cap.mesh = BoxMesh.new()
	cap.mesh.size = Vector3(4.0,0.1,0.2)
	cap.position = Vector3(0,3.24,0)
	cap.material_override = gold
	sign.add_child(cap)

func _ground(p: Vector2) -> float:
	if main and main.has_method("ground"):
		return main.ground(p).y
	return 0.0

func _at_ground(p: Vector2) -> Vector3:
	return Vector3(p.x, _ground(p), p.y)

func _aircraft(name_: String) -> Node3D:
	var n := Node3D.new()
	n.name = name_
	add_child(n)
	n.add_child(PLANE.instantiate())
	return n

func _make_aircraft():
	moving = _aircraft("KGMU_Traffic")
	# The player-accessible planes already occupy the main apron. These are set
	# farther back, in front of the authored hangar row.
	var parked_spots := [Vector2(4540,-96), Vector2(4572,-96), Vector2(4604,-96), Vector2(4636,-96),
		Vector2(4415,5), Vector2(4447,5), Vector2(4479,5), Vector2(4511,5)]
	for i in parked_spots.size():
		var p: Vector2 = parked_spots[i]
		var n := _aircraft("KGMU_Ramp_%d" % i)
		n.position = _at_ground(p) + Vector3.UP * 0.25
		n.rotation.y = deg_to_rad(18.0 if i < 4 else 198.0)
		static_planes.append(n)
		# Yellow T bars and nose stop marks make each stand readable from the ramp.
		var bar := MeshInstance3D.new()
		bar.name = "TieDownMark_%d" % i
		var bm := BoxMesh.new()
		bm.size = Vector3(12.0,0.025,0.12)
		bar.mesh = bm
		bar.position = _at_ground(p) + Vector3(0,0.22,7.5 if i < 4 else -7.5)
		bar.material_override = _paint(Color("#D9B665"))
		add_child(bar)
	for i in 2:
		var a := Node3D.new()
		a.name = "GSP_Airliner_%d" % i
		add_child(a)
		_build_airliner(a)
		airliners.append(a)

func _airliner_part(parent: Node3D, mesh: Mesh, at: Vector3, paint: Color, tilt := 0.0):
	var m := MeshInstance3D.new()
	m.mesh = mesh
	m.position = at
	m.rotation.x = tilt
	var mat := StandardMaterial3D.new()
	mat.albedo_color = paint
	mat.roughness = 0.65
	m.material_override = mat
	parent.add_child(m)

func _build_airliner(a: Node3D):
	var shell := CylinderMesh.new()
	shell.top_radius = 1.35
	shell.bottom_radius = 1.35
	shell.height = 32.0
	shell.radial_segments = 10
	_airliner_part(a, shell, Vector3(0, 0, 0), Color("#E7ECEF"), PI * 0.5)
	var nose := SphereMesh.new()
	nose.radius = 1.4
	nose.height = 2.8
	_airliner_part(a, nose, Vector3(0, 0, -16.0), Color("#E7ECEF"))
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for side in [-1.0, 1.0]:
		var p := [Vector3(side*1.1,0,-5.0), Vector3(side*15.5,0,1.0), Vector3(side*15.5,0,3.8), Vector3(side*1.1,0,7.5)]
		for face in [[0,1,2],[0,2,3]]:
			for idx in face:
				st.add_vertex(p[idx])
	st.generate_normals()
	_airliner_part(a, st.commit(), Vector3.ZERO, Color("#D8E0E5"))
	var tail := BoxMesh.new()
	tail.size = Vector3(11.0,0.12,2.0)
	_airliner_part(a, tail, Vector3(0,0.4,12.6), Color("#D8E0E5"))
	var fin := BoxMesh.new()
	fin.size = Vector3(0.18,5.2,3.6)
	_airliner_part(a, fin, Vector3(0,2.6,12.0), Color("#377996"))
	for x in [-6.4,6.4]:
		var engine := CylinderMesh.new()
		engine.top_radius = 0.75
		engine.bottom_radius = 0.75
		engine.height = 4.4
		engine.radial_segments = 8
		_airliner_part(a, engine, Vector3(x,-1.5,-1.0), Color("#A8B5BF"), PI*0.5)

func _make_threshold_lights():
	# Existing edge lights line the full 01/19 runway. End bars make its active
	# approach legible from the air while staying cheap (one shared unshaded mesh).
	var mesh := SphereMesh.new()
	mesh.radius = 0.34
	mesh.height = 0.68
	mesh.radial_segments = 6
	mesh.rings = 2
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color("#B9E7B4")
	mat.emission_enabled = true
	mat.emission = mat.albedo_color
	mat.emission_energy_multiplier = 3.0
	mesh.material = mat
	var axis := (_threshold_b - _threshold_a).normalized()
	var lateral := axis.orthogonal()
	for end in [_threshold_a, _threshold_b]:
		for side in [-1.0, 1.0]:
			for step in 3:
				var p: Vector2 = end + lateral * side * (4.0 + step * 5.0)
				var light := MeshInstance3D.new()
				light.name = "01_19_threshold_light"
				light.mesh = mesh
				light.position = _at_ground(p) + Vector3.UP * 0.45
				light.visible = false
				add_child(light)
				runway_lights.append(light)

func _paint(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = 0.86
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	return m

func _strip(name_: String, at: Vector2, length: float, width: float, angle: float, paint: Material):
	var n := MeshInstance3D.new()
	n.name = "%s_%d" % [name_, get_child_count()]
	var mesh := BoxMesh.new()
	mesh.size = Vector3(width, 0.025, length)
	n.mesh = mesh
	n.position = _at_ground(at) + Vector3.UP * 0.23
	n.rotation.y = angle
	n.material_override = paint
	add_child(n)

func _make_surface_markings():
	var white := _paint(Color("#EAECE6"))
	var yellow := _paint(Color("#D8AE4B"))
	var red := _paint(Color("#D45C4D"))
	var axis := (_threshold_b-_threshold_a).normalized()
	var side := axis.orthogonal()
	var yaw := atan2(-axis.x,-axis.y)
	var length := _threshold_a.distance_to(_threshold_b)
	for i in int(length / 45.0):
		var q := _threshold_a + axis * (48.0 + i * 45.0)
		if q.distance_to(_threshold_a) > length - 55.0: break
		_strip("RunwayCentreline",q,24.0,0.9,yaw,white)
	for at in [_threshold_a,_threshold_b]:
		var inward := axis if at == _threshold_a else -axis
		for s in [-1.0,1.0]:
			for k in 4:
				_strip("ThresholdBar",at + inward * 18.0 + side * s * (3.0+k*2.7),11.0,1.7,yaw,white)
			_strip("RunwayAimingPoint",at + inward * 155.0 + side * s * 8.0,45.0,5.0,yaw,white)
		# Surface numbers face arriving pilots, lying flat on the runway.
		var number := Label3D.new()
		number.name = "RunwayNumber_%d" % get_child_count()
		number.text = "01" if at == _threshold_a else "19"
		number.font_size = 150
		number.pixel_size = 0.08
		number.modulate = Color("#F1F2EC")
		number.no_depth_test = false
		number.position = _at_ground(at + inward * 46.0) + Vector3.UP * 0.28
		number.rotation = Vector3(-PI/2.0,yaw + (0.0 if at == _threshold_a else PI),0)
		add_child(number)
		for k in 4:
			var lamp := MeshInstance3D.new()
			lamp.name = "PAPI_%d" % get_child_count()
			var box := BoxMesh.new()
			box.size = Vector3(0.9,0.34,0.5)
			lamp.mesh = box
			lamp.position = _at_ground(at + inward * 90.0 + side * (19.0 + 2.1*k)) + Vector3.UP * 0.4
			lamp.material_override = red if k < 2 else white
			add_child(lamp)
	# Continuous apron taxiline follows the OSM connected route, not a shortcut over grass.
	for i in range(1,taxi_route.size()):
		var a: Vector2 = taxi_route[i-1]
		var b: Vector2 = taxi_route[i]
		var d := b-a
		if d.length() < 0.2: continue
		_strip("TaxiCentreline",(a+b)*0.5,d.length(),0.14,atan2(-d.x,-d.y),yellow)

func _place_moving(pos: Vector3, direction: Vector2, bank := 0.0):
	if moving == null:
		return
	moving.position = pos
	if direction.length_squared() > 0.01:
		moving.rotation.y = atan2(-direction.x, -direction.y)
	moving.rotation.z = bank

func _lerp_ground(a: Vector2, b: Vector2, t: float) -> Vector3:
	return _at_ground(a.lerp(b, t)) + Vector3.UP * 0.4

func _trajectory(phase: String, t: float) -> Dictionary:
	var dir := (_threshold_b - _threshold_a).normalized()
	var p := Vector3.ZERO
	var heading := dir
	var bank := 0.0
	match phase:
		"parked":
			p = _lerp_ground(_taxi_start, _taxi_start, 0.0)
			heading = _taxi_sample(0.0).heading
		"taxi_out":
			var taxi := _taxi_sample(smoothstep(0.0, 1.0, t))
			p = _at_ground(taxi.point) + Vector3.UP * 0.4
			heading = taxi.heading
		"line_up":
			p = _lerp_ground(_taxi_end, _taxi_end, 0.0)
			heading = _taxi_sample(1.0).heading.lerp(dir, smoothstep(0.0,1.0,t)).normalized()
		"takeoff":
			var xz := _taxi_end.lerp(_threshold_b, t)
			p = _at_ground(xz) + Vector3.UP * (0.4 + pow(maxf(0.0, t - 0.38) / 0.62, 1.5) * 85.0)
		"climb":
			var xz := _threshold_b.lerp(_exit, t)
			p = _at_ground(xz) + Vector3.UP * lerpf(85.0, 420.0, t)
			bank = sin(t * PI) * 0.08
		"away":
			p = Vector3(_exit.x, _ground(_exit) + 420.0, _exit.y)
		"approach":
			var xz := _approach.lerp(_threshold_a, t)
			p = _at_ground(xz) + Vector3.UP * lerpf(195.0, 22.0, t)
		"landing":
			var xz := _threshold_a.lerp(_taxi_end, t)
			p = _at_ground(xz) + Vector3.UP * (22.0 * pow(1.0 - t, 4.0) + 0.4)
		"taxi_in":
			var taxi := _taxi_sample(1.0-smoothstep(0.0, 1.0, t))
			p = _at_ground(taxi.point) + Vector3.UP * 0.4
			heading = dir.lerp(-taxi.heading, smoothstep(0.0,0.2,t)).normalized()
	return {"position": p, "heading": heading, "bank": bank}

func _process(dt: float):
	if moving == null:
		return
	_clock += dt
	state_clock += dt
	var duration: float = STATE_TIMES[state]
	if state_clock >= duration:
		state_clock -= duration
		state = CYCLE[(CYCLE.find(state) + 1) % CYCLE.size()]
	var t := clampf(state_clock / float(STATE_TIMES[state]), 0.0, 1.0)
	var pose := _trajectory(state, t)
	_place_moving(pose.position, pose.heading, pose.bank)
	moving.visible = state != "away"
	for i in airliners.size():
		var a := airliners[i]
		var q := fposmod(_clock * (0.0035 + i * 0.0008) + float(i) * 0.52, 1.0)
		a.position = Vector3(3700.0 + q * 4500.0, 900.0 - q * 160.0 + i * 110.0, -4200.0 + q * 3200.0)
		a.rotation.y = deg_to_rad(-54.0)
	var nt := 0.0
	if main and main.get("env"):
		nt = float(main.env.night)
	set_night(nt)

func set_night(nt: float):
	var night_now := nt > 0.32
	if night_now != _night:
		_night = night_now
		for l in runway_lights:
			l.visible = _night
