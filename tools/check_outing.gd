extends SceneTree
## Free Play. Verify the actual route stops, physical discovery on every block,
## and preserving progress while changing activities and clearing the route.
var main: Node
var p: CharacterBody3D
var fails := 0
var passes := 0

func check(ok:bool,label:String):
	if ok: passes+=1
	else:
		fails+=1
		print("OUTING FAIL ",label)

func frames(n: int):
	for i in n: await physics_frame

func secs(t: float):
	var end := Time.get_ticks_msec() + int(t * 1000.0)
	while Time.get_ticks_msec() < end: await process_frame

func _initialize(): call_deferred("run")

func go(at: Vector3, exact := true):
	await main.teleport(at + Vector3.UP * 0.3, exact)
	p.velocity = Vector3.ZERO
	p.speed = 0.0
	await frames(20)

func space() -> PhysicsDirectSpaceState3D:
	return p.get_world_3d().direct_space_state

func support(at: Vector3) -> Dictionary:
	var rq := PhysicsRayQueryParameters3D.create(at + Vector3.UP * 2.0, at + Vector3.DOWN * 3.0)
	rq.exclude = [p.get_rid()]
	return space().intersect_ray(rq)

func blocked(at: Vector3, r := 0.3) -> Array:
	var q := PhysicsShapeQueryParameters3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = r
	cap.height = 1.6
	q.shape = cap
	q.transform = Transform3D(Basis(), at + Vector3.UP * 0.95)
	q.exclude = [p.get_rid()]
	return space().intersect_shape(q, 4).map(func(h): return str(h.collider.name))

func spot_ok(at: Vector3) -> bool:
	var q := Vector2(at.x, at.z)
	var sp := support(at)
	var w := water(q)
	return not sp.is_empty() and absf(sp.position.y - at.y) < 0.4 and (w.kind == "none" or float(w.depth) < 0.3) \
		and not main.get_node("World").in_carriageway(q, 0.5) and blocked(at, 0.45).is_empty()

func water(q: Vector2) -> Dictionary:
	var ix := root.get_node_or_null("Interact")
	return ix.swim.water_at(q) if ix and ix.swim else {"kind": "none", "depth": 0.0}

func run():
	load("res://world/env.gd").save_quality("Basic")
	main = load("res://main.tscn").instantiate()
	main.SAVE = "user://outing-test.json"
	root.add_child(main)
	current_scene = main
	await process_frame
	var nt := 0
	while (main.menus == null or main.menus.title_ui == null) and nt < 600:
		await process_frame
		nt += 1
	if main.menus and main.menus.title_ui: main.menus.hide_title()
	main.save.free_play=true
	main.save.new_slot=true
	await main.begin(false)
	await frames(5)
	p = main.me()
	var ix := root.get_node_or_null("Interact")
	if ix:
		ix.enabled = true  # water volumes (swim.water_at) for the dry-spot checks
		await frames(5)
	main.env.frozen = true
	main.env.set_hour(12.0)

	var tour = ix.explore.minigames
	var guide = main.lifestyle.guide
	var before: Dictionary = main.save.duplicate(true)
	for a in tour.entries():
		var stop = tour.route_stop(a.id)
		print("OUTING ",a.id," ",stop)
		if a.kind!="festival":
			check(not stop.is_empty() and stop.position.is_finite(),a.id+" has a real first stop")
	var hunt := "mice_on_main"
	check(tour.select(hunt),"hunt available")
	await frames(4)
	check(tour.is_guided(hunt) and guide.visiting(),"Free Play can follow the hunt")
	tour.toggle_pin(hunt)
	check(not guide.visiting() and tour.state().selected==hunt,"hiding guidance keeps the hunt")
	tour.toggle_pin(hunt)
	check(tour.is_guided(hunt),"guidance can resume")
	check(main.content.guide_visit("ty_houck") and not tour.is_guided(hunt),"neighbor takes over the route")
	check(tour.select(hunt) and main.content.visiting=="","selecting a hunt clears the old neighbor")
	var city=main.get_node("World")
	check(city.mice.size()==9 and tour._mice_root.get_child_count()==9,"one family shared with the city")
	var id := 0
	for q in tour.mice:
		var at:Vector3=main.ground(q)
		await go(at+Vector3(4,0,0),false)
		check(tour.select(hunt),"select stop %d"%id)
		var stop: Dictionary = guide.outing
		check(stop.get("step",-1)==id,"route resumes at unfound mouse %d"%id)
		var n=tour._mice_root.get_node("Mouse_%d"%(id+1))
		check(n.mesh and n.mesh.get_surface_count()==1 and n.get_meta("mouse_name")==tour.MOUSE_NAMES[id],"one named sculpture per stop")
		var surface := at.y
		if id == 3:
			var plaza = main.get_node("World")
			surface = plaza.surface_y(q) + plaza.Y.main_walk + plaza.PLAZA_LIFT
		check(city.mice[id][0]==n,"guided figure matches street statue %d"%id)
		var sole:float=n.global_position.y+n.mesh.get_aabb().position.y*n.scale.y
		check(absf(surface-sole)<.003,"supported by the pavement %d"%id)
		var supported:=spot_ok(at)
		var sp:=support(at)
		print("SCULPTURE ",id," ",at," floor ",sp.get("position","none")," hits ",blocked(at,.45)," ok ",supported," visible ",n.global_position)
		check(supported,"dry and open at mouse %d"%id)
		p.global_position=at+Vector3.UP*.41
		p.velocity=Vector3.ZERO
		await frames(5)
		var found: Dictionary=tour.state().progress.get(hunt,{})
		check(found.has("mouse_%d"%(id+1)) and found.size()==id+1,"walk to mouse %d"%id)
		if id<8:
			check(guide.outing.get("step",-1)==id+1,"pin advances from mouse %d"%id)
		id+=1
	check(tour.state().completed.has(hunt) and not guide.visiting(),"finished hunt clears the guide")
	check(not tour.note("mouse","mouse_1"),"no double prize")
	check(main.save.get("done",[])==before.get("done",[]),"no chapter progress from a personal outing")
	print("OUTING DONE passes=",passes," failures=",fails)
	main.queue_free()
	await frames(6)
	quit(1 if fails else 0)
