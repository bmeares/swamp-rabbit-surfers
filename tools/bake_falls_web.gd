# Export Godot's authored Falls District surfaces and exact walking triangles to the web.
extends SceneTree
func _initialize(): call_deferred("run")
func run():
	# Bake static geometry directly; title/loading UI and gameplay warm-up are
	# irrelevant here and can wait forever without a graphical viewport.
	var world: Node3D=load("res://world/world_builder.gd").new()
	world.force_quality="High"
	root.add_child(world)
	await process_frame
	var district: Node3D
	for child in world.get_children():
		if child.get_script() and child.get_script().resource_path == "res://world/falls_district.gd": district = child
	if district == null: quit(2); return
	# GLTF cannot encode Godot shaders; use a timber fallback for the shared
	# deck export instead of silently exporting it as white plastic.
	var bridge: MeshInstance3D=district.get_node_or_null("Eugenia_Duke_bridge_floor")
	if bridge:
		var timber:=StandardMaterial3D.new()
		timber.albedo_color=Color("756650")
		timber.roughness=.94
		bridge.material_override=timber
	for mesh in district.find_children("*","MeshInstance3D",true,false):
		if not mesh.visible: mesh.free()  # hidden collision helpers are not GLTF artwork
	var doc := GLTFDocument.new()
	var state := GLTFState.new()
	var err := doc.append_from_scene(district, state)
	if err != OK: quit(err); return
	err = doc.write_to_filesystem(state, "res://../assets-src/falls_district.glb")
	var surfaces := []
	for child in district.get_children():
		if not child is MeshInstance3D: continue
		if not (child.name.begins_with("falls_tier_concrete") or child.name.ends_with("_walks") or "floor" in child.name or "ramp" in child.name or "stepped_flight" in child.name or "promenade" in child.name): continue
		for si in child.mesh.get_surface_count():
			var a: Array = child.mesh.surface_get_arrays(si)
			var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
			var idx := PackedInt32Array()
			if a[Mesh.ARRAY_INDEX] != null: idx = a[Mesh.ARRAY_INDEX]
			else:
				idx.resize(v.size())
				for k in v.size(): idx[k] = k
			for i in range(0, idx.size(), 3):
				var triangle := []
				for j in 3:
					var q: Vector3 = child.global_transform * v[idx[i + j]]
					triangle.append([q.x,q.y,q.z])
				surfaces.append(triangle)
	# Native Unity decks and stairs use the same floor triangles in both engines.
	for lm in JSON.parse_string(FileAccess.get_file_as_string("res://data/landmarks.json")):
		if not str(lm.id).begins_with("unity_park_"): continue
		var scene: Node3D = load(world._model(lm)).instantiate()
		append_floors(scene, world._lm_xf(lm), surfaces)
		scene.free()
	FileAccess.open("res://../web3/public/data/falls_surfaces.json",FileAccess.WRITE).store_string(JSON.stringify({"triangles": surfaces, "ground": Array(world._falls_h), "origin": [district.falls.origin.x,district.falls.origin.y,district.falls.origin.z], "heading": -188.0}))
	load("res://../tools/bake_native_scenery.gd").bake(world)
	print("FALLS WEB BAKE triangles=",surfaces.size()," export=",err)
	quit(err)

func append_floors(node: Node3D, parent_xf: Transform3D, triangles: Array):
	var xf := parent_xf * node.transform
	if node is CollisionShape3D and node.shape is ConcavePolygonShape3D:
		var vertices: PackedVector3Array = node.shape.get_faces()
		for i in range(0, vertices.size(), 3):
			var a: Vector3 = xf * vertices[i]
			var b: Vector3 = xf * vertices[i+1]
			var c: Vector3 = xf * vertices[i+2]
			if absf((b-a).cross(c-a).normalized().y)<.45: continue
			triangles.append([[a.x,a.y,a.z],[b.x,b.y,b.z],[c.x,c.y,c.z]])
	for child in node.get_children():
		if child is Node3D: append_floors(child, xf, triangles)
