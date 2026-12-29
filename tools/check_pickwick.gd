extends SceneTree
## Native client, cold or warm city. Use the real terrain, collision tiles,
## order index, street access points and rider capsule.
const SITE = preload("res://world/pickwick.gd")
const SHOP_ID := "pickwick_soda_fountain"
var failed := 0

func _initialize():
	run.call_deferred()

func check(ok: bool, why: String):
	if not ok:
		print("FAIL ",why)
		failed += 1

func run():
	var access = JSON.parse_string(FileAccess.get_file_as_string("res://data/content/street_access.json"))
	var row = access.restaurants[SHOP_ID]
	var board := Vector2(row[0],row[1])
	var door := SITE.site(SITE.DOOR,SITE.FRONT)
	var w = load("res://world/world_builder.gd").new()
	w.force_quality = "High"
	w.prepared_boot = true
	# Follow the normal title -> travel sequence, then stream only this tile.
	w.async_boot = true
	root.add_child(w)
	await w.build()
	w._bc_late_step(1e9)
	w.set_physics_process(false)
	w.set_process(false)
	w.terrain.cam.global_position = w._at(board,2.)
	w.terrain.stream(board)
	var key: Vector2i = w._tkey(board)
	if not w._built.has(key): w._build_tile(key)
	w.update_colliders([w._at(board)])
	await physics_frame
	await physics_frame
	var space: PhysicsDirectSpaceState3D = w.get_world_3d().direct_space_state
	var footprint := SITE.site(SITE.DOOR,-10.)
	check(not w._poly_at(footprint).is_empty(),"missing indexed building")
	check(w.safe_spawn(board).distance_to(board)<.05,"fast travel lands on board")
	for corner: Vector2 in SITE.forecourt().ring:
		check(not w.in_carriageway(corner),"asphalt inside roadway "+str(corner))
	var walk := door+SITE.OUT*1.15
	var doorway := Vector3(walk.x,w.ground_y(walk),walk.y)
	var ray := PhysicsRayQueryParameters3D.create(doorway+Vector3.UP,doorway+Vector3.UP-Vector3(SITE.OUT.x,0.,SITE.OUT.y)*3.)
	var wall := space.intersect_ray(ray)
	check(not wall.is_empty() and Vector2(wall.position.x,wall.position.z).distance_to(door)<.05,"door vs collider")
	var content = load("res://content/content.gd").new()
	content.places = {"restaurants":access.restaurants}
	content._index_counters()
	check(content.near_restaurant(doorway)==SHOP_ID,"restaurant counter at threshold")
	check(content.near_restaurant(w._at(board))==SHOP_ID,"restaurant counter at board")
	# These UI nodes normally get parents in Content._ready().
	for control in [content._street_labels,content.ui,content.talk,content.menu,content.log_panel,content.banner]:
		if not control.get_parent(): content.add_child(control)
	content.free()
	var air := PhysicsShapeQueryParameters3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.height = 1.8
	capsule.radius = .35
	air.shape = capsule
	var samples := 0
	var grounded := 0
	var max_step := 0.
	var traffic := 0
	var lot := PackedVector2Array(SITE.forecourt().ring)
	for pos in w._parked_pos.values():
		for pt: Vector2 in pos:
			if Geometry2D.is_point_in_polygon(pt,lot):
				traffic += 1
				check(not w.in_carriageway(pt,2.5),"car encroaches on road")
	check(traffic>=1,"empty forecourt")
	check(w._on_parking(SITE.site(SITE.DOOR,11.)),"missing forecourt")
	var path: Array = w._walk_segs_near(board,30.)
	var start := Vector2.INF
	for s in path:
		var at := Geometry2D.get_closest_point_to_segment(walk,s[0],s[1])
		if at.distance_to(walk) < start.distance_to(walk): start = at
	if not start.is_finite():
		push_error("Missing Augusta sidewalk")
		quit(1)
		return
	check(start.distance_to(walk)>19.,"Augusta sidewalk")
	for pair in [[start,walk],[walk,board],[SITE.site(-26.,-.4),SITE.site(25.,-.4)]]:
		var prev := NAN
		var count := ceili(pair[0].distance_to(pair[1])/.25)
		for i in count+1:
			var p: Vector2 = pair[0].lerp(pair[1],float(i)/count)
			var h: float = w.ground_y(p)
			air.transform = Transform3D(Basis.IDENTITY,Vector3(p.x,h+.97,p.y))
			var foot := Vector3(p.x,h,p.y)
			var ground := space.intersect_ray(PhysicsRayQueryParameters3D.create(foot+Vector3.UP*.25,foot-Vector3.UP*.35))
			if not ground.is_empty(): grounded+=1
			var hits := space.intersect_shape(air,1)
			check(hits.is_empty(),"rider obstruction %s %s"%[p,hits])
			check(not w.in_carriageway(p,.35) and w._poly_at(p).is_empty(),"interior or road at "+str(p))
			if is_finite(prev): max_step=maxf(max_step,absf(h-prev))
			prev=h
			samples+=1
	check(grounded==samples,"ground contact %s of %s"%[grounded,samples])
	check(max_step<.21,"step across approach")
	var node = w.get_node_or_null("Pickwick")
	if node == null:
		push_error("Missing Pickwick facade")
		quit(1)
		return
	var tris := 0
	for mesh in node.find_children("*","MeshInstance3D",false,false):
		tris+=mesh.mesh.get_faces().size()/3
	check(tris>0 and tris<7000,"geometry budget")
	print("PICKWICK ", "FAIL" if failed else "PASS", " board=",board," door=",door," approach=",start,
		" walk/bike samples=",samples," grounded=",grounded," max rise=",max_step," parked=",traffic,
		" tris=",tris," corridor=",w.stats.corridor_buildings," cache=",w.bc_stats.has("loaded"))
	w.queue_free()
	await process_frame
	await process_frame
	quit.call_deferred(1 if failed else 0)
