extends RefCounted
# Pipeline warm-up (build 3 playtest fix, rog GTX 970M: pipeline_compile hitches of 100-667 ms on a cold cache).
# Godot compiles a Vulkan pipeline the first time a (shader, vertex format, render pass) combination is drawn. The world's
# materials are built at run time, so the engine cannot precompile them at load. Behind the loading screen this walks the
# built world, picks one node per distinct material + vertex-format combination (MeshInstance3D and MultiMeshInstance3D:
# roads, buildings, trail atlas, crowd LOD, falls sheets and cascade, water, trees and impostors, props, vehicles, NPCs) and
# draws each once, sub-pixel small, 2 m in front of the camera for two frames, in batches. Then the game starts with the
# pipelines already built (and in the on-disk pipeline cache for the next launch).

const SCALE := 0.002       # sub-pixel: the draw is issued, almost nothing is shaded
const MOBILE_BUDGET_MS := 3000
const DESKTOP_BUDGET_MS := 45000

static func _log(tree: SceneTree, msg: String) -> void:
	print(msg)
	if tree.root.has_node("PerfTelemetry"):
		tree.root.get_node("PerfTelemetry").log_line(msg)   # flushed per line: survives a crash

static func _pipes() -> int:
	var n := 0
	for i in [RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_CANVAS, RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_MESH,
			RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_SURFACE, RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_DRAW,
			RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_SPECIALIZATION]:
		n += int(RenderingServer.get_rendering_info(i))
	return n

static func _pipe_counts() -> Dictionary:
	# Surface and mesh precompilation are queued in the background. A DRAW
	# increase means a required fallback was missed and rendering had to wait.
	return {
		"mesh": int(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_MESH)),
		"surface": int(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_SURFACE)),
		"draw": int(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_DRAW)),
		"specialization": int(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_SPECIALIZATION)),
	}

static func _isolate_node(node: Node, saved: Array, samples: Node = null) -> void:
	if node is GeometryInstance3D and node.visible and (samples == null or not samples.is_ancestor_of(node)):
		# Preserve local visibility, including geometry below a hidden parent.
		# Weak references also allow streaming to retire nodes while we prepare.
		saved.append(weakref(node))
		node.set_meta("party_warmup_visible",true)
		node.visible = false

static func _isolate_geometry(root: Node, samples: Node = null) -> Array:
	var saved: Array = []
	_isolate_node(root, saved, samples)
	for node in root.find_children("*", "GeometryInstance3D", true, false):
		_isolate_node(node, saved, samples)
	return saved

static func _restore_geometry(saved: Array) -> void:
	for ref: WeakRef in saved:
		var node = ref.get_ref()
		if is_instance_valid(node) and not node.is_queued_for_deletion():
			var lease: Dictionary=node.get_meta("party_race_visual_lease",{})
			var hidden: bool=lease.get("kind","")=="hide" and lease.get("owner") is WeakRef and is_instance_valid(lease.owner.get_ref())
			node.visible=not hidden
			node.remove_meta("party_warmup_visible")

static func _copy_camera_view(camera: Camera3D, previous: Camera3D) -> void:
	# Keep the real rendering features and viewing distance. A different camera
	# environment or MSAA configuration can invalidate precompiled pipelines.
	camera.global_transform = previous.global_transform
	camera.environment = previous.environment
	camera.attributes = previous.attributes
	camera.cull_mask = previous.cull_mask
	camera.projection = previous.projection
	camera.fov = previous.fov
	camera.size = previous.size
	camera.frustum_offset = previous.frustum_offset
	camera.keep_aspect = previous.keep_aspect
	camera.near = previous.near
	camera.far = previous.far

