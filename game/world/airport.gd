# Small KGMU traffic layer. The OSM runway, apron, hangars, windsock and edge lights are
# built by world_builder; this node adds aircraft and their schedule without owning the map.
extends Node3D

const TOWER = preload("res://world/tower_drive.gd")
const QUIET = preload("res://world/quiet.gd")
const Canopy = preload("res://world/canopy.gd")
const MAPLE = preload("res://assets/v2/foliage/canopy/red_maple_limbed_medium_lod1.glb")
const FORECOURT = preload("res://world/market/tower_ground.res")
const BORDERS = preload("res://world/market/tower_border.res")
const PLANE := preload("res://assets/v2/vehicles/airplane.glb")
const CONTENT := preload("res://content/content.gd")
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
var _runway_m := 0.0
var _taxi_join_m := 0.0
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
	_runway_m = _runway_length()
	_taxi_join_m = _runway_nearest_m(_taxi_end)
	_approach = _threshold_a - (_threshold_b - _threshold_a).normalized() * 540.0
	_exit = _threshold_b + (_threshold_b - _threshold_a).normalized() * 690.0
	_make_aircraft()
	_make_threshold_lights()
	_make_surface_markings()
	_mark_fbo(world_data)
	_dress_fbo_and_hangars()
	_make_ground_service()
	_make_perimeter(world_data)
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
	fbo_sign.position = fbo + (terminal.global_basis * Vector3(5.6,0.,6.) if terminal else Vector3.ZERO)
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
	marker.font = preload("res://ui/ui_fonts.gd").bold()
	marker.font_size = 46
	marker.pixel_size = 0.004
	marker.modulate = Color("#F5EAD2")
	marker.outline_modulate = Color("#24404A")
	marker.position = Vector3(0,2.25,-0.1)
	marker.rotation.y = PI  # the terminal walk approaches the sign from local -Z
	marker.visibility_range_end = 160.0
	fbo_sign.add_child(marker)
	var sign_focus:=TOWER.world(Vector2(-30.8,-22.1)) if terminal else Vector2(fbo.x,fbo.z)
	var best := INF
	var nearest := Vector2.ZERO
	var tangent := Vector2.RIGHT
	for road in world_data.get("roads", []):
		if not String(road.get("name", "")).begins_with("Tower Drive" if terminal else "Airport Road"):
			continue
		for i in range(1, road.pts.size()):
			var a := Vector2(road.pts[i-1][0], road.pts[i-1][1])
			var b := Vector2(road.pts[i][0], road.pts[i][1])
			var q := Geometry2D.get_closest_point_to_segment(sign_focus, a, b)
			if q.distance_squared_to(sign_focus) < best:
				best = q.distance_squared_to(sign_focus)
				nearest = q
				tangent = (b-a).normalized()
	if best == INF:
		return
	var toward := (Vector2(fbo.x,fbo.z)-nearest).normalized()
	var sign_at := TOWER.world(Vector2(-31.65,-14.71)) if terminal else nearest + toward * 7.0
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
	heading.font=preload("res://ui/ui_fonts.gd").bold()
	heading.font_size = 53
	heading.pixel_size = 0.0063
	heading.modulate = Color("#F7E7C4")
	heading.position = Vector3(0,2.58,-0.09)
	heading.rotation.y = PI  # Label3D faces +Z; the Airport Road approach sees -Z.
	sign.add_child(heading)
	var heading_back := heading.duplicate() as Label3D
	heading_back.name = "AirportRoadSignReverse"
	heading_back.position.z = 0.09
	heading_back.rotation.y = 0.0
	sign.add_child(heading_back)
	var cap := MeshInstance3D.new()
	cap.mesh = BoxMesh.new()
	cap.mesh.size = Vector3(4.0,0.1,0.2)
	cap.position = Vector3(0,3.24,0)
	cap.material_override = gold
	sign.add_child(cap)

