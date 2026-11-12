extends SceneTree
# ARCHIVED b93: starts bumper and race; asserts hub rings and stations; see check_b88_party_boot, per-game world checks
# Real-world party integration. Optional -- --shots=build/path captures native
# overview views; run with an isolated XDG_DATA_HOME (headless default).
const PARTY := preload("res://party/competition.gd")
var host: Node
var w: Node
var party: Node
var fails := 0
var evidence := {"courses":{},"stations":[],"checks":[]}
var shots := ""
var skip_geometry := false
var audit_camera: Camera3D
var dir := "res://../tools/smoke"
var m_t0 := 0
func broke(_kind: String) -> bool: return false
func note(message: String): print("PARTY_WORLD NOTE ",message)
func list(items: Array, cap := 12) -> String:
	return "" if items.is_empty() else " · "+str(items.slice(0,cap))
func check(ok: bool, message: String):
	print("PARTY_WORLD %s %s" % ["PASS" if ok else "FAIL",message])
	evidence.checks.append({"ok":ok,"message":message})
	if not ok: fails += 1
func frames(n: int):
	for _i in n: await process_frame
func _initialize(): call_deferred("run")
func rider_rids() -> Array[RID]:
	var result: Array[RID] = []
	# Local and network riders are actors, not static ground or station obstacles.
	for rider in host.players.get_children():
		if rider is CollisionObject3D: result.append(rider.get_rid())
	for rider in host.local_riders():
		if rider is CollisionObject3D and rider.get_rid() not in result: result.append(rider.get_rid())
	return result
func hit_at(p: Vector3, above := 8.0) -> Dictionary:
	var q := PhysicsRayQueryParameters3D.create(p+Vector3.UP*above,p-Vector3.UP*6.0,1)
	q.exclude = rider_rids()
	return root.world_3d.direct_space_state.intersect_ray(q)
func ensure_at(xz: Vector2) -> bool:
	var support: Vector3=host.ground(xz)
	for r in host.local_riders(): r.global_position=support+Vector3.UP*1.2
	if audit_camera:
		audit_camera.global_position=support+Vector3.UP*5.0
		audit_camera.make_current()
	var until := Time.get_ticks_msec()+15000
	w.terrain.stream(xz)
	while Time.get_ticks_msec()<until:
		w.stream([xz],2.0)
		w.update_colliders([host.ground(xz)])
		await frames(2)
		if w._built.has(w._tkey(xz)):
			await physics_frame
			return true
	check(false,"checkpoint streaming exceeded 15s at "+str(xz))
	return false

func screenshot(id: String, eye: Vector3, target: Vector3):
	if shots=="" or DisplayServer.get_name()=="headless": return
	var v := SubViewport.new()
	v.size = Vector2i(1280,720)
	v.world_3d = root.world_3d
	v.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(v)
	var cam := Camera3D.new()
	v.add_child(cam)
	cam.position = eye
	cam.look_at(target)
	cam.current = true
	cam.fov = 65
	await frames(8)
	await RenderingServer.frame_post_draw
	v.get_texture().get_image().save_png(shots.path_join(id+".png"))
	v.queue_free()