static func _needed_for_start(node: GeometryInstance3D, scope: Dictionary) -> bool:
	if scope.is_empty(): return true
	# Retain the complete prepared event, including effects revealed only on a
	# kick, launch or goal. Other hidden stages and portrait worlds are unrelated.
	var event: Node = scope.get("event")
	if is_instance_valid(event) and event.is_ancestor_of(node): return true
	var camera: Camera3D = scope.get("camera")
	if not is_instance_valid(camera): return true
	if not node.is_visible_in_tree() or node.get_world_3d() != camera.get_world_3d(): return false
	if (node.layers & camera.cull_mask) == 0: return false
	# Mesh origins can be kilometres from their actual surfaces (terrain and
	# merged city meshes). Measure the closest point of the transformed bounds.
	var bounds: AABB = node.global_transform * node.get_aabb()
	var delta := (camera.global_position - bounds.get_center()).abs() - bounds.size * .5
	var distance := Vector3(maxf(delta.x, 0.0), maxf(delta.y, 0.0), maxf(delta.z, 0.0)).length()
	if distance > float(scope.get("radius", 160.0)): return false
	if node.visibility_range_end > 0.0 and distance > node.visibility_range_end + node.visibility_range_end_margin: return false
	return true

# One record per distinct combination: [kind, node] (node = the first node found with it).
static var stats := {}
static var _prop_cache := {}

static func _storage_props(obj: Object, include_objects: bool) -> Array:
	var key := obj.get_class() + (":1" if include_objects else ":0")
	if _prop_cache.has(key):
		return _prop_cache[key]
	var props := []
	for p in obj.get_property_list():
		if not (p.usage & PROPERTY_USAGE_STORAGE):
			continue
		if p.type in [TYPE_BOOL, TYPE_INT]:
			if p.name != "render_priority":
				props.append([p.name, p.type, str(p.name.hash() % 1000)])
		elif include_objects and p.type == TYPE_OBJECT:
			props.append([p.name, p.type, str(p.name.hash() % 1000)])
	_prop_cache[key] = props
	return props

static func _collect_gather(root: Node, effects_only: bool) -> Array[Node]:
	var all: Array[Node] = []
	if not effects_only:
		all.append_array(root.find_children("*", "MultiMeshInstance3D", true, false))
		all.append_array(root.find_children("*", "MeshInstance3D", true, false))
	all.append_array(root.find_children("*", "Label3D", true, false))
	all.append_array(root.find_children("*", "Sprite3D", true, false))
	all.append_array(root.find_children("*", "GPUParticles3D", true, false))
	all.append_array(root.find_children("*", "CPUParticles3D", true, false))
	return all

