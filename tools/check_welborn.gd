extends SceneTree
## A walk from the trail up each flight at The Commons. Uses a full rider
## capsule on the streamed floor, then the actual sit / dismount / return code.
const SITE = preload("res://world/welborn.gd")
var game
var rider: CharacterBody3D
var walker: CharacterBody3D
var failures := 0
var passed := 0

func check(ok: bool, what: String):
	if ok: passed += 1
	else:
		failures += 1
		print("WELBORN FAIL ",what)

func _initialize(): run.call_deferred()

func frames(n: int):
	for i in n: await physics_frame

func point(x: float, y: float, z: float) -> Vector3:
	return SITE.BASE + SITE.AXES*Vector3(x,y,z)

func climb(start: Vector3, finish: Vector3, label: String):
	var delta := finish-start
	delta.y = 0.
	var forward := delta.normalized()
	walker.global_position = start+Vector3.UP*.4
	walker.velocity = Vector3.ZERO
	var lowest := start.y
	var highest := start.y
	for f in ceili((delta.length()/2.9+1.3)*Engine.physics_ticks_per_second):
		await physics_frame
		if f > Engine.physics_ticks_per_second*.4 and (walker.global_position-finish).dot(forward)<0.:
			walker.velocity = 3.2*forward + Vector3.DOWN*.75
		else:
			walker.velocity = Vector3.DOWN*2.5
		walker.move_and_slide()
		lowest=minf(lowest,walker.global_position.y)
		highest=maxf(highest,walker.global_position.y)
	var gap := walker.global_position.distance_to(finish)
	check(gap < .28 and walker.is_on_floor(),"%s landed at %s, expected %s (gap %.2f)" % [label,walker.global_position,finish,gap])
	check(lowest>start.y-.44 and highest<finish.y+.48,label+" stays supported")

func run():
	load("res://world/env.gd").save_quality("Basic")
	game = load("res://main.tscn").instantiate()
	game.SAVE = "user://welborn-fixture.json"
	root.add_child(game)
	current_scene=game
	await frames(6)
	game.save.free_play=true
	game.save.new_slot=true
	if game.menus.title_ui: game.menus.hide_title()
	await game.begin(false)
	await frames(12)
	var city = game.get_node("World")
	check(city.overrides_built.get("the_commons",0)==9,"all nine lots replaced once: %s"%city.overrides_built)
	check(city.has_node("TheCommons/WelbornStreet"),"warehouse and porch collision on every quality")
	rider=game.me()
	await game.teleport(game.ground(SITE.to_map(32.,17.3))+Vector3.UP*.22,true)
	await frames(30)
	walker=CharacterBody3D.new()
	walker.name="Visitor"
	walker.collision_layer=0
	walker.collision_mask=rider.collision_mask
	var shape:=CollisionShape3D.new()
	var capsule:=CapsuleShape3D.new()
	capsule.height=1.8
	capsule.radius=.35
	shape.shape=capsule
	shape.position=Vector3.UP*.9
	walker.add_child(shape)
	game.add_child(walker)
	for step in SITE.STEPS:
		var approach:Vector3=game.ground(SITE.to_map(step[0],step[1]+step[3]+2.))
		await climb(approach,point(step[0],step[2],step[1]-.81),"stair %.2f"%step[0])
	await climb(game.ground(SITE.to_map(.4,3.9)),point(14.5,7.91,3.9),"ramp")
	walker.free()
	var content=game.content
	var porch:Array=content.seats().filter(func(s): return s[2]=="The Commons")
	check(porch.size()==12,"twelve real picnic seats")
	for seat in porch:
		var side:=Basis(Vector3.UP,seat[1])*Vector3.BACK
		var at: Vector3 = seat[0] + side*.636 - Vector3.UP*.44
		rider.mode="bike"
		rider.global_position=at
		rider.speed=0.
		var test:=PhysicsShapeQueryParameters3D.new()
		test.shape=capsule
		test.transform=Transform3D(Basis(),at+Vector3.UP*.917)
		test.exclude=[rider.get_rid()]
		var hits:=rider.get_world_3d().direct_space_state.intersect_shape(test)
		check(hits.is_empty(),"room beside seat %s: %s"%[seat[0],hits.map(func(h):return h.collider.name)])
		check("sit" in content.npc_prompt(rider) and content.use(rider) and content.sitting,"take a picnic seat")
		check(rider.parked and rider.mode=="walk" and rider.hold_clip=="sit" and content.seat_name=="The Commons","dismount at the deck")
		check((rider.global_position+Vector3.UP*.58).distance_to(seat[0])<.01,"closest seat wins")
		content.stand_up(rider)
		check(rider.mode=="bike" and not rider.parked and rider.global_position.distance_to(at)<.01,"bike returns outside the table")
	print("WELBORN DONE passed=",passed," failures=",failures)
	game.queue_free()
	await frames(8)
	quit(1 if failures else 0)