func run():
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--shots="): shots=arg.trim_prefix("--shots=")
		if arg=="--skip-geometry": skip_geometry=true
	if shots!="": DirAccess.make_dir_recursive_absolute(shots)
	load("res://world/env.gd").save_quality("Basic" if DisplayServer.get_name()=="headless" else "High")
	host = load("res://main.tscn").instantiate()
	root.add_child(host)
	await frames(2)
	host._offline()
	await frames(3)
	if host.menus.title_ui: host.menus.hide_title()
	root.disable_3d = false
	w = host.get_node("World")
	check(host.world_ready and host.me()!=null,"real main/world boots offline")
	m_t0 = Time.get_ticks_msec()
	if not skip_geometry: load("res://../tools/smoke/mod_geometry.gd").new().run(self)
	host.local_coop().join(77,0)
	await frames(3)
	check(host.local_riders().size()==2,"two real local riders join")
	audit_camera=Camera3D.new()
	root.add_child(audit_camera)
	audit_camera.current=true
	host.set_process(false)
	host.set_physics_process(false)
	party = host.competitive_party()
	party.set_physics_process(false)
	for r in host.local_riders(): r.set_physics_process(false)
	if host.cutscenes: host.cutscenes.set_process(false)
	for course in PARTY.COURSES:
		check(party.start_round("race",course),"race starts on "+course)
		party.state.phase="playing"
		var points: Array = party.rings.duplicate()
		var bad := []
		var rows := []
		for i in points.size():
			var p: Vector3 = points[i]
			var xz := Vector2(p.x,p.z)
			if not await ensure_at(xz): quit(1); return
			var ground: Vector3 = party._race_ground(xz)-Vector3.UP*1.2
			var hit := hit_at(ground,0.5)
			var surface_ok: bool = not hit.is_empty() and absf(hit.position.y-ground.y)<0.7
			var route_ok: bool = w._on_trail(xz) or w._on_street(xz)
			rows.append({"ring":i,"at":[p.x,p.y,p.z],"ground":ground.y,"hit_y":hit.get("position",Vector3.INF).y,"route":route_ok})
			if not surface_ok or not route_ok: bad.append("%d hit=%s ground=%.2f route=%s" % [i,hit.get("position","none"),ground.y,route_ok])
		evidence.courses[course] = rows
		check(bad.is_empty(),"%s ordered rings use walkable collision and mapped roads/trails: %s" % [course,bad])
		if course=="falls":
			var lower_crossing := []
			var separation:=0.0
			# Main Street passes above the riverside trail between these rings.
			# Sample the actual lower collision, not a ray from above both decks.
			for step in 13:
				var xz: Vector2=PARTY.COURSES.falls.points[3].lerp(PARTY.COURSES.falls.points[4],float(step)/12.0)
				if not await ensure_at(xz): quit(1); return
				var support: Vector3=party._race_ground(xz)-Vector3.UP*1.2
				var hit:=hit_at(support,0.5)
				separation=maxf(separation,host.ground(xz).y-support.y)
				if hit.is_empty() or absf(hit.position.y-support.y)>0.7: lower_crossing.append(step)
			check(lower_crossing.is_empty(),"Falls underpass continuously has reachable trail collision: "+str(lower_crossing))
			check(separation>2.0,"Falls checkpoints choose trail beneath Main Street rather than the upper deck")
		var r: Node3D = host.me()
		var id: String = party._id(r)
		var d: Dictionary = party.state.roster[id]
		r.global_position = points[2]
		d.last=[]
		party._race_tick(id,r,d,0.1)
		check(d.ring==0,course+" rejects a skipped ring in the real world")
		for p: Vector3 in points:
			r.global_position=p
			d.last=[]
			party._race_tick(id,r,d,0.1)
		check(d.ring==points.size() and d.finish>=0,course+" completes all rings in order")
		var c: Vector3 = points[points.size()/2]
		await screenshot("race_"+course,c+Vector3(30,22,30),c)
		party.stop_round()
	check(party.start_round("bumper"),"Falls Tower bumper arena starts")
	if not await ensure_at(Vector2(PARTY.TOWER.x,PARTY.TOWER.z)): quit(1); return
	var roof := hit_at(PARTY.TOWER)
	check(not roof.is_empty() and absf(roof.position.y-(PARTY.TOWER.y-0.525))<0.8,"Falls Tower spawn has physical rooftop support: "+str(roof.get("position","none")))
	await screenshot("bumper_rooftop",PARTY.TOWER+Vector3(23,18,23),PARTY.TOWER)
	party.stop_round()
	check(party.start_round("shootout"),"walking shootout starts")
	party.state.phase="playing"
	await frames(5)
	check(host.local_riders().all(func(r): return r.mode=="walk"),"shootout begins with both riders on foot")
	var blocked := []
	for st in party.stations:
		var p: Vector3 = st.at
		if not await ensure_at(Vector2(p.x,p.z)): quit(1); return
		var ground: Vector3 = host.ground(Vector2(p.x,p.z))
		var hit := hit_at(ground,0.5)
		var clear := not hit.is_empty() and absf(hit.position.y-ground.y)<0.7
		var shape := SphereShape3D.new()
		shape.radius=0.35
		var query := PhysicsShapeQueryParameters3D.new()
		query.shape=shape
		query.transform=Transform3D(Basis(),ground+Vector3.UP*0.9)
		query.collision_mask=1
		query.exclude=rider_rids()
		var obstacles := root.world_3d.direct_space_state.intersect_shape(query,4)
		clear = clear and obstacles.is_empty()
		evidence.stations.append({"at":[p.x,p.y,p.z],"kind":st.kind,"clear":clear,"hit_y":hit.get("position",Vector3.INF).y})
		if not clear: blocked.append("%s at %s" % [st.kind,p])
	check(blocked.is_empty(),"weapon/wheel stations have ground support and standing clearance: "+str(blocked))
	var r: Node3D = host.me()
	var id: String = party._id(r)
	for st in party.stations:
		if st.kind not in PARTY.WEAPONS: continue
		r.global_position=st.at
		# Physics is paused for repeatable probes; advance the real pickup cooldown.
		party._clock += 1.1
		party.rider_action(r,"interact")
		check(party.state.roster[id].weapon==st.kind,"walk up and collect "+st.kind)
	await screenshot("shootout_stations",host.ground(party.SHOOTOUT_CENTER)+Vector3(38,29,38),host.ground(party.SHOOTOUT_CENTER))
	party.stop_round()
	host.local_coop().leave_all()
	var path := shots.path_join("party-world.json") if shots!="" else "user://party-world.json"
	var f := FileAccess.open(path,FileAccess.WRITE)
	f.store_string(JSON.stringify(evidence,"\t"))
	print("PARTY_WORLD CHECK ","PASS" if fails==0 else "FAIL"," evidence=",path)
	quit(1 if fails else 0)