static func _collect_node(n, scope: Dictionary, seen: Dictionary, out: Array) -> void:
	if not is_instance_valid(n) or not (n is GeometryInstance3D): return
	var node: GeometryInstance3D = n
	if not _needed_for_start(node, scope):
		stats.outside_start += 1
		return
	if node is GPUParticles3D or node is CPUParticles3D:
		var key: String = node.get_class() + ":"
		if node is GPUParticles3D:
			var gp := node as GPUParticles3D
			key += _mat_sig(gp.process_material)
			for pass_index in gp.draw_passes:
				var mesh: Mesh = gp.get("draw_pass_" + str(pass_index + 1))
				if mesh: key += _mesh_key(mesh, gp)
		else:
			var cp := node as CPUParticles3D
			if cp.mesh == null: return
			key += _mesh_key(cp.mesh, cp)
		if not seen.has(key):
			seen[key] = true
			out.append(["particles", {"node": node, "path": str(node.get_path())}])
	elif node is Label3D or node is Sprite3D:
		# Text creates its own internal mesh/material passes. It isn't a
		# MeshInstance3D, and proximity/gaze fades can keep every tag hidden
		# throughout a camera sweep. Key only on render-state properties that
		# change the shader/pipeline, not font_size, alignment or visibility.
		var key: String = "%s:%d:%d:%d:%d:%d:%d:%d:%d:%d:%d" % [
			node.get_class(), int(node.cast_shadow), int(node.gi_mode), int(node.get("billboard")),
			int(node.get("shaded")), int(node.get("double_sided")), int(node.get("no_depth_test")), int(node.get("fixed_size")),
			int(node.get("alpha_cut")), int(node.get("alpha_antialiasing_mode")), int(node.get("texture_filter")),
		]
		if node is Label3D:
			var lbl := node as Label3D
			key += ":%d:%d" % [int(lbl.outline_size > 0), lbl.font.get_instance_id() if lbl.font else 0]
		else:
			key += ":%d" % int((node as Sprite3D).transparent)
		if not seen.has(key):
			seen[key] = true
			out.append(["label" if node is Label3D else "sprite", {"node": node, "path": str(node.get_path())}])
	elif n is MultiMeshInstance3D:
		stats.mm += 1
		var mmi := n as MultiMeshInstance3D
		var mm := mmi.multimesh
		if mm == null or mm.mesh == null:
			stats.mm_nomesh += 1
			return
		if not _plain(mm.mesh):
			stats.mm_bones += 1
			return
		var k := "M" + str(mm.transform_format) + str(mm.use_colors) + str(mm.use_custom_data) + "/" + _mesh_key(mm.mesh, mmi)
		if not seen.has(k):
			seen[k] = true
			out.append(["mm", {"mesh": mm.mesh, "tf": mm.transform_format, "col": mm.use_colors, "cd": mm.use_custom_data,
				"mo": mmi.material_override, "ov": mmi.material_overlay, "cast": mmi.cast_shadow, "gi": mmi.gi_mode, "alpha": mmi.transparency, "so": [], "path": str(mmi.get_path())}])
	elif n is MeshInstance3D:
		stats.mi += 1
		var mi := n as MeshInstance3D
		if mi.mesh == null or mi.mesh.get_surface_count() == 0:
			stats.mi_nomesh += 1
			return
		if mi.skin != null:
			stats.mi_skin += 1
			return   # skinned / morphed meshes (the rider, NPCs) crashed the driver path when drawn without their skeleton
		if not _plain(mi.mesh):
			stats.mi_bones += 1
			stats[mi.mesh.get_class()] = int(stats.get(mi.mesh.get_class(), 0)) + 1
			return
		var k := "I" + str(mi.skin != null) + "/" + _mesh_key(mi.mesh, mi)
		if not seen.has(k):
			seen[k] = true
			var so := []
			for si in mi.mesh.get_surface_count():
				so.append(mi.get_surface_override_material(si))
			out.append(["mi", {"mesh": mi.mesh, "tf": 0, "col": false, "cd": false, "mo": mi.material_override,
				"ov": mi.material_overlay, "cast": mi.cast_shadow, "gi": mi.gi_mode, "alpha": mi.transparency, "so": so, "path": str(mi.get_path())}])

static func _collect(root: Node, tree: SceneTree = null, scope: Dictionary = {}, effects_only := false) -> Array:
	# Materials can change features between events; instance IDs alone do not
	# make their old shader signatures valid across multiple preparation runs.
	_sig_cache.clear()
	stats = {"mi": 0, "mm": 0, "mi_nomesh": 0, "mi_skin": 0, "mi_bones": 0, "mm_bones": 0, "mm_nomesh": 0, "outside_start": 0}
	var seen := {}
	var out: Array = []
	var all := _collect_gather(root, effects_only)
	for n in all:
		_collect_node(n, scope, seen, out)
	stats.nodes = all.size()
	return out

static func _collect_async(root: Node, tree: SceneTree, scope: Dictionary = {}, effects_only := false) -> Array:
	_sig_cache.clear()
	stats = {"mi": 0, "mm": 0, "mi_nomesh": 0, "mi_skin": 0, "mi_bones": 0, "mm_bones": 0, "mm_nomesh": 0, "outside_start": 0}
	var seen := {}
	var out: Array = []
	var all := _collect_gather(root, effects_only)
	var slice_us := Time.get_ticks_usec() + 16000
	for n in all:
		if not is_instance_valid(n):
			continue
		_collect_node(n, scope, seen, out)
		if Time.get_ticks_usec() >= slice_us:
			await tree.process_frame
			slice_us = Time.get_ticks_usec() + 16000
	stats.nodes = all.size()
	return out

# What decides a pipeline: the shader, the vertex format and the primitive. ShaderMaterials are keyed by their shader;
# BaseMaterial3Ds by their feature flags (bool / int / enum properties and which textures are set: the engine builds one
# shader per such combination), so a thousand tile materials collapse to a few dozen combinations.
static var _sig_cache := {}