func _dress_fbo_and_hangars():
	# The authored buildings carry their own cladding and glass. These readable
	# front signs and bay numbers identify the operating FBO at walking distance.
	if world == null: return
	var terminal: Node3D = world.find_child("kgmu_terminal_*",true,false)
	if terminal:
		for item in [[FORECOURT,"TowerRamp",490.],[BORDERS,"TowerBorders",130.]]:
			var part:=MeshInstance3D.new()
			part.name=item[1]
			part.mesh=item[0]
			part.transform=terminal.global_transform
			part.visibility_range_end=item[2]
			if item[0]==FORECOURT: part.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(part)
		var board := BoxMesh.new()
		board.size = Vector3(9.8,0.9,0.12)
		_airliner_part(terminal,board,Vector3(0,4.35,-9.12),Color("#284E5B"))
		var title := Label3D.new()
		title.name = "KGMU_FBO_Name"
		title.text = "GREENVILLE DOWNTOWN AIRPORT"
		title.font = preload("res://ui/ui_fonts.gd").bold()
		title.font_size = 57
		title.pixel_size = 0.008
		title.modulate = Color("#FFF1D3")
		title.position = Vector3(0,4.36,-9.20)
		title.rotation.y = PI
		terminal.add_child(title)
		var lower := Label3D.new()
		lower.name = "KGMU_FBO_Lessons"
		lower.text = "FBO  ·  FLIGHT LESSONS"
		lower.font = preload("res://ui/ui_fonts.gd").bold()
		lower.font_size = 48
		lower.pixel_size = 0.0055
		lower.modulate = Color("#245566")
		lower.position = Vector3(0,3.48,-9.22)
		lower.rotation.y = PI
		terminal.add_child(lower)
	var hangars := world.find_children("kgmu_hangar_*","Node3D",true,false)
	for i in hangars.size():
		var h: Node3D = hangars[i]
		var large := h.name.begins_with("kgmu_hangar_large")
		var front := -18.24 if large else -11.18
		var height := 8.17 if large else 6.29
		var panel := BoxMesh.new()
		panel.size = Vector3(9.2,0.86,0.11)
		_airliner_part(h,panel,Vector3(0,height,front),Color("#10223b"))
		var number := Label3D.new()
		number.name = "KGMU_HangarNumber_%02d" % (i+1)
		number.text = "HANGAR  %02d" % (i+1)
		number.font = preload("res://ui/ui_fonts.gd").bold()
		number.font_size = 56
		number.pixel_size = 0.0085
		number.modulate = Color("#FFF4DC")
		number.position = Vector3(0,height,front-0.075)
		number.rotation.y = PI
		h.add_child(number)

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
	var placed: Array[Vector2] = []
	for i in parked_spots.size():
		var p: Vector2 = _clear_stand(parked_spots[i], placed)
		placed.append(p)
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

# Keep a parked stand clear of the taxi route the moving aircraft drives (centre to centre >= STAND_CLEAR from every
# route leg), of the two player stands on the apron and of the stands already placed (>= STAND_GAP): push it away
# from the nearest obstruction until it fits. Aircraft are 11 m wide x 8.3 m long.
const STAND_CLEAR := 15.0
const STAND_GAP := 16.0
func _clear_stand(p: Vector2, placed: Array[Vector2]) -> Vector2:
	var obstacles := PackedVector2Array([Vector2(apron.origin.x, apron.origin.z), Vector2(apron.origin.x + 16.0, apron.origin.z)])
	for _i in 40:
		var push := Vector2.ZERO
		for j in range(1, taxi_route.size()):
			var cp := Geometry2D.get_closest_point_to_segment(p, taxi_route[j-1], taxi_route[j])
			var d := p.distance_to(cp)
			if d < STAND_CLEAR:
				push += (p - cp).normalized() * (STAND_CLEAR - d + 0.5) if d > 0.01 else Vector2(0, -1) * STAND_CLEAR
		for q in obstacles:
			if p.distance_to(q) < STAND_GAP:
				push += (p - q).normalized() * (STAND_GAP - p.distance_to(q) + 0.5)
		for q in placed:
			if p.distance_to(q) < STAND_GAP:
				push += (p - q).normalized() * (STAND_GAP - p.distance_to(q) + 0.5)
		if push == Vector2.ZERO:
			break
		p += push
	return p

