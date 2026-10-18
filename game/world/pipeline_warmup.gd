extends RefCounted
# Pipeline warm-up (build 3 playtest fix, rog GTX 970M: pipeline_compile hitches of 100-667 ms on a cold cache).
# Godot compiles a Vulkan pipeline the first time a (shader, vertex format, render pass) combination is drawn. The world's
# materials are built at run time, so the engine cannot precompile them at load. Behind the loading screen this walks the
# built world, picks one node per distinct material + vertex-format combination (MeshInstance3D and MultiMeshInstance3D:
# roads, buildings, trail atlas, crowd LOD, falls sheets and cascade, water, trees and impostors, props, vehicles, NPCs) and
# draws each once, sub-pixel small, 2 m in front of the camera for two frames, in batches. Then the game starts with the
# pipelines already built (and in the on-disk pipeline cache for the next launch).

const MAX_SEC := 3.0      # drawing budget, after collection and camera setup
const SCALE := 0.002       # sub-pixel: the draw is issued, almost nothing is shaded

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

# One record per distinct combination: [kind, node] (node = the first node found with it).
static var stats := {}
static func _collect(root: Node, tree: SceneTree = null) -> Array:
	stats = {"mi": 0, "mm": 0, "mi_nomesh": 0, "mi_skin": 0, "mi_bones": 0, "mm_bones": 0, "mm_nomesh": 0}
	var seen := {}
	var out: Array = []
	var all: Array[Node] = root.find_children("*", "MultiMeshInstance3D", true, false)
	all.append_array(root.find_children("*", "MeshInstance3D", true, false))
	var cnt := all.size()
	for n in all:
		if n is MultiMeshInstance3D:
			stats.mm += 1
			var mmi := n as MultiMeshInstance3D
			var mm := mmi.multimesh
			if mm == null or mm.mesh == null:
				stats.mm_nomesh += 1
				continue
			if not _plain(mm.mesh):
				stats.mm_bones += 1
				continue
			var k := "M" + str(mm.transform_format) + str(mm.use_colors) + str(mm.use_custom_data) + "/" + _mesh_key(mm.mesh, mmi)
			if not seen.has(k):
				seen[k] = true
				out.append(["mm", {"mesh": mm.mesh, "tf": mm.transform_format, "col": mm.use_colors, "cd": mm.use_custom_data,
					"mo": mmi.material_override, "ov": mmi.material_overlay, "cast": mmi.cast_shadow, "so": [], "path": str(mmi.get_path())}])
		elif n is MeshInstance3D:
			stats.mi += 1
			var mi := n as MeshInstance3D
			if mi.mesh == null or mi.mesh.get_surface_count() == 0:
				stats.mi_nomesh += 1
				continue
			if mi.skin != null:
				stats.mi_skin += 1
				continue   # skinned / morphed meshes (the rider, NPCs) crashed the driver path when drawn without their skeleton
			if not _plain(mi.mesh):
				stats.mi_bones += 1
				stats[mi.mesh.get_class()] = int(stats.get(mi.mesh.get_class(), 0)) + 1
				continue
			var k := "I" + str(mi.skin != null) + "/" + _mesh_key(mi.mesh, mi)
			if not seen.has(k):
				seen[k] = true
				var so := []
				for si in mi.mesh.get_surface_count():
					so.append(mi.get_surface_override_material(si))
				out.append(["mi", {"mesh": mi.mesh, "tf": 0, "col": false, "cd": false, "mo": mi.material_override,
					"ov": mi.material_overlay, "cast": mi.cast_shadow, "so": so, "path": str(mi.get_path())}])
	stats.nodes = cnt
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
		for p in m.get_property_list():
			if not (p.usage & PROPERTY_USAGE_STORAGE):
				continue
			var v = m.get(p.name)
			match p.type:
				TYPE_BOOL, TYPE_INT:
					if p.name != "render_priority":
						s += str(p.name.hash() % 1000) + ":" + str(v) + ","
				TYPE_OBJECT:
					s += str(p.name.hash() % 1000) + ":" + ("1" if v != null else "0") + ","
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
	var s := _mat_sig(gi.material_override) + "/" + _mat_sig(gi.material_overlay)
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
	if rec[0] == "mm":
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
	g.custom_aabb = AABB(Vector3(-1, -1, -1), Vector3(2, 2, 2))  # never culled by a huge or empty box
	g.scale = Vector3.ONE * SCALE
	g.position = Vector3((i % 7 - 3) * 0.02, (i / 7 % 4 - 2) * 0.02, -2.0)
	holder.add_child(g)
	return g

# Awaited by main.gd behind the loading screen. No-op without a renderer.
static func run(tree: SceneTree, root: Node) -> void:
	if DisplayServer.get_name() == "headless" or root == null or OS.has_feature("web") or RenderingServer.get_current_rendering_method() == "gl_compatibility":  # web: WebGL compiles in the browser, ~16 s wasted
		return
	var prev := root.get_viewport().get_camera_3d()   # the warm-up looks through its own camera, then hands the view back
	var cam := Camera3D.new()
	cam.name = &"PipelineWarmupCam"
	root.add_child(cam)
	# The streaming world follows the active camera. Keep warm-up at the rider
	# instead of briefly loading a second region around the origin.
	if is_instance_valid(prev): cam.global_transform = prev.global_transform
	cam.make_current()
	var t0 := Time.get_ticks_msec()
	var p0 := _pipes()
	_log(tree, "WARMUP collect start")
	var recs := _collect(root, tree)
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
	var done := 0
	var batch := 8   # adaptive: a batch that took over 300 ms halves, under 60 ms doubles (the loading screen keeps animating)
	# Camera/holder setup can itself compile pipelines. Previously that spent
	# the entire deadline and the loop warmed zero combinations on a cold GPU.
	var draw_start := Time.get_ticks_msec()
	while done < recs.size() and (done == 0 or Time.get_ticks_msec() - draw_start < MAX_SEC * 1000.0):
		var tb := Time.get_ticks_msec()
		var nodes: Array[Node3D] = []
		for j in mini(batch, recs.size() - done):
			var r: Array = recs[done + j]
			if OS.get_environment("SRS_WARM_TRACE") != "":
				_log(tree, "WARMUP spawn " + str(done + j) + " " + str(r[0]) + " " + str(r[1].path) + " " + str(r[1].mesh.resource_path))
			nodes.append(_spawn(r, holder, j))
		done += nodes.size()
		await tree.process_frame
		await tree.process_frame
		for g in nodes:
			g.queue_free()
		var dt := Time.get_ticks_msec() - tb
		_log(tree, "WARMUP " + str(done) + "/" + str(recs.size()) + " batch_ms " + str(dt) + " pipes " + str(_pipes() - p0))
		batch = clampi(batch / 2 if dt > 300 else (batch * 2 if dt < 60 else batch), 2, 48)
	holder.queue_free()
	await tree.process_frame
	cam.queue_free()
	if prev != null and is_instance_valid(prev):
		prev.make_current()
	var msg := "WARMUP combos=" + str(recs.size()) + " drawn=" + str(done) + " pipelines_compiled=" + str(_pipes() - p0) + " ms=" + str(Time.get_ticks_msec() - t0)
	_log(tree, msg)