static func _mat_sig(m: Material) -> String:
	if m == null:
		return "0"
	var id := m.get_instance_id()
	if _sig_cache.has(id):
		return _sig_cache[id]
	var s := ""
	if m is ShaderMaterial:
		var sh := (m as ShaderMaterial).shader
		s = "S" + str(sh.get_instance_id() if sh else 0)
	else:
		s = m.get_class()
		for entry in _storage_props(m, true):
			var v = m.get(entry[0])
			if entry[1] == TYPE_OBJECT:
				s += entry[2] + ":" + ("1" if v != null else "0") + ","
			else:
				s += entry[2] + ":" + str(v) + ","
	if m.next_pass != null:
		s += "+" + _mat_sig(m.next_pass)
	_sig_cache[id] = s
	return s

static func _plain(mesh: Mesh) -> bool:
	if not (mesh is ArrayMesh or mesh is PrimitiveMesh):
		return false   # ImmediateMesh and other dynamic meshes crashed the render path when copied here
	if not mesh is ArrayMesh:
		return true   # primitives carry no skin (and have no surface_get_format: "Nonexistent function" errors, b33)
	for i in mesh.get_surface_count():
		if mesh.surface_get_format(i) & (Mesh.ARRAY_FORMAT_BONES | Mesh.ARRAY_FORMAT_WEIGHTS):
			return false
	return true

static func _mesh_key(mesh: Mesh, gi: GeometryInstance3D) -> String:
	var s := str(gi.cast_shadow)+":"+str(gi.gi_mode)+":"+str(gi.transparency>0.0)+"/"+_mat_sig(gi.material_override) + "/" + _mat_sig(gi.material_overlay)
	for i in mesh.get_surface_count():
		var m: Material = null
		if gi is MeshInstance3D:
			m = (gi as MeshInstance3D).get_active_material(i)
		else:
			m = mesh.surface_get_material(i)
		if mesh is ArrayMesh:
			s += "|" + _mat_sig(m) + ":" + str(mesh.surface_get_format(i)) + ":" + str(mesh.surface_get_primitive_type(i))
		else:
			s += "|" + _mat_sig(m) + ":" + mesh.get_class()
	return s

static func _spawn(rec: Array, holder: Node3D, i: int) -> Node3D:
	var d: Dictionary = rec[1]
	var g: GeometryInstance3D
	if rec[0]=="particles":
		# Drawing a detached particle mesh misses the particle vertex format
		# and billboard passes. Use the emitter itself, without changing the
		# live weather, fountain or festival effect.
		g=d.node.duplicate(0) as GeometryInstance3D
		g.visible=true
		g.layers=1
		g.visibility_range_begin=0.0
		g.visibility_range_end=0.0
		g.local_coords=true
		g.amount=mini(g.amount,8)
		if g is GPUParticles3D: g.amount_ratio=1.0
		g.one_shot=false
		g.explosiveness=1.0
		g.preprocess=.3
		g.emitting=true
		g.custom_aabb=AABB(Vector3(-8,-8,-8),Vector3.ONE*16)
		g.scale=Vector3.ONE*.02
		g.position=Vector3(0,0,-2)
		holder.add_child(g)
		g.restart()
		return g
	elif rec[0] in ["label","sprite"]:
		g=d.node.duplicate(0) as GeometryInstance3D
		g.visible=true
		g.layers=1
		g.visibility_range_begin=0.0
		g.visibility_range_end=0.0
		g.transparency=0.0
		g.modulate.a=1.0
		if g is Label3D: g.outline_modulate.a=1.0
		g.custom_aabb=AABB(Vector3(-1,-1,-1),Vector3(2,2,2))
		g.scale=Vector3.ONE*SCALE
		g.position=Vector3((i%7-3)*.02,(i/7%4-2)*.02,-2.0)
		holder.add_child(g)
		return g
	elif rec[0] == "mm":
		var mm := MultiMesh.new()
		mm.transform_format = d.tf
		mm.use_colors = d.col
		mm.use_custom_data = d.cd
		mm.mesh = d.mesh
		mm.instance_count = 1
		if mm.transform_format == MultiMesh.TRANSFORM_3D:
			mm.set_instance_transform(0, Transform3D.IDENTITY)
		else:
			mm.set_instance_transform_2d(0, Transform2D.IDENTITY)
		if mm.use_colors:
			mm.set_instance_color(0, Color.WHITE)
		if mm.use_custom_data:
			mm.set_instance_custom_data(0, Color(0, 0, 0, 0))
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mm
		g = mmi
	else:
		var mi := MeshInstance3D.new()
		mi.mesh = d.mesh
		for s in d.so.size():
			if d.so[s] != null:
				mi.set_surface_override_material(s, d.so[s])
		g = mi
	g.material_override = d.mo
	g.material_overlay = d.ov
	g.cast_shadow = d.cast
	g.gi_mode = d.gi
	g.transparency = d.alpha
	g.custom_aabb = AABB(Vector3(-1, -1, -1), Vector3(2, 2, 2))  # never culled by a huge or empty box
	g.scale = Vector3.ONE * SCALE
	g.position = Vector3((i % 7 - 3) * 0.02, (i / 7 % 4 - 2) * 0.02, -2.0)
	holder.add_child(g)
	return g