func _make_ground_service():
	# The service row sits beside the tie-downs, so its cab, glass and hose are
	# legible from pedestrian height instead of reading as an anonymous box.
	var truck := Node3D.new()
	truck.name = "KGMU_FuelTruck"
	truck.position = _at_ground(Vector2(4594,-70))
	add_child(truck)
	var cab := BoxMesh.new()
	cab.size = Vector3(2.6,1.95,2.4)
	_airliner_part(truck,cab,Vector3(0,1.4,-2.4),Color("#2D6673"))
	var glass := BoxMesh.new()
	glass.size = Vector3(2.25,0.83,0.035)
	_airliner_part(truck,glass,Vector3(0,1.85,-3.625),Color("#9BC7D2"))
	var grill := BoxMesh.new()
	grill.size = Vector3(1.35,0.48,0.045)
	_airliner_part(truck,grill,Vector3(0,0.94,-3.65),Color("#BEC5BE"))
	for x in [-0.98,0.98]:
		var lamp := SphereMesh.new()
		lamp.radius = 0.16
		lamp.height = 0.32
		_airliner_part(truck,lamp,Vector3(x,0.98,-3.68),Color("#FBE7A1"))
		var window := BoxMesh.new()
		window.size = Vector3(0.04,0.75,1.25)
		_airliner_part(truck,window,Vector3(x*1.33,1.85,-2.35),Color("#98C5D1"))
	var chassis := BoxMesh.new()
	chassis.size = Vector3(2.5,0.4,7.2)
	_airliner_part(truck,chassis,Vector3(0,0.7,0.5),Color("#38484D"))
	var tank := CylinderMesh.new()
	tank.top_radius = 1.0
	tank.bottom_radius = 1.0
	tank.height = 4.3
	tank.radial_segments = 10
	_airliner_part(truck,tank,Vector3(0,1.9,1.1),Color("#ECEAD9"),PI*0.5)
	for z in [-0.6,2.8]:
		var strap := BoxMesh.new()
		strap.size = Vector3(2.1,0.15,0.13)
		_airliner_part(truck,strap,Vector3(0,2.6,z),Color("#2D6673"))
	var tire := CylinderMesh.new()
	tire.top_radius = 0.55
	tire.bottom_radius = 0.55
	tire.height = 0.28
	for x in [-1.35,1.35]:
		for z in [-2.35,1.9]:
			var wheel := MeshInstance3D.new()
			wheel.mesh = tire
			wheel.position = Vector3(x,0.58,z)
			wheel.rotation.z = PI*0.5
			wheel.material_override = _paint(Color("#22292B"))
			truck.add_child(wheel)
	var label := Label3D.new()
	label.text = "KGMU  FUEL"
	label.font_size = 48
	label.pixel_size = 0.005
	label.modulate = Color("#153C48")
	label.position = Vector3(0,2.13,1.1)
	truck.add_child(label)
	var hose := BoxMesh.new()
	hose.size = Vector3(0.11,0.8,0.11)
	_airliner_part(truck,hose,Vector3(1.15,1.45,1.9),Color("#22272A"))
	var tug := Node3D.new()
	tug.name = "KGMU_RampTug"
	tug.position = _at_ground(Vector2(4558,-67))
	add_child(tug)
	var tug_base := BoxMesh.new()
	tug_base.size = Vector3(2.2,0.72,3.1)
	_airliner_part(tug,tug_base,Vector3(0,0.72,0),Color("#D6A343"))
	var tug_hood := BoxMesh.new()
	tug_hood.size = Vector3(2.0,0.6,1.3)
	_airliner_part(tug,tug_hood,Vector3(0,1.25,-0.75),Color("#E3B450"))
	var seat := BoxMesh.new()
	seat.size = Vector3(1.3,0.25,0.45)
	_airliner_part(tug,seat,Vector3(0,1.25,0.8),Color("#304246"))
	for x in [-1.15,1.15]:
		for z in [-1.0,1.0]:
			var tw := CylinderMesh.new()
			tw.top_radius = 0.37
			tw.bottom_radius = 0.37
			tw.height = 0.19
			tw.radial_segments = 10
			_airliner_part(tug,tw,Vector3(x,0.38,z),Color("#252B2D"))
			tug.get_child(tug.get_child_count()-1).rotation.z = PI*0.5
	var towbar := BoxMesh.new()
	towbar.size = Vector3(0.15,0.15,3.5)
	_airliner_part(tug,towbar,Vector3(0,0.52,-3.25),Color("#D9A94E"))
	for i in 4:
		var crew := Node3D.new()
		crew.name = "KGMU_RampCrew_%d" % i
		crew.position = _at_ground([Vector2(4550,-71),Vector2(4590,-63),Vector2(4632,-67),Vector2(4524,-82)][i])
		crew.rotation.y = float(i)*1.7
		add_child(crew)
		var body: Node3D = CONTENT.npc_body(preload("res://crowd/crowd.gd").pick_look({"id":"kgmu_ramp_%d" % i,"body_type":"average" if i%2 == 0 else "athletic","sex":"male" if i%2 == 0 else "female","age_band":"adult","outfit_style":"work","outfit":"airport_ground_crew"}))
		crew.add_child(body)
		if body.has_meta("lod1"):
			crew.add_child(body.get_meta("lod1"))
	var fence_mat := _paint(Color("#86979B"))
	for i in 12:
		var x := 4518.0 + i * 12.0
		var post := MeshInstance3D.new()
		post.name = "RampFencePost_%d" % i
		var shape := BoxMesh.new()
		shape.size = Vector3(0.11,2.25,0.11)
		post.mesh = shape
		post.position = _at_ground(Vector2(x,-128)) + Vector3.UP*1.12
		post.material_override = fence_mat
		add_child(post)
		if i > 0:
			for y in [0.9,1.95]:
				var rail := MeshInstance3D.new()
				rail.name = "RampFenceRail_%d" % i
				var bar := BoxMesh.new()
				bar.size = Vector3(12.0,0.06,0.06)
				rail.mesh = bar
				rail.position = _at_ground(Vector2(x-6.0,-128)) + Vector3.UP*y
				rail.material_override = fence_mat
				add_child(rail)

