extends SceneTree
# Godot 4.8 --path <imported game> --fixed-fps 60 -s <this file> -- <output directory>
# Use --headless --fixed-fps 60 with -- contacts instead of a capture
# directory for automatic hand and shoe checks through complete pedal cycles.
# Only the road and ground are fixtures. Use production vehicle creation,
# co-op carry, crowd seating, Bike Taxi boarding, wheel and rider posing.
var rider_script: Script
var taxi_script: Script
const Geo = preload("res://crowd/geo.gd")

class Road extends Node3D:
	var lm := {"end": Vector3(0,0,-100)}
	var msg := ""
	var econ := {}
	var line := Geo.line([[0,20],[0,-100]])
	func ground(pos: Vector2) -> Vector3:
		return Vector3(pos.x, 0, pos.y)

var cam: Camera3D
var output: String
var failures := 0

func check(ok: bool, label: String):
	print("PASS " if ok else "FAIL ", label)
	failures += int(not ok)

func _initialize():
	call_deferred("run")

func actor(mode: String, build: String, number: int) -> Node3D:
	var p = rider_script.new()
	p.name = str(number)
	p.appearance = rider_script.normalize({"build":build, "outfit":"casual"})
	p.mode = mode
	root.add_child(p)
	p.set_physics_process(false)
	return p

func rig(sk: Skeleton3D, single: String, rolling: bool):
	check(sk.get_bone_count() == 6, single + " six-bone rig")
	for bone in ["wheel_L","wheel_R",single,"crank"]:
		var i := sk.find_bone(bone)
		check(i >= 0 and sk.get_bone_global_rest(i).basis.y.is_equal_approx(Vector3.RIGHT), bone + " spin axis")
		if rolling:
			check(not sk.get_bone_pose_rotation(i).is_equal_approx(sk.get_bone_rest(i).basis.get_rotation_quaternion()), bone + " rotated")
	var mesh: MeshInstance3D = sk.find_children("*","MeshInstance3D",true,false).front()
	check(mesh != null and mesh.skin != null and mesh.mesh.get_surface_count() == 1, single + " one skinned surface")

func measure_contact(player: Node3D, result: Dictionary):
	if player.rider_anim.current_animation != "pedal":
		return
	var sk: Skeleton3D = player.rider_skel
	for sign_x in [-1,1]:
		var side := "L" if sign_x > 0 else "R"
		var hand := sk.global_transform * sk.get_bone_global_pose(sk.find_bone("hand." + side))
		var palm := hand.origin + hand.basis.y * .045
		var i := sk.find_bone("foot." + side)
		var foot := sk.global_transform * sk.get_bone_global_pose(i)
		var sole := foot.origin + foot.basis * sk.get_bone_global_rest(i).basis.inverse() * Vector3(0,-.12,-.10)
		result.hand = maxf(result.hand, palm.distance_to(player.RIDE_CONTACT.grip_world(player, sign_x)))
		result.foot = maxf(result.foot, sole.distance_to(player.RIDE_CONTACT.pedal_world(player, sign_x)))
	result.samples += 1

func drive():
	var floor_body := StaticBody3D.new()
	var collision := CollisionShape3D.new()
	collision.shape = WorldBoundaryShape3D.new()
	floor_body.add_child(collision)
	root.add_child(floor_body)
	for build in ["male","female"]:
		var p = actor("trishaw",build,1)
		p.set_physics_process(true)
		var result := {"hand":0.0,"foot":0.0,"samples":0}
		p.rider_skel.skeleton_updated.connect(measure_contact.bind(p,result))
		Input.action_press("move_forward")
		for i in 170: await physics_frame
		Input.action_release("move_forward")
		check(result.samples > 100 and result.hand < .001 and result.foot < .001, build + " " + str(result))
		p.queue_free()
		await process_frame
		await process_frame

func shoot(label: String, center: Vector3):
	for ap: AnimationPlayer in root.find_children("*","AnimationPlayer",true,false):
		ap.speed_scale = 0
	for key in ["front","side","rear","ride"]:
		var offset: Vector3 = {"front":Vector3(2.55,1.28,-3.7), "side":Vector3(4.55,.18,0),
			"rear":Vector3(-2.65,1.22,3.7), "ride":Vector3(.12,2.45,6)}[key]
		cam.fov = 57 if key == "ride" else (40 if label=="pedicab" else 36)
		cam.position = center + offset
		cam.look_at(center)
		cam.make_current()
		await RenderingServer.frame_post_draw
		var path := output.path_join(label + "-" + key + ".png")
		check(root.get_texture().get_image().save_png(path) == OK, path)