static func _run_party_scene(tree: SceneTree, root: Node) -> void:
	var t0 := Time.get_ticks_msec()
	var p0 := _pipes()
	var counts0 := _pipe_counts()
	var viewport := root.get_viewport()
	var previous := viewport.get_camera_3d()
	viewport.disable_3d = true
	var camera := Camera3D.new()
	camera.name = &"PipelineWarmupCam"
	root.add_child(camera)
	if is_instance_valid(previous): _copy_camera_view(camera, previous)
	camera.make_current()
	var origin := camera.global_transform
	var scope := {"camera": camera, "event": root.get_node_or_null("Party/PartyCourse"), "radius": 160.0}
	# Godot4.8 precompiles the exact real MeshInstance/MultiMesh surface and
	# vertex formats, including occluded surfaces. Drawing detached copies
	# adds new variants and dozens of render frames without preparing the real
	# skinned riders, terrain or shadows. Draw those actual scene passes below.
	# Hidden text/sprites and particle emission still need explicit activation;
	# keep their nonmutating copies alive throughout the complete camera tour.
	var effects := _collect(tree.root, tree, scope, true)
	var holder := Node3D.new()
	holder.name = &"PipelineWarmup"
	camera.add_child(holder)
	for index in effects.size(): _spawn(effects[index], holder, index)
	_log(tree, "WARMUP actual_scene effects=" + str(effects.size()) + " collected_ms=" + str(Time.get_ticks_msec() - t0))
	viewport.disable_3d = false
	# Main has already constructed the first event, all selected rider looks,
	# lights and the actual environment behind its loading cover. Each awaited
	# post-draw completes one real view with the real projection and quality.
	# Eight45degree steps cover360degrees even with a narrow rider camera.
	for heading in 8:
		camera.global_transform = Transform3D(Basis(Vector3.UP, heading * TAU / 8.0) * origin.basis, origin.origin)
		await RenderingServer.frame_post_draw
	holder.queue_free()
	camera.queue_free()
	if is_instance_valid(previous): previous.make_current()
	# Validate the view handed to the player too. A completed real draw has
	# waited for every fallback pipeline it needs; SPECIALIZATION jobs improve
	# those pipelines in the background. Their counters are not a readiness
	# fence, so a750ms quiet timer only delays a scene that can already render.
	await RenderingServer.frame_post_draw
	var counts := _pipe_counts()
	for key in counts: counts[key] -= counts0[key]
	_log(tree, "WARMUP method=actual_scene combos=" + str(effects.size()) + " drawn=" + str(effects.size()) + " validated_views=8 handoff_views=1 pipelines_compiled=" + str(_pipes() - p0) + " sources=" + str(counts) + " ms=" + str(Time.get_ticks_msec() - t0))

