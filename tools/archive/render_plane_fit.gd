# Isolated P12 fixed-pose airplane/pilot fit evidence, using the playable Player visual.
# Run from game/ with -- --out=/absolute/path. Does not build the world.
extends SceneTree

const PLAYER := preload("res://player/player.gd")
const POSES := [
	["rest", 0.0, 0.0, 0.0],
	["taxi", 0.0, 0.0, 12.0],
	["pitch_up_35", 35.0, 0.0, 45.0],
	["pitch_down_35", -35.0, 0.0, 45.0],
	["roll_right_60", 0.0, 60.0, 45.0],
	["roll_left_60", 0.0, -60.0, 45.0],
]

var out := "/tmp/srs-plane-fit"
var stage: Node3D
var cam: Camera3D
var player: CharacterBody3D

func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			out = arg.trim_prefix("--out=")
	DirAccess.make_dir_recursive_absolute(out)
	DisplayServer.window_set_size(Vector2i(1280,720))
	stage = Node3D.new()
	root.add_child(stage)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color("#9fbed0")
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color.WHITE
	env.environment.ambient_light_energy = 0.8
	stage.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-35.0,-30.0,0.0)
	sun.light_energy = 1.1
	stage.add_child(sun)
	var floor := MeshInstance3D.new()
	floor.mesh = PlaneMesh.new()
	floor.mesh.size = Vector2(40,40)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color("#6d806c")
	floor.material_override = mat
	stage.add_child(floor)
	player = PLAYER.new()
	player.mode = "plane"
	stage.add_child(player)
	player.set_physics_process(false)
	player.set_process(false)
	cam = Camera3D.new()
	cam.fov = 48.0
	cam.far = 100.0
	stage.add_child(cam)
	cam.make_current()
	_run.call_deferred()

func _run() -> void:
	for pose: Array in POSES:
		player.rotation_degrees = Vector3(pose[1], 0.0, pose[2])
		player.speed = pose[3]
		player._animate_plane(0.0)
		for view in ["front_right", "front_left", "side_right"]:
			var eye := Vector3(5.8,3.2,-7.0) if view == "front_right" else (Vector3(-5.8,3.2,-7.0) if view == "front_left" else Vector3(8.0,2.5,-0.7))
			cam.global_position = eye
			cam.look_at(Vector3(0.0,1.25,0.0),Vector3.UP)
			cam.make_current()
			for frame in 18:
				await process_frame
			var path := out.path_join("%s_%s.png" % [pose[0],view])
			var image := root.get_viewport().get_texture().get_image()
			image.save_png(path)
			print("PLANE_FIT_IMAGE %s size=%s" % [path,image.get_size()])
	print("PLANE_FIT_SOURCE player=%s plane=%s" % [
		FileAccess.get_sha256("res://player/player.gd"),
		FileAccess.get_sha256("res://assets/v2/vehicles/airplane.glb")])
	quit(0)