# Leave the runway crossings, ramp and every taxiway clear on both
# sides. The traffic spline alone only covers the active takeoff route.
func _airside_clear(p:Vector2, taxiways:Array, clearance:float) -> bool:
	for line:PackedVector2Array in taxiways:
		for j in range(1,line.size()):
			var closest:=Geometry2D.get_closest_point_to_segment(p,line[j-1],line[j])
			if closest.distance_squared_to(p)<clearance*clearance: return false
	return true

func _make_perimeter(world_data:Dictionary):
	var paths:=[]
	for taxi in world_data.get("taxiways",[])+TOWER.links():
		var path:=PackedVector2Array()
		for raw in taxi: path.append(Vector2(raw[0],raw[1]))
		paths.append(path)
	for entry in world_data.get("runways",[]):
		if entry.get("ref","")=="01/19": continue
		var path:=PackedVector2Array()
		for raw in entry.pts: path.append(Vector2(raw[0],raw[1]))
		paths.append(path)
	# An airport perimeter and tree line give the 01/19 approaches a real edge.
	# MultiMeshes keep these long runs to four draw calls rather than hundreds.
	var posts := MultiMesh.new()
	posts.transform_format = MultiMesh.TRANSFORM_3D
	var post_mesh := BoxMesh.new()
	post_mesh.size = Vector3(0.12,2.1,0.12)
	post_mesh.material = _paint(Color("#839399"))
	posts.mesh = post_mesh
	var rails := MultiMesh.new()
	rails.transform_format = MultiMesh.TRANSFORM_3D
	var rail_mesh := BoxMesh.new()
	rail_mesh.size = Vector3(0.08,0.08,24.0)
	rail_mesh.material = _paint(Color("#9BA8A9"))
	rails.mesh = rail_mesh
	# Use the same seasonal maples as the neighborhoods, including their
	# branching trunks. The second distance model fits this entire tree line
	# in a single instanced draw.
	var crowns:=MultiMesh.new()
	crowns.transform_format=MultiMesh.TRANSFORM_3D
	var canopy:=MAPLE.instantiate()
	var pieces:=canopy.find_children("*","MeshInstance3D",true,false)
	if canopy is MeshInstance3D: pieces.push_front(canopy)
	crowns.mesh=pieces[0].mesh
	var natural_height:=maxf(crowns.mesh.get_aabb().size.y,1.)
	canopy.free()
	var fence_count := int(_runway_m/24.0)*2
	posts.instance_count = fence_count
	rails.instance_count = fence_count*2
	var tree_count: int = maxi(0,int((_runway_m-350.0)/38.0))*2
	crowns.instance_count = tree_count
	var post_i := 0
	var rail_i := 0
	for j in int(_runway_m/24.0):
		var m := j*24.0+12.0
		var tangent := (_runway_at(m+2.0)-_runway_at(m-2.0)).normalized()
		var lateral := tangent.orthogonal()
		var rot := Basis(Vector3.UP,atan2(-tangent.x,-tangent.y))
		for side in [-1.0,1.0]:
			var q: Vector2 = _runway_at(m)+lateral*side*85.0
			if TOWER.reserved(q) or not _airside_clear(q,paths,25.): continue
			var at := _at_ground(q)
			posts.set_instance_transform(post_i,Transform3D(rot,at+Vector3.UP*1.05))
			post_i += 1
			for height in [0.85,1.8]:
				rails.set_instance_transform(rail_i,Transform3D(rot,at+Vector3.UP*height))
				rail_i += 1
	var tree_i := 0
	for j in int((_runway_m-350.0)/38.0):
		var m := 175.0+j*38.0
		var tangent := (_runway_at(m+2.0)-_runway_at(m-2.0)).normalized()
		var lateral := tangent.orthogonal()
		for side in [-1.0,1.0]:
			var q: Vector2 = _runway_at(m+float((j*17)%13)-6.0)+lateral*side*(153.0+float((j*7)%5)*5.0)
			if TOWER.reserved(q) or q.distance_squared_to(Vector2(apron.origin.x,apron.origin.z))<48.*48.: continue
			if not _airside_clear(q,paths,18.): continue
			var at := _at_ground(q)
			var span:=(6.3+float((j*11)%7)*.57)/natural_height
			var branch:=Basis(Vector3.UP,2.39*j+side).scaled(Vector3.ONE*span)
			crowns.set_instance_transform(tree_i,Transform3D(branch,at))
			tree_i+=1
	crowns.visible_instance_count=tree_i
	posts.visible_instance_count=post_i
	rails.visible_instance_count=rail_i
	for item in [["KGMU_PerimeterPosts",posts],["KGMU_PerimeterRails",rails],["KGMU_TreeCrowns",crowns]]:
		var n := MultiMeshInstance3D.new()
		n.name = item[0]
		n.multimesh = item[1]
		if item[1]==crowns:
			n.material_override=Canopy.material(MAPLE.resource_path,Canopy.season)
		add_child(n)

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