# Awaited by main.gd behind the loading screen. No-op without a renderer.
static func run(tree: SceneTree, root: Node, prepare_story_stage := true, progress := Callable()) -> void:
	if DisplayServer.get_name() == "headless" or root == null or OS.has_feature("web") or RenderingServer.get_current_rendering_method() == "gl_compatibility":  # web: WebGL compiles in the browser, ~16 s wasted
		return
	if not prepare_story_stage and not OS.has_feature("mobile"):
		await _run_party_scene(tree, root)
		return
	var party := not prepare_story_stage
	var viewport := root.get_viewport()
	var prev := viewport.get_camera_3d()   # the warm-up looks through its own camera, then hands the view back
	# Party hands off with 3D still disabled. Hide actual geometry before the
	# first await: a full-city draw here used to consume the complete deadline
	# in one frame, with zero samples prepared. Keep lights and environment at
	# their real quality; hidden surfaces may still precompile asynchronously.
	if party: viewport.disable_3d = true
	var saved: Array = []
	var cam := Camera3D.new()
	cam.name = &"PipelineWarmupCam"
	root.add_child(cam)
	# The streaming world follows the active camera. Keep warm-up at the rider
	# instead of briefly loading a second region around the origin.
	if is_instance_valid(prev): _copy_camera_view(cam, prev)
	# Keep the city out of a fresh Free Play camera until the small samples
	# have drawn. No visibility changes to streamed or game-owned nodes.
	var sample_layer := 1 << 19
	var isolate_view: bool = prepare_story_stage and root.has_method("free_play") and root.free_play() and not OS.has_feature("mobile")
	var city_mask := cam.cull_mask
	if isolate_view: cam.cull_mask = sample_layer
	cam.make_current()
	var t0 := Time.get_ticks_msec()
	var mobile := OS.has_feature("mobile")
	var deadline := t0 + (MOBILE_BUDGET_MS if mobile else DESKTOP_BUDGET_MS)
	var p0 := _pipes()
	var counts0 := _pipe_counts()
	_log(tree, "WARMUP collect start")
	# The first Main Street ride crosses TD Stage's player-distance build
	# threshold. A camera sweep alone never creates its materials, leaving a
	# synchronous construction + shader compilation stall after loading.
	var stage := root.get_node_or_null("TdStage")
	if prepare_story_stage and not mobile and stage and stage.has_method("show_transform"):
		stage.show_transform()
	var street_world := root.get_node_or_null("World")
	if prepare_story_stage and street_world:
		await preload("res://world/story_pipeline_warmup.gd").run(tree, root, street_world, cam)
	# Pause distant tile streaming during warmup so collect and sample batches do
	# not compete with 24 ms pump frames or free tiles mid-collection.
	var saved_budget := -1.0
	if is_instance_valid(street_world) and "pump_budget_ms" in street_world:
		saved_budget = float(street_world.pump_budget_ms)
		street_world.pump_budget_ms = 0.0
	# Keep 3D disabled during CPU node collection so full Forward+ passes do not
	# run on empty frames before the first sample batch.
	viewport.disable_3d = true
	# Crowd, weather and seasonal effects are autoloads beside Main.
	var scope := {"camera": cam, "event": root.get_node_or_null("Party/PartyCourse"), "radius": 160.0} if party else {}
	var recs := await _collect_async(tree.root, tree, scope)
	if party: saved = _isolate_geometry(tree.root)
	_log(tree, "WARMUP stats " + str(stats))
	var wn := root.get_node_or_null("World")
	if wn:
		var tiles := 0
		var tn := 0
		for c in wn.get_children():
			if str(c.name).begins_with("tile_") or str(c.name).begins_with("freed_"):
				tiles += 1
				tn += c.get_child_count()
				if tiles <= 2:
					var h := {}
					for cc in c.get_children():
						h[cc.get_class()] = int(h.get(cc.get_class(), 0)) + 1
					_log(tree, "WARMUP tile " + str(c.name) + " " + str(h) + " first=" + str(c.get_child(0).name if c.get_child_count() else ""))
		_log(tree, "WARMUP world children=" + str(wn.get_child_count()) + " tiles=" + str(tiles) + " tile_children=" + str(tn))
	_log(tree, "WARMUP collected " + str(recs.size()) + " combos in " + str(Time.get_ticks_msec() - t0) + " ms")
	var holder := Node3D.new()
	holder.name = &"PipelineWarmup"
	cam.add_child(holder)   # _collect skips it by name
	# Streamed geometry created during preparation stays isolated as well.
	var on_added := func(node: Node): _isolate_node(node, saved, holder)
	if party: tree.node_added.connect(on_added)
	var done := 0
	var batch := 16   # adaptive: a batch that took over 250 ms halves, under 60 ms doubles (the loading screen keeps animating)
	# Camera/holder setup can itself compile pipelines. Previously that spent
	# the entire deadline and the loop warmed zero combinations on a cold GPU.

	# Desktop Party prepares every representative before revealing gameplay.
	# A cold driver taking longer than the budget must not turn into a missed
	# sample and another synchronous freeze on the first kick or swing.
	var complete_samples := party and not mobile
	while done < recs.size() and (complete_samples or Time.get_ticks_msec() < deadline):
		var tb := Time.get_ticks_msec()
		var nodes: Array[Node3D] = []
		for j in mini(batch, recs.size() - done):
			var r: Array = recs[done + j]
			if OS.get_environment("SRS_WARM_TRACE") != "":
				_log(tree, "WARMUP spawn " + str(done + j) + " " + str(r[0]) + " " + str(r[1].path))
			if r[0] in ["particles", "label", "sprite"] and not is_instance_valid(r[1].get("node")):
				continue
			var sample := _spawn(r, holder, j) as GeometryInstance3D
			if isolate_view: sample.layers = sample_layer
			nodes.append(sample)
		done += mini(batch, recs.size() - done)
		viewport.disable_3d = false
		await tree.process_frame
		await RenderingServer.frame_post_draw
		for g in nodes:
			g.queue_free()
		if progress.is_valid(): progress.call(.8*done/recs.size())
		var dt := Time.get_ticks_msec() - tb
		_log(tree, "WARMUP " + str(done) + "/" + str(recs.size()) + " batch_ms " + str(dt) + " pipes " + str(_pipes() - p0) + " sources=" + str(_pipe_counts()))
		batch = clampi(batch / 2 if dt > 250 else (batch * 2 if dt < 60 else batch), 2, 48)
	holder.queue_free()
	if isolate_view: cam.cull_mask = city_mask
	if party:
		tree.node_added.disconnect(on_added)
		_restore_geometry(saved)
		_log(tree, "WARMUP restored_geometry=" + str(saved.size()) + " sources=" + str(_pipe_counts()))
	viewport.disable_3d = false
	# Detached samples cannot cover skinned actors, shadows and GI. Render the
	# actual city in every direction while the loading screen still covers it.
	var origin := cam.global_transform
	var headings := 2 if mobile else 8
	var validated := 0
	for heading in headings:
		if not complete_samples and Time.get_ticks_msec() >= deadline: break
		cam.global_transform = Transform3D(Basis(Vector3.UP, heading * TAU / headings) * origin.basis, origin.origin)
		await RenderingServer.frame_post_draw
		validated += 1
		if progress.is_valid(): progress.call(.8 + .2*validated/headings)
	# Completed real views have already waited for every fallback pipeline they
	# need; background SPECIALIZATION jobs improve pipelines asynchronously and
	# do not require a 750 ms quiet-timer stall before revealing gameplay.
	cam.queue_free()
	if prev != null and is_instance_valid(prev):
		prev.make_current()
		await RenderingServer.frame_post_draw
	if saved_budget >= 0.0 and is_instance_valid(street_world) and "pump_budget_ms" in street_world:
		street_world.pump_budget_ms = saved_budget
	var counts := _pipe_counts()
	for key in counts: counts[key] -= counts0[key]
	var msg := "WARMUP combos=" + str(recs.size()) + " drawn=" + str(done) + " validated_views=" + str(validated) + " pipelines_compiled=" + str(_pipes() - p0) + " sources=" + str(counts) + " ms=" + str(Time.get_ticks_msec() - t0)
	_log(tree, msg)