func run():
	rider_script = load("res://player/player.gd")
	taxi_script = load("res://crowd/pedicab.gd")
	if "contacts" in OS.get_cmdline_user_args():
		await drive()
		quit(int(failures > 0))
		return
	cam = Camera3D.new()
	if OS.get_cmdline_user_args().is_empty() or DisplayServer.get_name() == "headless":
		push_error("Run with a display and provide the captures directory after --")
		quit(2)
		return
	output = OS.get_cmdline_user_args()[0].trim_prefix("--out=")
	DirAccess.make_dir_recursive_absolute(output)
	for node in root.get_children():
		node.set_physics_process(false)
		node.set_process(false)
	seed(47)
	root.size = Vector2i(1200,800)
	DisplayServer.window_set_size(root.size)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color("a6cbc8")
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color("d5e6fa")
	env.environment.ambient_light_energy = .75
	root.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-49,-30,0)
	sun.light_color = Color("fff1db")
	sun.light_energy = 1.15
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 16
	root.add_child(sun)
	var ground := MeshInstance3D.new()
	ground.mesh = PlaneMesh.new()
	ground.mesh.size = Vector2(200,200)
	ground.material_override = StandardMaterial3D.new()
	ground.material_override.albedo_color = Color("86a497")
	root.add_child(ground)
	root.add_child(cam)
	var crowd = root.get_node("Crowd")
	crowd.rng.seed = 123
	var driver = actor("trishaw","male",1)
	var passenger = actor("walk","female",2)
	passenger.parked = true
	passenger.carried_by = driver
	passenger.hold_clip = "sit"
	driver.carrying = passenger
	check(rider_script.CARRY.tick(passenger,0), "co-op rider carried")
	driver._animate(.016)
	passenger._animate(.016)
	check(driver.veh_skel != null and driver.veh_skel.find_bone("wheel_rear") >= 0,"player trishaw")
	rig(driver.veh_skel,"wheel_rear",false)
	check(passenger.position.is_equal_approx(Vector3(0,.06,-.79)), "front bench pelvis")
	for i in 20: await process_frame
	check(passenger.rider_anim.current_animation == "sit", "carried passenger seated")
	await shoot("trishaw", Vector3(0,1,-.20))
	rider_script.CARRY.release(passenger)
	passenger.hide()
	driver.hide()
	var group = crowd.build("trishaw")
	root.add_child(group)
	var agent := {"type":"trishaw","node":group,"v":3.5,"yaw":0.0,"wheel":0.0,"hold":"","coast":false}
	crowd._pose(agent,0.0)
	for i in 22: await process_frame
	crowd._pose(agent,22.0/60.0)
	check(group.has_meta("vrigs") and group.get_child_count() >= 4, "crowd trishaw with two passengers")
	rig(group.get_meta("vrigs")[0][0],"wheel_rear",true)
	await shoot("crowd", Vector3(0,1,-.20))
	group.hide()
	var road := Road.new()
	root.add_child(road)
	crowd.main = road
	crowd.player = passenger
	crowd.trolley = road
	crowd.rides = JSON.parse_string(FileAccess.get_file_as_string("res://data/content/rides.json"))
	for npc in JSON.parse_string(FileAccess.get_file_as_string("res://data/content/npcs.json")).npcs:
		crowd.npc_by_id[npc.id] = npc
	var taxi = taxi_script.new()
	taxi.crowd = crowd
	root.add_child(taxi)
	taxi.setup()
	taxi.astar = AStar2D.new()
	taxi.astar.add_point(0, Vector2(0,-50))
	var cab = taxi.cabs[0]
	cab.lane = 0
	cab.xz = Vector2.ZERO
	cab.state = "wait"
	taxi.job = {"cab":cab, "state":"wait", "dest":"end", "dest_name":"end"}
	passenger.show()
	passenger.position=Vector3.ZERO
	passenger.mode="bike"
	passenger.parked=false
	check(taxi.prompt(passenger).contains("Board"),"pickup prompt on approach")
	check(taxi.use(passenger),"taxi boards a cyclist")
	check(passenger.mode=="walk" and passenger.visual.visible and passenger.hold_clip=="sit","cyclist still visible in the cab")
	check(taxi.prompt(passenger).contains("Get off"),"exit prompt replaces pickup")
	taxi.tick(0, Vector2.ZERO)
	passenger._animate(.016)
	check(cab.node.get_meta("vskel").find_bone("wheel_front") >= 0, "bike taxi front wheel")
	var taxi_skel: Skeleton3D=cab.node.get_meta("vskel")
	var crank:=taxi_skel.find_bone("crank")
	var ap:AnimationPlayer=cab.node.get_meta("aps")[0]
	for i in 82:
		taxi.tick(1.0/60, Vector2.ZERO)
		var phase:=TAU*ap.current_animation_position
		var angle:=taxi_skel.get_bone_rest(crank).basis.get_rotation_quaternion()*Quaternion(Vector3.UP,-phase)
		check(angle.angle_to(taxi_skel.get_bone_pose_rotation(crank))<.002,"taxi crank follows the rider")
		await process_frame
	check(cab.node.to_local(passenger.global_position).is_equal_approx(Vector3(0,0,1.04)), "rear bench over the axle, soles clear of the road")
	rig(cab.node.get_meta("vskel"),"wheel_front",true)
	await shoot("pedicab", cab.node.position + Vector3(0,1.22,.3))
	cab.lines.dropoff=[]
	check(taxi.use(passenger),"taxi disembark")
	check(taxi.prompt(passenger).is_empty(),"no cab prompt after the trip")
	check(passenger.mode=="bike" and passenger.visual.visible and not passenger.parked and passenger.hold_clip=="","return to riding")
	road.lm["hyatt_regency"]=Vector3(0,0,-345)
	taxi.toggle_phone()
	await process_frame
	check(taxi.phone!=null and taxi.phone.get_child(0).rows.size()==1,"nearby destination available")
	taxi.toggle_phone()
	quit(int(failures > 0))
