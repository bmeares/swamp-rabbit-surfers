extends Node
# One view of the real neighborhood serves every cottage window. Only the static city renders;
# outdoor simulation remains paused. Camera motion gives the windows the same parallax as the room.
var main: Node
var room: Node3D
var lot := Transform3D.IDENTITY
var viewport: SubViewport
var camera: Camera3D
var world: Node3D
var terrain: Node
var previous_camera: Camera3D
var updates := 0
var _timer := 0.0
var _signature := ""

func setup(host: Node, interior: Node3D, exterior: Transform3D):
	main = host
	room = interior
	lot = exterior
	# The modeled interior is a metre behind the exterior's lot origin.
	lot.origin += lot.basis * Vector3(0, main.get_node("Home").FL, -1.0)
	world = main.get_node_or_null("World")
	if world: world.visible = true
	viewport = SubViewport.new()
	viewport.name = "NeighborhoodView"
	viewport.world_3d = get_viewport().find_world_3d()
	viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	viewport.msaa_3d = Viewport.MSAA_DISABLED
	viewport.screen_space_aa = Viewport.SCREEN_SPACE_AA_DISABLED
	add_child(viewport)
	camera = Camera3D.new()
	camera.name = "WindowCamera"
	camera.far = 180.0
	viewport.add_child(camera)
	if main.get("env"): camera.environment = main.env.world_env.environment
	if world:
		terrain = world.get("terrain")
		if terrain and terrain.get("t3d"):
			previous_camera = terrain.t3d.get_camera()
			terrain.t3d.set_camera(camera)
	room.set_window_view(viewport.get_texture())
	update_view(true)

func mapped_pose(source: Transform3D) -> Transform3D:
	return lot * room.global_transform.affine_inverse() * source

func _process(dt: float):
	_timer -= dt
	if _timer <= 0.0:
		_timer = 1.0 / 30.0
		update_view()

func update_view(force := false):
	if not is_instance_valid(room) or not is_instance_valid(camera): return
	var source := main.get_viewport().get_camera_3d()
	if source == null: return
	var output := main.get_viewport().get_visible_rect().size
	var scale := minf(1.0, minf(960.0 / maxf(1.0, output.x), 600.0 / maxf(1.0, output.y)))
	var resolution := Vector2i(maxi(32, roundi(output.x * scale)), maxi(32, roundi(output.y * scale)))
	var pose := mapped_pose(source.global_transform)
	var minute := int(float(main.env.hour) * 60.0) if main.get("env") else 0
	var signature := str([pose, source.fov, source.h_offset, source.v_offset, resolution, minute])
	if not force and signature == _signature: return
	_signature = signature
	viewport.size = resolution
	camera.global_transform = pose
	camera.fov = source.fov
	camera.keep_aspect = source.keep_aspect
	camera.h_offset = source.h_offset
	camera.v_offset = source.v_offset
	camera.projection = source.projection
	camera.size = source.size
	viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
	updates += 1

func close():
	if terrain and terrain.get("t3d") and is_instance_valid(previous_camera): terrain.t3d.set_camera(previous_camera)
	var life = main.get("lifestyle") if main else null
	# Direct lifestyle.leave() already restored the city; do not hide it again on that path.
	if world and life and life.inside and life.paused_nodes.has(world): world.visible = false
	if viewport: viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	queue_free()
