extends SceneTree
const WARM = preload("res://world/pipeline_warmup.gd")
var failures := 0
var checks := 0
var isolated_frames := 0
var observed_leak := false
var late: MeshInstance3D
var scene: Node3D
var external: Node3D
var source_mesh: MeshInstance3D
var previous: Camera3D
func _initialize(): call_deferred("run")
func check(ok: bool, label: String):
	checks += 1
	if not ok: failures += 1
	print("PIPELINE_HANDOFF %s %s" % ["PASS" if ok else "FAIL",label])
func mesh(parent: Node3D, at: Vector3, material: Material = null) -> MeshInstance3D:
	var item := MeshInstance3D.new()
	item.mesh = BoxMesh.new()
	item.material_override = material
	item.position = at
	parent.add_child(item)
	return item
func watch_frame():
	var warm := scene.get_node_or_null("PipelineWarmupCam/PipelineWarmup")
	if warm == null or warm.is_queued_for_deletion() or warm.get_child_count() == 0: return
	isolated_frames += 1
	observed_leak = observed_leak or not source_mesh.visible
	if not is_instance_valid(late):
		late = mesh(external,Vector3(1,0,-5))
		observed_leak = observed_leak or not late.visible
func run():
	scene = Node3D.new(); scene.name = "Fixture"; root.add_child(scene)
	external = Node3D.new(); external.name = "AutoloadGeometry"; root.add_child(external)
	previous = Camera3D.new(); scene.add_child(previous); previous.position = Vector3(0,2,6); previous.make_current()
	previous.far = 500; previous.near = .07; previous.fov = 63
	previous.environment = Environment.new(); previous.environment.background_mode = Environment.BG_COLOR
	previous.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	previous.environment.ambient_light_color = Color.WHITE
	previous.attributes = CameraAttributesPractical.new()
	var expected_environment := previous.environment
	var sun := DirectionalLight3D.new(); sun.shadow_enabled = true; scene.add_child(sun)
	source_mesh = mesh(scene,Vector3(0,0,-3))
	var hidden := Node3D.new(); hidden.visible = false; scene.add_child(hidden)
	var locally_visible := mesh(hidden,Vector3.ZERO)
	var locally_hidden := mesh(scene,Vector3.ZERO); locally_hidden.visible = false
	var sibling := mesh(external,Vector3.ZERO)
	var saved := WARM._isolate_geometry(root)
	check(not source_mesh.visible and not locally_visible.visible and not sibling.visible,"all locally visible geometry is isolated, including siblings and hidden-parent children")
	check(sun.visible and sun.shadow_enabled and previous.environment == expected_environment,"isolation preserves lights and environment")
	var retired := mesh(scene,Vector3.ZERO); WARM._isolate_node(retired,saved); retired.free()
	var samples := Node3D.new(); scene.add_child(samples)
	var sample := mesh(samples,Vector3.ZERO); WARM._isolate_node(sample,saved,samples)
	check(sample.visible,"sample descendants are exempt from streaming isolation")
	WARM._restore_geometry(saved)
	check(source_mesh.visible and locally_visible.visible and sibling.visible and not locally_hidden.visible and not hidden.visible,"restore preserves original local visibility and safely ignores streamed-out geometry")
	samples.free()
	var copied := Camera3D.new(); scene.add_child(copied); WARM._copy_camera_view(copied,previous)
	check(copied.global_transform == previous.global_transform and copied.environment == previous.environment and copied.attributes == previous.attributes and copied.far == previous.far and copied.near == previous.near and copied.fov == previous.fov and copied.cull_mask == previous.cull_mask,"warmup camera preserves actual pose, quality features, projection and draw range")
	copied.free()
	var scope := {"camera":previous,"radius":160.0}
	check(WARM._needed_for_start(source_mesh,scope),"current nearby surface is selected")
	check(not WARM._needed_for_start(locally_hidden,scope) and not WARM._needed_for_start(locally_visible,scope),"unrelated hidden geometry is excluded")
	var distant := mesh(scene,Vector3(900,0,-3))
	check(not WARM._needed_for_start(distant,scope),"unrelated distant geometry is excluded")
	var broad := BoxMesh.new(); broad.size = Vector3(2000,1,4); distant.mesh = broad
	check(WARM._needed_for_start(distant,scope),"large real surfaces are selected by world bounds despite distant origins")
	distant.mesh = BoxMesh.new(); distant.visibility_range_end = 8; distant.position = Vector3(0,0,-30)
	check(not WARM._needed_for_start(distant,scope),"a surface outside its actual visibility range is excluded")
	var event := Node3D.new(); scene.add_child(event); var future := mesh(event,Vector3(900,0,0)); future.visible = false
	scope.event = event
	check(WARM._needed_for_start(future,scope),"the current event's hidden later-phase effects are still prepared")
	var wardrobe := SubViewport.new(); wardrobe.own_world_3d = true; root.add_child(wardrobe)
	var portrait := Node3D.new(); wardrobe.add_child(portrait); var costume := mesh(portrait,Vector3.ZERO)
	check(not WARM._needed_for_start(costume,scope),"unrelated portrait World3Ds are excluded")
	var mat := StandardMaterial3D.new(); source_mesh.material_override = mat
	WARM._collect(source_mesh.get_parent()); var old_sig: String = WARM._mat_sig(mat)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	WARM._collect(source_mesh.get_parent())
	check(WARM._mat_sig(mat) != old_sig,"material feature signatures refresh between events")
	mat.transparency = BaseMaterial3D.TRANSPARENCY_DISABLED
	wardrobe.free(); distant.free(); event.free()
	if DisplayServer.get_name() != "headless" and RenderingServer.get_current_rendering_method() != "gl_compatibility":
		# Several genuine feature combinations exercise actual batch draws, late
		# streaming isolation, real-scene validation and the final camera handoff.
		for i in 16:
			var material := StandardMaterial3D.new()
			material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED if i % 2 else BaseMaterial3D.SHADING_MODE_PER_PIXEL
			material.vertex_color_use_as_albedo = bool(i & 2)
			material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA if i & 4 else BaseMaterial3D.TRANSPARENCY_DISABLED
			material.emission_enabled = bool(i & 8)
			mesh(scene,Vector3(i%4-2,0,-4-i/4),material)
		root.msaa_3d = Viewport.MSAA_4X
		root.disable_3d = true
		process_frame.connect(watch_frame)
		await WARM.run(self,scene,false)
		process_frame.disconnect(watch_frame)
		check(isolated_frames>0 and not observed_leak,"native actual-scene draws preserve real and newly streamed geometry")
		check(source_mesh.visible and is_instance_valid(late) and late.visible and not root.disable_3d,"real geometry and rendering are restored after native validation")
		check(root.get_camera_3d() == previous and previous.environment == expected_environment,"original camera and environment resume after native preparation")
	else:
		check(true,"native draw checks require a graphics renderer; structural checks remain active")
	external.free(); scene.free()
	print("PIPELINE_HANDOFF_RESULT checks=",checks," failures=",failures," isolated_frames=",isolated_frames)
	quit(1 if failures else 0)
