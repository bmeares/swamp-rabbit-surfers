extends SceneTree
# b93 root-cause: far places the way a PLAYER reaches them. Boots the real Story world, then for each place calls the
# map's own fast travel (main.map_travel -> main.teleport: travel cover, landing ring, nearby scenery, colliders) and
# waits for the game's own gate (main.travel_pending == false), then photographs from the rider's own chase camera
# and a low aerial, and records the terrain state: Terrain3D region live at the rider, pending slot swaps, the rendered
# terrain height against terrain.height(), a physics ray to the ground, and the rider's height after a second of play.
#   python3 tools/render_b93_cup_ui.py tools/render_b93_fast_travel.gd build/b93/root-cause/terrain/travel --display=:260
#   -- --only=<substring>  --mode=tour (the old tour driver's direct streaming instead of fast travel, for comparison)
var host: Node
var world: Node
var rider: Node3D
var out:="/tmp/srs-b93-travel"
var only:=""
var mode:="travel"
var report: Array=[]
func _initialize():call_deferred("run")
func frames(n:=3):
	for i in n:await process_frame
func until(test: Callable,seconds:=20.0) -> bool:
	var deadline:=Time.get_ticks_msec()+int(seconds*1000)
	while not test.call() and Time.get_ticks_msec()<deadline:await process_frame
	return test.call()
func shoot(name: String,cam: Camera3D):
	cam.make_current()
	for n in host.find_children("*","CanvasLayer",true,false):n.visible=false
	await frames(4);await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(out.path_join(name+".png"))
func diag(name: String,q: Vector2) -> Dictionary:
	var t=world.terrain;var d:={"name":name,"xz":[q.x,q.y]}
	var at:=rider.global_position
	d.rider=[snappedf(at.x,.1),snappedf(at.y,.01),snappedf(at.z,.1)]
	d.model_y=snappedf(t.height(at.x,at.z),.01)
	if t.t3d:
		var loc:=Vector2i((Vector2(at.x,at.z)/t._reg_m).floor())
		d.region=[loc.x,loc.y];d.region_live=t._is_on(loc);d.slots=t._slots;d.slot_queue=t._slot_q.size();d.live_regions=t._active_regions.size()
		d.t3d_y=snappedf(float(t.t3d.data.get_height(at)),.01)
		d.t3d_range=t.t3d.data.get_height_range()
		d.stream_at=[snappedf(t._stream_at.x,.1),snappedf(t._stream_at.y,.1)]
		var live_near:=0;var want_near:=0
		for l: Vector2i in t._locs:
			var r:=Rect2(Vector2(l)*t._reg_m,Vector2.ONE*t._reg_m)
			if Vector2(at.x,at.z).distance_to(Vector2(at.x,at.z).clamp(r.position,r.end))<t.radius:
				want_near+=1;live_near+=int(t._is_on(l))
		d.regions_in_radius=[live_near,want_near]
	var hit:=rider.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(at+Vector3.UP*40,at+Vector3.DOWN*80))
	d.ray_y=snappedf(hit.position.y,.01) if hit else null
	return d
