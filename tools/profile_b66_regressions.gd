extends SceneTree
# Native inspection of cold Falls travel, touch+pad map controls, shop and paving.
# Run with isolated userdata; macOS additionally requires /tmp/srs-mac.lock.
var host: Node
var output := "/tmp/srs-b66-native"
var checks := []

func _initialize(): call_deferred("run")

func check(ok: bool, label: String):
	checks.append({"okay":ok,"label":label})
	print("NATIVE_B66 ", "PASS " if ok else "FAIL ", label)

func frames(n := 4):
	for i in n: await process_frame

func shot(label: String):
	await frames(6)
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(output.path_join(label+".png"))

func run():
	if DisplayServer.get_name()=="headless": quit(77); return
	create_timer(240).timeout.connect(func(): quit(3))
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="): output=arg.trim_prefix("--out=")
	DirAccess.make_dir_recursive_absolute(output)
	load("res://ui/display_prefs.gd").write("fullscreen",false)
	load("res://world/env.gd").save_quality("Low")
	host=load("res://main.tscn").instantiate()
	root.add_child(host)
	current_scene=host
	await frames()
	host.save={"position":[-1768.0,10.0,-2616.0],"free_play":true,"owned":[],"bucks":1000}
	await host.begin(false)
	root.size=Vector2i(1280,800)
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
	DisplayServer.window_set_size(root.size)
	root.grab_focus()
	host.env.set_hour(14.5)
	host.env.frozen=true
	host.lifestyle.director.set_process(false)
	var world=host.get_node("World")
	var falls=world.landmarks.falls_park
	check(falls.get_child_count()==0,"cold distant start has not loaded Falls ground")
	host.fast_travel(0)
	while host.travel_pending: await process_frame
	var rider=host.me()
	var ground=falls.find_child("falls_park_terrain",true,false)
	var hit: Dictionary=root.get_world_3d().direct_space_state.intersect_ray(
		PhysicsRayQueryParameters3D.create(rider.global_position+Vector3.UP*.2,rider.global_position-Vector3.UP*4))
	check(ground!=null and ground.is_visible_in_tree() and not hit.is_empty(),"Falls travel uncovers visible ground with landing collision")
	await shot("falls-arrival")
	var feel = load("res://player/feel_prefs.gd")
	feel.set_first_person(true)
	await frames(8)
	var camera_before: Basis = rider.cam.global_basis
	var mouse := InputEventMouseMotion.new()
	mouse.relative = Vector2(50,15)
	mouse.screen_relative = mouse.relative
	Input.parse_input_event(mouse)
	await frames(8)
	check(Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and not camera_before.is_equal_approx(rider.cam.global_basis),"first person captures hidden pointer and unbuttoned mouse turns view")
	rider.cam_pitch = 1.15
	await shot("first-person-world")
	feel.set_first_person(false)
	var map=host.map
	var was_touch: bool=map._mobile
	map._mobile=true
	map.focus=Vector2.ZERO
	map.show()
	await frames()
	check(Input.mouse_mode == Input.MOUSE_MODE_VISIBLE,"map releases gameplay pointer")
	for axis in [JOY_AXIS_LEFT_X,JOY_AXIS_RIGHT_Y]:
		var before: Vector2=map.center()
		var event:=InputEventJoypadMotion.new()
		event.axis=axis
		event.axis_value=.8
		Input.parse_input_event(event)
		await frames(8)
		check(map.pad_ui.visible and map.center().distance_to(before)>.1,"touchscreen map pans with joystick %d" % axis)
		event.axis_value=0.0
		Input.parse_input_event(event)
	await shot("touch-controller-map")
	map.hide()
	map._mobile=was_touch
	host.menus.open_store()
	await frames()
	var store=host.lifestyle.panel
	check(store!=null and store.category=="Gear" and store.CATEGORIES[1]=="Vehicles" and store.items[0].kind=="legs","Reedy Rides opens Gear first, Vehicles second, Legs preview")
	await shot("gear-shop")
	host.lifestyle.close_panel()
	var events=root.get_node("Events")
	events.set_festival_override("fall_for_greenville")
	await frames()
	var bad:=0
	var placed:=0
	for prop in events.props.get("fall_for_greenville",[]):
		if prop is MultiMeshInstance3D: continue
		var xz:=Vector2(prop.position.x,prop.position.z)
		var grade: Vector2=world.terrain.s_main_bridge_grade(xz)
		if world.terrain.s_main_in_arch(xz) and grade.y>.999:
			placed+=1
			bad+=int(absf(prop.position.y-grade.x)>.4)
	check(placed>0 and bad==0,"festival bridge props stand on the street deck (%d checked)" % placed)
	var camera:=Camera3D.new()
	host.add_child(camera)
	camera.global_position=Vector3(30,5,-9)
	camera.look_at(Vector3(-23,4.5,-49))
	camera.make_current()
	await shot("festival-under-bridge")
	camera.global_position = Vector3(-1397,world.terrain.height(-1397,-2251)+10,-2251)
	await host.teleport(Vector3(-1397,0,-2251))
	var station=world.landmarks.hampton_station
	var deadline:=Time.get_ticks_msec()+15000
	while station.get_child_count()==0 and Time.get_ticks_msec()<deadline: await process_frame
	var floor_at: Vector3=station.global_transform*Vector3(-35,0,25)
	var clearance: float=floor_at.y-world.terrain.height(floor_at.x,floor_at.z)
	check(station.get_child_count()>0 and clearance>=.039,"Hampton authored floor clears terrain with matching placement")
	camera.global_position=rider.global_position+Vector3(-8,5,10)
	camera.look_at(rider.global_position+Vector3(1,0,0))
	await shot("hampton-clearance")
	var lake: Vector3 = world.landmarks.furman_lake.global_position
	camera.global_position = lake + Vector3(55,55,65)
	camera.look_at(lake)
	await host.teleport(Vector3(-3545.3,0,-9159.1))
	rider.set_physics_process(false)
	await shot("furman-lake")
	var okay: bool=checks.all(func(c): return c.okay)
	var report:={"okay":okay,"checks":checks,"version":ProjectSettings.get_setting("application/config/version"),"renderer":RenderingServer.get_current_rendering_method(),"device":RenderingServer.get_video_adapter_name()}
	FileAccess.open(output.path_join("report.json"),FileAccess.WRITE).store_string(JSON.stringify(report,"\t"))
	print("NATIVE_B66_RESULT ",JSON.stringify(report))
	quit(0 if okay else 1)
