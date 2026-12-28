extends SceneTree
## Render the terrain in isolation. In particular, exercise the first draw on
## Mesa software Vulkan, where Terrain3D crashed in the generated shader code.
## With a display use godot --path game -s ../tools/check_terrain_draw.gd
func _initialize(): run.call_deferred()

func run():
	var driver := RenderingServer.get_current_rendering_driver_name()
	var device := RenderingServer.get_video_adapter_name()
	var headless := DisplayServer.get_name() == "headless"
	var camera := Camera3D.new()
	var origin := Vector2(-1117.2, -708.7)
	camera.position = Vector3(origin.x,20.,origin.y)
	camera.rotation.x = -.65
	root.add_child(camera)
	var terrain = load("res://world/terrain.gd").new(true)
	terrain.radius = 2250.
	terrain.focus0 = origin
	root.add_child(terrain)
	for i in 15: await process_frame
	if not headless: await RenderingServer.frame_post_draw
	var software := driver == "vulkan" and "llvmpipe" in device.to_lower()
	var ok: bool = terrain.has_node("WebTerrain") and terrain.t3d == null if software else terrain.t3d != null
	print("TERRAIN DRAW ", "PASS" if ok else "FAIL", " ",driver," ",device," native=", terrain.t3d != null)
	quit(0 if ok else 1)
