# Godot 4.8 --path game -s ../tools/check_trail_friends.gd -- /absolute/render/folder [species ...]
# Two scales, live animation samples, both mallard detail levels. Use an imported scratch game.
extends SceneTree

const CLIPS := {
	"swamp_rabbit": ["sit", "nibble", "hop", "run"],
	"grey_squirrel": ["sit", "run"],
	"mallard": ["float", "idle", "preen"],
	"mallard_hen": ["float", "idle", "preen"]
}
const PX := 400
var view := SubViewport.new()
var camera := Camera3D.new()
var floor_mesh := MeshInstance3D.new()
var mat := StandardMaterial3D.new()
var output: String
var wildlife: Node3D
var portraits := Image.create_empty(2 * PX, 2 * PX, false, Image.FORMAT_RGB8)
var trail := Image.create_empty(4 * 192, 192, false, Image.FORMAT_RGB8)


func _initialize():
	call_deferred("render")

func light_at(pos: Vector3, tint: Color, energy: float, shadows: bool):
	var light := DirectionalLight3D.new()
	view.add_child(light)
	light.look_at_from_position(pos, Vector3.ZERO)
	light.light_color = tint
	light.light_energy = energy
	light.shadow_enabled = shadows
	light.directional_shadow_max_distance = 10
	light.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	light.shadow_bias = 0.015
	light.shadow_normal_bias = 0.3

func render():
	var args := OS.get_cmdline_user_args()
	if args.is_empty():
		quit(2)
		return
	output = args[0]
	wildlife = load("res://world/wildlife.gd").new()
	DirAccess.make_dir_recursive_absolute(output)
	view.own_world_3d = true
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	view.msaa_3d = Viewport.MSAA_4X
	root.add_child(view)
	view.add_child(camera)
	camera.near = 0.02
	camera.environment = Environment.new()
	camera.environment.background_mode = Environment.BG_COLOR
	camera.environment.background_color = Color("f6e3c6")
	camera.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	camera.environment.ambient_light_color = Color("fff3e6")
	camera.environment.ambient_light_energy = 0.56
	light_at(Vector3(-3, 5, -4), Color("ffedd2"), 0.87, true)
	light_at(Vector3(2, 3, 4), Color("fff7de"), 0.53, false)
	view.add_child(floor_mesh)
	var ground := PlaneMesh.new()
	ground.size = Vector2(100, 100)
	floor_mesh.mesh = ground
	floor_mesh.material_override = mat
	var failures := 0
	for species in CLIPS:
		if args.size() > 1 and species not in args:
			continue
		for suffix in (["", "_lod1"] if species.begins_with("mallard") else [""]):
			if not await sheet(species, suffix):
				printerr("FAIL ", species, suffix)
				failures += 1
	if args.size() == 1:
		failures += int(portraits.save_png(output.path_join("friends.png")) != OK)
		failures += int(trail.save_png(output.path_join("trail.png")) != OK)
	wildlife.free()
	quit(failures)

func snap(target: Vector3, offset: Vector3, fov: float) -> Image:
	camera.fov = fov
	camera.look_at_from_position(target + offset, target)
	await process_frame
	await RenderingServer.frame_post_draw
	return view.get_texture().get_image()

func sheet(species: String, suffix: String) -> bool:
	# Use the game's pool constructor without building the full map.
	var instance: Dictionary = wildlife._spawn(species + suffix, {})
	var animal: Node3D = instance.node
	animal.reparent(view, false)
	animal.show()
	var player: AnimationPlayer = instance.anim
	if not player or animal.find_children("*", "CollisionObject3D", true, false):
		animal.free()
		return false
	var skeleton: Skeleton3D = animal.find_children("*", "Skeleton3D", true, false)[0]
	var mesh: ArrayMesh = animal.find_children("*", "MeshInstance3D", true, false)[0].mesh
	var tris := mesh.surface_get_array_index_len(0) / 3
	var good := mesh.get_surface_count() == 1 and tris <= (6000 if suffix == "" else 2400)
	var bird := species.begins_with("mallard")
	var rabbit := species == "swamp_rabbit"
	var base := output.path_join(species + suffix)
	floor_mesh.position.y = 0.085 if bird else 0.0
	mat.roughness = 1.0
	mat.albedo_color = Color("689e9e" if bird else "95af71")
	view.size = Vector2i(PX, PX)
	var clips: Array = CLIPS[species]
	var slot := CLIPS.keys().find(species)
	good = good and player.get_animation_list().size() == clips.size()
	good = good and skeleton.get_bone_count() == (14 if bird else (16 if rabbit else 19))
	good = good and animal.find_child("front_reference", true, false) != null
	var photo := Image.create_empty(4 * PX, clips.size() * PX, false, Image.FORMAT_RGB8)
	for row in clips.size():
		if not player.has_animation(clips[row]):
			return false
		wildlife._clip(instance, clips[row])
		player.advance(0.21)
		good = good and player.current_animation == clips[row]
		good = good and player.get_animation(clips[row]).loop_mode == Animation.LOOP_LINEAR
		if clips[row] == "hop":
			good = good and is_equal_approx(player.current_animation_length, 0.375)
		player.pause()
		var target := Vector3(0, 0.15 if rabbit else 0.22, -0.025 if bird else 0.0)
		var dist := 1.09 if rabbit else 1.65
		for i in 4:
			player.seek(player.current_animation_length * (0.11 + i * 0.24), true)
			var angle := deg_to_rad([0, 38, 87, 151][i] if row == 0 else [29, 85, 117, -58][i])
			var offset := Vector3(sin(angle), [0.25, 0.30, 0.24, 0.39][i], -cos(angle))
			var frame := await snap(target, offset * dist, 23)
			frame.convert(Image.FORMAT_RGB8)
			photo.blit_rect(frame, Rect2i(0, 0, PX, PX), Vector2i(i, row) * PX)
			if row == 0 and i == 1 and suffix.is_empty():
				portraits.blit_rect(frame, Rect2i(0, 0, PX, PX), Vector2i(slot % 2, slot / 2) * PX)
	good = good and photo.save_png(base + ".png") == OK
	view.size = Vector2i(960, 800)
	player.play(clips[0])
	player.pause()
	player.seek(0.4, true)
	if suffix.is_empty():
		var focus := Vector3(0, 0.19 if rabbit else (0.281 if bird else 0.249), -0.078)
		var close := await snap(focus, Vector3(0.39, 0.135, -0.59) * (1.0 if rabbit else 1.32), 22)
		good = good and close.save_png(base + "_portrait.png") == OK
	view.size = Vector2i(1920, 1080)
	var game := await snap(Vector3(0, 0.17, 0), Vector3(4.2, 1.58, -4.5), 70)
	var crop := game.get_region(Rect2i(864, 444, 192, 192))
	crop.convert(Image.FORMAT_RGB8)
	good = good and crop.save_png(base + "_game.png") == OK
	if suffix.is_empty():
		trail.blit_rect(crop, Rect2i(0, 0, 192, 192), Vector2i(slot * 192, 0))
	print(species, suffix, " | ", tris, " triangles | ", player.get_animation_list(), " | ", good)
	animal.free()
	return good