func _strip(name_: String, at: Vector2, length: float, width: float, angle: float, paint: Material, lift := 0.23):
	var n := MeshInstance3D.new()
	n.name = "%s_%d" % [name_, get_child_count()]
	var mesh := BoxMesh.new()
	mesh.size = Vector3(width, 0.025, length)
	n.mesh = mesh
	n.position = _at_ground(at) + Vector3.UP * lift
	n.rotation.y = angle
	n.material_override = paint
	add_child(n)

func _runway_ribbon(name_: String, lateral_m: float, width_m: float, paint: Material, lift: float):
	# Draped 8 m quads share vertices along the source polyline. Long flat box
	# strips stepped above the sloped south 01 end and hid its painted number.
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in ceili(_runway_m/8.0):
		var m0 := float(i)*8.0
		var m1 := minf(_runway_m,float(i+1)*8.0)
		var quad := []
		for m in [m0,m1]:
			var q := _runway_at(m)
			var tangent := (_runway_at(minf(m+0.5,_runway_m))-_runway_at(maxf(m-0.5,0.0))).normalized()
			var side := tangent.orthogonal()
			for edge in [-1.0,1.0]:
				var pt: Vector2 = q+side*(lateral_m+edge*width_m*0.5)
				quad.append(_at_ground(pt)+Vector3.UP*lift)
		for k in [0,1,2,1,3,2]: st.add_vertex(quad[k])
	st.generate_normals()
	var mesh := MeshInstance3D.new()
	mesh.name = name_
	mesh.mesh = st.commit()
	mesh.material_override = paint
	add_child(mesh)