func visit(name: String,xz: Vector2):
	if only!="" and not name.contains(only):return
	var began:=Time.get_ticks_msec()
	if mode=="tour":
		rider.global_position=Vector3(xz.x,world.ground_y(xz)+.1,xz.y)
		world.terrain.stream(xz);world.stream_focus=xz
		while Time.get_ticks_msec()-began<30000:
			world.terrain.stream(xz);world.stream([xz],6);await frames(2)
			if Time.get_ticks_msec()-began>2500 and world.ring_progress(xz,80.0,true)>=.999 and world._dt_fill_q.is_empty():break
		world.update_colliders([Vector3(xz.x,0,xz.y)])
	else:
		host.map_travel(xz)
		await frames(2)
		var started: bool=host.travel_pending
		await until(func():return not host.travel_pending,90)
		if not started:print("TRAVEL note: ",name," did not start (",host.msg,")")
	var gate_ms:=Time.get_ticks_msec()-began
	var d:=diag(name,xz);d.gate_ms=gate_ms;d.gate_open=not host.travel_pending
	# the moment the game hands control back: what the player sees
	if rider.cam:await shoot(name+"-arrive",rider.cam)
	# a second of real play: does the rider stay on the ground?
	var y0:=rider.global_position.y
	for i in 45:await physics_frame
	d.after_1s_y=snappedf(rider.global_position.y,.01);d.fell=rider.global_position.y<y0-3.0
	var at:=rider.global_position
	var air:=Camera3D.new();host.add_child(air);air.far=4000;air.global_position=at+Vector3(12,30,38);air.look_at(at)
	await shoot(name+"-aerial",air);air.queue_free()
	var late:=diag(name,xz);d.after_1s={"region_live":late.get("region_live"),"slot_queue":late.get("slot_queue"),"t3d_y":late.get("t3d_y"),"ray_y":late.get("ray_y"),"regions_in_radius":late.get("regions_in_radius")}
	report.append(d)
	print("TRAVEL ",JSON.stringify(d))
func run():
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):out=arg.trim_prefix("--out=")
		if arg.begins_with("--only="):only=arg.trim_prefix("--only=")
		if arg.begins_with("--mode="):mode=arg.trim_prefix("--mode=")
	if DisplayServer.get_name()=="headless":quit(77);return
	DirAccess.make_dir_recursive_absolute(out)
	load("res://ui/display_prefs.gd").write("fullscreen",false);load("res://world/env.gd").save_quality("High")
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_DISABLED;root.size=Vector2i(1280,800);DisplayServer.window_set_size(root.size)
	host=load("res://main.tscn").instantiate();host.SAVE="user://b93-travel.json";root.add_child(host);await frames(2)
	host.save.free_play=true;host.save.new_slot=false;host.save.done=["q_mike_pizza"];host.save.story_completed=["q_mike_pizza"];host.save.owned=["bike"]
	await host.begin(false)
	if not await until(func():return host.world_ready and host.me()!=null and host.content!=null,240):print("TRAVEL FAIL boot");quit(1);return
	if host.menus.title_ui:host.menus.hide_title()
	host.env.set_hour(13);host.env.frozen=true;host.lifestyle.director.set_process(false)
	world=host.get_node("World");rider=host.me()
	var S: Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://data/content/story_places.json"))
	var L: Array=JSON.parse_string(FileAccess.get_file_as_string("res://data/landmarks.json"))
	var lm:={}
	for x: Dictionary in L:lm[x.id]=Vector2(float(x.x),float(x.z))
	var sp:=func(k: String) -> Vector2:return Vector2(float(S[k].xz[0]),float(S[k].xz[1]))
	# The tour's own order around the places that showed no ground (after/places1): near, far north, far east, back.
	var places:=[["peace-center",lm.peace_center+Vector2(20,20)],["furman-lake",sp.call("world_furman_tower_view")],["paris-summit",lm.paris_mountain_fire_tower_ruin+Vector2(10,10)],
		["kgmu",lm.kgmu_downtown_airport],["springer-tunnel",sp.call("springer_west_mouth")],["travelers-rest",lm.travelers_rest_main_st],
		["swamp-rabbit-cafe",lm.swamp_rabbit_cafe+Vector2(15,15)],["cultural-corridor",lm.cultural_corridor],["zoo-gate",lm.greenville_zoo_gate+Vector2(0,20)],
		["cleveland-park",sp.call("world_cleveland_meadow")],["hood-west-greenville",sp.call("daycare_west_greenville")],["river-main-arch",Vector2(120,-30)]]
	for p: Array in places:await visit(p[0],p[1])
	FileAccess.open(out.path_join("travel.json"),FileAccess.WRITE).store_string(JSON.stringify(report,"  "))
	print("TRAVEL_DONE places=",report.size())
	host.free();await frames()
	quit(0)
