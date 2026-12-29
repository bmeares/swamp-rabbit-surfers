extends SceneTree
## godot --headless --path game -s ../tools/check_camperdown.gd
## A small copy of the native plaza with real terrain heights and player stepping.
const PLAZA = preload("res://world/camperdown_plaza.gd")
var failures := 0
var samples := 0
var moves := 0

func _initialize():
	run.call_deferred()

func check(ok: bool, message: String):
	if not ok:
		if failures < 12: push_error(message)
		failures += 1

func floor_at(p: Vector2):
	var level := PLAZA.floor_y(p)
	var ray := PhysicsRayQueryParameters3D.create(Vector3(p.x,18.,p.y),Vector3(p.x,5.,p.y),1)
	var hit := root.world_3d.direct_space_state.intersect_ray(ray)
	check(is_finite(level) and not hit.is_empty() and absf(level-hit.position.y)<.01, "Surface mismatch at %s, expected %.3f, got %s" % [p,level,hit.get("position")])
	samples += 1

func standing_room(p: Vector2):
	floor_at(p)
	var capsule := CapsuleShape3D.new()
	capsule.radius = .35
	capsule.height = 1.8
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = capsule
	query.transform.origin = PLAZA.at(p,PLAZA.floor_y(p)+.93)
	check(root.world_3d.direct_space_state.intersect_shape(query,1).is_empty(),"No standing room at %s" % p)

func cross_plaza(body: CharacterBody3D, a: Vector2, b: Vector2):
	body.position = PLAZA.at(a,PLAZA.floor_y(a)+.007)
	var d := (b-a).normalized()
	body.velocity = Vector3.ZERO
	for i in ceili(a.distance_to(b)*24.):
		await physics_frame
		var p := Vector2(body.position.x,body.position.z)
		if p.distance_to(b)<.18: return
		body.velocity = PLAZA.at(d*3.5,minf(0.,body.velocity.y)-.43)
		body._move_with_curb_step(1./60.,body.is_on_floor())
		moves += 1
	check(false,"Blocked between %s and %s at %s" % [a,b,body.position])

func run():
	var host := Node3D.new()
	root.add_child(host)
	var world = load("res://world/world_builder.gd").new()
	world.async_boot = true
	host.add_child(world)
	world.terrain = load("res://world/terrain.gd").new()
	world.terrain.server = true
	world.add_child(world.terrain)
	PLAZA.build(world)
	await physics_frame
	await physics_frame
	for route in [[PLAZA.WEST_A,PLAZA.WEST_B],[PLAZA.NORTH_A,PLAZA.NORTH_B]]:
		var d: Vector2 = (route[1]-route[0]).normalized()
		var length: float = route[0].distance_to(route[1])
		for side: float in [-2.9,0.,2.9]:
			var start: Vector2 = route[0]+side*d.orthogonal()
			for i in floori(length*10.): floor_at(start+d*(i*.1+.033))
			for i in 16: floor_at(start+d*(length-.15+.02*i))
	for step: float in [-2.65,-2.29,-1.,0.,1.]:
		floor_at(PLAZA.STAGE+PLAZA.U*2.3+PLAZA.V*step)
	for p: Vector2 in [Vector2(98,-156),Vector2(40,-126),Vector2(100,-138),Vector2(108,-190)]:
		floor_at(p)
	var access: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/content/street_access.json")).restaurants
	for name in ["camp","jenis_splendid_ice_creams","perfect_buns"]:
		standing_room(Vector2(access[name][0],access[name][1]))
	standing_room(Vector2(76.8,-115.))
	var seats := []
	PLAZA.add_seats(seats)
	check(seats.size()==16, "Expected eight pairs of seats")
	for seat in seats: standing_room(Vector2(seat[0].x,seat[0].z))
	var walker = load("res://player/player.gd").new()
	walker.name = "1"
	host.add_child(walker)
	walker.set_physics_process(false)
	walker.set_process(false)
	Engine.physics_ticks_per_second = 960
	Engine.time_scale = 16.
	Engine.max_physics_steps_per_frame = 128
	for path in [[Vector2(35,-127.65),PLAZA.WEST_B],[Vector2(109.7,-196.83),Vector2(104.48,-176.4)],
			[PLAZA._grove_point(0,-2.)+PLAZA.ACROSS*2.,PLAZA._grove_point(0,2.)+PLAZA.ACROSS*2.]]:
		await cross_plaza(walker,path[0],path[1])
		await cross_plaza(walker,path[1],path[0])
	print("CAMPERDOWN samples=%d moves=%d failures=%d" % [samples,moves,failures])
	host.free()
	quit(1 if failures else 0)