func _paint_runway_ref(at: Vector2, inward: Vector2, side: Vector2, ref: String, white: Material):
	var yaw := atan2(-inward.x,-inward.y)
	for digit_index in 2:
		var digit := ref[digit_index]
		# World side is screen-left from each threshold approach.
		var x := 2.65 if digit_index == 0 else -2.65
		var center := at+inward*46.0+side*x
		var strokes := []
		match digit:
			"0": strokes = [[-1.15,0.0,8.0,0.68],[1.15,0.0,8.0,0.68],[0.0,-4.0,0.68,3.0],[0.0,4.0,0.68,3.0]]
			"1": strokes = [[0.0,0.0,8.0,0.9],[-0.55,3.65,0.68,1.6],[0.0,-4.0,0.68,2.7]]
			"9": strokes = [[-1.15,2.0,4.0,0.68],[1.15,0.0,8.0,0.68],[0.0,4.0,0.68,3.0],[0.0,0.2,0.68,3.0],[0.0,-4.0,0.68,3.0]]
		for stroke in strokes:
			_strip("PaintedRunwayNumber_%s" % ref,center+side*stroke[0]+inward*stroke[1],stroke[2],stroke[3],yaw,white,0.34)

func _make_surface_markings():
	var white := _paint(Color("#EAECE6"))
	var yellow := _paint(Color("#D8AE4B"))
	var red := _paint(Color("#D45C4D"))
	var runway_paint := _paint(Color("#4D555B"))
	var taxi_paint := _paint(Color("#414A50"))
	var axis := (_threshold_b-_threshold_a).normalized()
	var side := axis.orthogonal()
	var yaw := atan2(-axis.x,-axis.y)
	# A single draped surface per material keeps 01/19 grey and avoids a step
	# between the long OSM source segments at the sloped south threshold.
	_runway_ribbon("RunwayAsphaltSurface",0.0,30.0,runway_paint,0.19)
	_runway_ribbon("RunwayEdgeLeftSurface",-14.2,0.25,white,0.25)
	_runway_ribbon("RunwayEdgeRightSurface",14.2,0.25,white,0.25)
	# Standalone airport scenes have no terrain tile pass. The full map
	# draws graded taxiways once for all traffic, including the active lane.
	if not world or not world.has_method("_ribbons"):
		for i in range(1,taxi_route.size()):
			var a: Vector2 = taxi_route[i-1]
			var b: Vector2 = taxi_route[i]
			if a.distance_to(b) < 0.3: continue
			var angle := atan2(-(b-a).x,-(b-a).y)
			_strip("TaxiwayA",(a+b)*0.5,a.distance_to(b)+0.3,12.0,angle,taxi_paint,0.20)
			_strip("TaxiwayACentre",(a+b)*0.5,a.distance_to(b)+0.2,0.18,angle,yellow,0.24)
	for i in int(_runway_m / 45.0):
		var m := 48.0 + i * 45.0
		if m > _runway_m-55.0: break
		var q := _runway_at(m)
		var d := (_runway_at(m+2.0)-_runway_at(m-2.0)).normalized()
		_strip("RunwayCentreline",q,24.0,0.9,atan2(-d.x,-d.y),white)
	for at in [_threshold_a,_threshold_b]:
		var inward := axis if at == _threshold_a else -axis
		for s in [-1.0,1.0]:
			for k in 4:
				_strip("ThresholdBar",at + inward * 18.0 + side * s * (3.0+k*2.7),11.0,1.7,yaw,white)
			_strip("RunwayAimingPoint",at + inward * 155.0 + side * s * 8.0,45.0,5.0,yaw,white)
			for mark in [235.0,325.0,415.0]:
				for lateral in [6.0,10.0]:
					_strip("TouchdownZone",at + inward * mark + side * s * lateral,16.0,1.4,yaw,white)
		# Source points run north/19 -> south/01. Paint each numeral from short
		# terrain-following strokes; the text node stays hidden as a map/guard tag.
		var number := Label3D.new()
		number.name = "RunwayNumber_%d" % get_child_count()
		number.text = "19" if at == _threshold_a else "01"
		number.set_meta("painted_ref","19" if at == _threshold_a else "01")
		number.visible = false
		number.font_size = 150
		number.pixel_size = 0.08
		number.modulate = Color("#F1F2EC")
		number.no_depth_test = false
		number.position = _at_ground(at + inward * 46.0) + Vector3.UP * 0.28
		var right: Vector2 = side if at == _threshold_a else -side
		number.basis = Basis(Vector3(right.x,0,right.y),Vector3(inward.x,0,inward.y),Vector3.UP)
		add_child(number)
		_paint_runway_ref(at,inward,right,number.text,white)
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
	# FAA-style hold-short pair on the connected taxi route, with the mandatory
	# runway sign beside it. Keep the bars back from the runway intersection.
	var hold: Dictionary = _taxi_sample(0.91)
	var hold_q: Vector2 = hold.point
	var hold_dir: Vector2 = hold.heading
	var hold_angle := atan2(-hold_dir.x,-hold_dir.y)
	for offset in [-1.4,-0.7,0.7,1.4]:
		_strip("TaxiHoldShort",hold_q+hold_dir*offset,0.16,10.2,hold_angle,yellow,0.26)
	var hold_sign := Node3D.new()
	hold_sign.name = "KGMU_HoldShortSign_01_19"
	hold_sign.position = _at_ground(hold_q+hold_dir.orthogonal()*8.0)
	hold_sign.rotation.y = hold_angle
	add_child(hold_sign)
	var sign_board := BoxMesh.new()
	sign_board.size = Vector3(2.7,0.75,0.16)
	_airliner_part(hold_sign,sign_board,Vector3(0,0.85,0),Color("#A53335"))
	var sign_label := Label3D.new()
	sign_label.text = "01 – 19"
	sign_label.font_size = 60
	sign_label.pixel_size = 0.005
	sign_label.modulate = Color("#FFF5E6")
	sign_label.position = Vector3(0,0.86,-0.09)
	hold_sign.add_child(sign_label)

