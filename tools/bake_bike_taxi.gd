extends SceneTree
## Draw the actual Greenville Bike Taxi and its driver for the booking window.
## Run with --path game --rendering-method mobile -s res://../tools/bake_bike_taxi.gd
const GEO=preload("res://crowd/geo.gd")
class Street extends Node3D:
	var line:=GEO.line([[0,5],[0,-20]])
	func ground(q: Vector2)->Vector3: return Vector3(q.x,0.,q.y)

func _initialize(): call_deferred("run")

func run():
	for n in root.get_children():
		n.set_process(false)
		n.set_physics_process(false)
	var studio:=SubViewport.new()
	studio.size=Vector2i(1616,1080)
	studio.transparent_bg=true
	studio.render_target_update_mode=SubViewport.UPDATE_ALWAYS
	studio.own_world_3d=true
	studio.msaa_3d=Viewport.MSAA_4X
	root.add_child(studio)
	var scene:=Street.new()
	studio.add_child(scene)
	var camera:=Camera3D.new()
	camera.projection=Camera3D.PROJECTION_ORTHOGONAL
	camera.size=2.42
	camera.position=Vector3(4.81,2.66,-2.9)
	camera.environment=Environment.new()
	camera.environment.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
	camera.environment.ambient_light_color=Color("ede5e1")
	camera.environment.ambient_light_energy=.8
	studio.add_child(camera)
	camera.look_at(Vector3(0,.975,.53),Vector3.UP)
	for source in [[Vector3(-43,29,0),Color("fff0d5"),.95],[Vector3(-19,-146,0),Color("ffe8ae"),.82]]:
		var lamp:=DirectionalLight3D.new()
		lamp.rotation_degrees=source[0]
		lamp.light_color=source[1]
		lamp.light_energy=source[2]
		studio.add_child(lamp)
	var crowd:=root.get_node("Crowd")
	crowd.rng.seed=123
	crowd.main=scene
	crowd.trolley=scene
	crowd.rides=JSON.parse_string(FileAccess.get_file_as_string("res://data/content/rides.json"))
	var taxi=load("res://crowd/pedicab.gd").new()
	taxi.crowd=crowd
	scene.add_child(taxi)
	taxi.setup()
	for cab in taxi.cabs: cab.node.hide()
	var lead:Dictionary=taxi.cabs[0]
	var driver:Node3D=lead.node
	driver.show()
	driver.transform=Transform3D.IDENTITY
	for lbl in driver.find_children("*","Label3D",true,false): lbl.hide()
	lead.pose.v=3.5
	lead.pose.yaw=0.
	for ap:AnimationPlayer in driver.get_meta("aps"):
		ap.callback_mode_process=AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
		ap.play("pedal")
		ap.seek(.18,true)
	crowd._pose(lead.pose,.18)
	for i in 5: await RenderingServer.frame_post_draw
	var image:=studio.get_texture().get_image()
	var region:=image.get_used_rect()
	if region.get_area()<80000:
		push_error("The vehicle is missing from the studio")
		quit(1)
		return
	print("TAXI bounds ",region)
	image.fix_alpha_edges()
	image.resize(808,540,Image.INTERPOLATE_LANCZOS)
	var out:="res://ui/lunch/greenville_taxi.webp"
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="): out=arg.trim_prefix("--out=").path_join("cab.webp")
	quit(image.save_webp(out,true))
