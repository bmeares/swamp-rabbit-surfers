# Deterministic native geometry review. Isolate XDG_DATA_HOME; use a real display.
extends SceneTree
var out := "res://../build/geometry-review/before"
var only := PackedStringArray()
func _initialize(): call_deferred("run")
func run():
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="): out=arg.trim_prefix("--out=")
		if arg.begins_with("--only="): only=arg.trim_prefix("--only=").split(",")
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(out))
	root.size=Vector2i(1280,800)
	var world: Node3D=load("res://world/world_builder.gd").new()
	world.force_quality="Low"
	root.add_child(world)
	print("REVIEW_WORLD_READY")
	var env:=WorldEnvironment.new()
	env.environment=Environment.new()
	env.environment.background_mode=Environment.BG_COLOR
	env.environment.background_color=Color("95bad2")
	env.environment.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color=Color.WHITE
	env.environment.ambient_light_energy=.7
	root.add_child(env)
	var sun:=DirectionalLight3D.new()
	sun.rotation_degrees=Vector3(-55,-35,0)
	sun.light_energy=1.2
	root.add_child(sun)
	var camera:=Camera3D.new()
	camera.far=2500
	camera.fov=65
	root.add_child(camera)
	camera.make_current()
	var views=[
		["eugenia_overview",Vector3(-48,30,-54),Vector3(-57,5,-96)],
		["eugenia_deck",Vector3(-88,6,-108),Vector3(-35,8,-89)],
		["falls_overview",Vector3(-80,75,220),Vector3(5,8,10)],
		["trail_falls",Vector3(-10,20,-10),Vector3(-38,3,-30)],
		["wyche",Vector3(-90,15,-160),Vector3(-61,9,-140)],
		["bohemian",Vector3(25,30,190),Vector3(108,20,118)],
		["cottage",Vector3(-85,17,125),Vector3(-113,13,97)],
		["court_square",Vector3(135,32,-365),Vector3(80,34,-400)],
	]
	for view in views:
		if not only.is_empty() and view[0] not in only: continue
		camera.position=view[1]
		camera.look_at(view[2])
		var at:=Vector2(view[2].x,view[2].z)
		world.terrain.cam.position=camera.position
		world.terrain.stream(at)
		world.stream([at],-1)
		for frame in 50:
			world.stream([at],30)
			await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(out.path_join(view[0]+".png"))
		print("GEOMETRY_VIEW ",view[0])
	quit()