func _place_moving(pos: Vector3, direction: Vector2, bank := 0.0):
	if moving == null:
		return
	moving.position = pos
	if direction.length_squared() > 0.01:
		moving.rotation.y = atan2(-direction.x, -direction.y)
	moving.rotation.z = bank

func _lerp_ground(a: Vector2, b: Vector2, t: float) -> Vector3:
	return _at_ground(a.lerp(b, t)) + Vector3.UP * 0.4

func _runway_length() -> float:
	var distance := 0.0
	for i in range(1,runway.size()): distance += runway[i-1].distance_to(runway[i])
	return distance

func _runway_at(m: float) -> Vector2:
	var remaining := clampf(m,0.0,_runway_m)
	for i in range(1,runway.size()):
		var segment := runway[i-1].distance_to(runway[i])
		if remaining <= segment: return runway[i-1].lerp(runway[i],remaining/maxf(segment,0.001))
		remaining -= segment
	return runway[-1] if not runway.is_empty() else Vector2.ZERO

func _runway_nearest_m(q: Vector2) -> float:
	var best := INF
	var best_m := 0.0
	var walked := 0.0
	for i in range(1,runway.size()):
		var a: Vector2 = runway[i-1]
		var b: Vector2 = runway[i]
		var d := b-a
		var segment := d.length()
		var t := clampf((q-a).dot(d)/maxf(d.length_squared(),0.001),0.0,1.0)
		var separation := q.distance_squared_to(a+d*t)
		if separation < best:
			best = separation
			best_m = walked+segment*t
		walked += segment
	return best_m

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
			p = _lerp_ground(_taxi_end, _runway_at(_taxi_join_m), smoothstep(0.0,1.0,t))
			heading = _taxi_sample(1.0).heading.lerp(dir, smoothstep(0.0,1.0,t)).normalized()
		"takeoff":
			var xz := _runway_at(lerpf(_taxi_join_m,_runway_m,t))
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
			var xz := _runway_at(_taxi_join_m * minf(t / 0.95,1.0))
			if t > 0.95: xz = xz.lerp(_taxi_end,(t-0.95)/0.05)
			p = _at_ground(xz) + Vector3.UP * (22.0 * pow(1.0 - t, 4.0) + 0.4)
		"taxi_in":
			var taxi := _taxi_sample(1.0-smoothstep(0.0, 1.0, t))
			p = _at_ground(taxi.point) + Vector3.UP * 0.4
			heading = dir.lerp(-taxi.heading, smoothstep(0.0,0.2,t)).normalized()
	return {"position": p, "heading": heading, "bank": bank}

func _process(dt: float):
	var _pt := Time.get_ticks_usec()
	_process_body(dt)
	PerfTelemetry.add(&"airport", Time.get_ticks_usec() - _pt)

const FAR := 3000.0      # from here on, and for a plane on the ground from GROUND_FAR on, ten steps a second look the same
const GROUND_FAR := 1200.0
var _place_t := 0.0
func _process_body(dt: float):
	if moving == null:
		return
	_clock += dt
	state_clock += dt
	var duration: float = STATE_TIMES[state]
	if state_clock >= duration:
		state_clock -= duration
		state = CYCLE[(CYCLE.find(state) + 1) % CYCLE.size()]
	_place_t -= dt
	var again := QUIET.due(_place_t)
	var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
	if not again:
		if state in ["away", "parked"]: return
		if cam and moving.position.distance_to(cam.global_position) > (GROUND_FAR if state in ["taxi_out", "line_up", "taxi_in"] else FAR): return
	var t := clampf(state_clock / float(STATE_TIMES[state]), 0.0, 1.0)
	var pose := _trajectory(state, t)
	_place_moving(pose.position, pose.heading, pose.bank)
	moving.visible = state != "away"
	if not again: return
	_place_t = 0.1
	for i in airliners.size():
		var a := airliners[i]
		var q := fposmod(_clock * (0.0035 + i * 0.0008) + float(i) * 0.52, 1.0)
		# Airline traffic for nearby GSP crosses Greenville high above this GA
		# field; the segment remains inside the streamed city from KGMU views.
		a.position = Vector3(3200.0 + q * 4000.0, 330.0 - q * 90.0 + i * 110.0, -400.0 + q * 1000.0)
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
