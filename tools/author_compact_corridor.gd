extends SceneTree

const ROOT := "res://world/compact_chunks"

func _initialize() -> void:
	if not ("--write" in OS.get_cmdline_user_args() or OS.get_environment("SRS_ALLOW_DATA_WRITE") == "1"):  # b36 write gate (docs/TESTING.md)
		printerr("author_compact_corridor.gd: refusing to rewrite game/world/compact_chunks without `-- --write` or SRS_ALLOW_DATA_WRITE=1 (docs/TESTING.md)")
		quit(3)
		return
	call_deferred("_author")

func _own(node: Node, owner_node: Node) -> void:
	for child in node.get_children():
		child.owner = owner_node
		_own(child, owner_node)

func _chunk(id: Vector2i) -> Node3D:
	var path := "%s/chunk_%d_%d.tscn" % [ROOT, id.x, id.y]
	return (load(path) as PackedScene).instantiate() as Node3D

func _save(node: Node) -> void:
	_own(node, node)
	var packed := PackedScene.new()
	assert(packed.pack(node) == OK)
	assert(ResourceSaver.save(packed, "%s/%s.tscn" % [ROOT, node.name.to_lower()]) == OK)

func _box(parent: Node3D, name: String, pos: Vector3, size: Vector3, color: Color, collider := false) -> void:
	var mesh := BoxMesh.new()
	mesh.size = size
	var visual := MeshInstance3D.new()
	visual.name = name
	visual.mesh = mesh
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = 0.96
	visual.material_override = mat
	visual.position = pos
	parent.add_child(visual)
	if collider:
		var body := StaticBody3D.new()
		body.name = name + "Collision"
		body.position = pos
		var shape := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = size
		shape.shape = box
		body.add_child(shape)
		parent.add_child(body)

func _tree(parent: Node3D, pos: Vector3, scale := 1.0) -> void:
	var trunk := CylinderMesh.new()
	trunk.top_radius = 0.25 * scale
	trunk.bottom_radius = 0.42 * scale
	trunk.height = 3.4 * scale
	var t := MeshInstance3D.new()
	t.name = "AuthoredTreeTrunk"
	t.mesh = trunk
	t.position = pos + Vector3.UP * 1.7 * scale
	t.material_override = _mat(Color("#71533c"))
	parent.add_child(t)
	var crown := SphereMesh.new()
	crown.radius = 2.2 * scale
	crown.height = 4.3 * scale
	var c := MeshInstance3D.new()
	c.name = "AuthoredTreeCrown"
	c.mesh = crown
	c.position = pos + Vector3.UP * 4.0 * scale
	c.material_override = _mat(Color("#45663c"))
	parent.add_child(c)

func _mat(color: Color) -> Material:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = 0.92
	return m

func _author() -> void:
	var scenes: Dictionary = {}
	for x in range(-2, 3):
		for z in range(-3, 3):
			var id := Vector2i(x, z)
			var scene := _chunk(id)
			for child in scene.get_children():
				if child.name in ["Swamp Rabbit Trail", "Trail Connector", "Downtown Avenue", "Riverside Park Lawn", "Riverside Pond", "Riverside Walk", "Downtown Skyline", "Neighborhood House", "Neighborhood Road", "Sidewalk", "Low Curb"] or str(child.name).ends_with("Collision") or child.name in ["AuthoredTreeTrunk", "AuthoredTreeCrown"]:
					scene.remove_child(child)
					child.free()
				elif child is MeshInstance3D and (child.mesh is CylinderMesh or child.mesh is SphereMesh):
					var generated_trunk := child.mesh is CylinderMesh and ((child.mesh as CylinderMesh).height > 3.3 or (child.mesh as CylinderMesh).height < 2.99)
					var generated_crown := child.mesh is SphereMesh and ((child.mesh as SphereMesh).radius < 1.95 or (child.mesh as SphereMesh).radius > 2.1)
					if generated_trunk or generated_crown:
						scene.remove_child(child)
						child.free()
			scenes[id] = scene
	# Existing park, path and road surfaces receive colliders at their rendered top heights.
	for id in scenes:
		var scene: Node3D = scenes[id]
		for visual in scene.get_children():
			if not visual is MeshInstance3D or not visual.mesh is BoxMesh: continue
			if visual.name not in ["park lawn", "park path", "connected road", "trail west", "trail north", "trail south"]: continue
			var body := StaticBody3D.new()
			body.name = visual.name + "Collision"
			body.position = visual.position
			var shape := CollisionShape3D.new()
			var collision_box := BoxShape3D.new()
			collision_box.size = (visual.mesh as BoxMesh).size
			shape.shape = collision_box
			body.add_child(shape)
			scene.add_child(body)
	# Main trail spine runs the full north-south length and meets the park, downtown and neighborhood streets.
	for z in range(-3, 3):
		var at_z := float(z) * 128.0 + 64.0
		var id := Vector2i(-2, z)
		_box(scenes[id], "Swamp Rabbit Trail", Vector3(-220, 0.04, at_z), Vector3(5.5, 0.12, 128), Color("#d3c7a6"), true)
		for side in [-1.0, 1.0]:
			for offset in [22.0, 54.0, 86.0, 118.0]: _tree(scenes[id], Vector3(-220 + side * 9.0, 0, at_z - 64.0 + offset), 0.85)
	# Broad playable street links connect the trail spine to Falls Park and the downtown/neighborhood loops.
	for x in [-2, -1, 0, 1]:
		var at_x := float(x) * 128.0 + 64.0
		var id := Vector2i(x, -1)
		_box(scenes[id], "Trail Connector", Vector3(at_x, 0.04, -64), Vector3(128, 0.12, 5.5), Color("#c9b995"), true)
		var road_id := Vector2i(x, -2)
		_box(scenes[road_id], "Downtown Avenue", Vector3(at_x, 0.04, -192), Vector3(128, 0.16, 9.0), Color("#666c66"), true)
	# One recognizable second park destination at the far end of the connected city loop.
	var park: Node3D = scenes[Vector2i(1, -2)]
	park.set_meta("district", "Riverside Park")
	_box(park, "Riverside Park Lawn", Vector3(224, 0.015, -256), Vector3(112, 0.10, 112), Color("#63804b"), true)
	_box(park, "Riverside Pond", Vector3(224, -0.015, -256), Vector3(28, 0.08, 54), Color("#3b7775"))
	for z in [-300.0, -212.0]:
		_box(park, "Riverside Walk", Vector3(224, 0.08, z), Vector3(74, 0.14, 5), Color("#c9b995"), true)
	for x in [184.0, 264.0]:
		_box(park, "Riverside Walk", Vector3(x, 0.08, -256), Vector3(5, 0.14, 88), Color("#c9b995"), true)
	for x in [172.0, 276.0]:
		for z in [-304.0, -208.0]: _tree(park, Vector3(x, 0, z), 1.1)
	for x in [140.0, 180.0, 220.0, 260.0, 300.0]:
		var h := 20.0 + fmod(x / 20.0, 3.0) * 5.0
		var id := Vector2i(floori(x / 128.0), -2)
		_box(scenes[id], "Downtown Skyline", Vector3(x, h * 0.5, -270), Vector3(18, h, 20), Color("#777b70"))
	# Neighborhood blocks and their street loop continue beyond the original houses.
	for z in [64.0, 160.0, 256.0]:
		for x in [160.0, 224.0, 288.0]:
			var id := Vector2i(floori(x / 128.0), floori(z / 128.0))
			var house_h := 5.5 + float(int(x + z) % 3)
			_box(scenes[id], "Neighborhood House", Vector3(x, house_h * 0.5, z), Vector3(12, house_h, 10), [Color("#bcaa89"), Color("#9f7864"), Color("#c6bd9c")][int(x + z) % 3])
			_tree(scenes[id], Vector3(x + 9, 0, z + 6), 0.9)
	# Continuous sidewalks/low curbs on streets stay below the bike and ebike step clearance.
	for x in [128.0, 256.0]:
		var id := Vector2i(floori(x / 128.0), 1)
		_box(scenes[id], "Neighborhood Road", Vector3(x, 0.04, 192), Vector3(8, 0.16, 128), Color("#666c66"), true)
		for side in [-1.0, 1.0]:
			_box(scenes[id], "Sidewalk", Vector3(x + side * 5.0, 0.13, 192), Vector3(1.4, 0.10, 128), Color("#a69e8b"), true)
			_box(scenes[id], "Low Curb", Vector3(x + side * 4.1, 0.11, 192), Vector3(0.18, 0.06, 128), Color("#bdb5a3"), true)
	for xcell in [1, 2]:
		var id := Vector2i(xcell, 1)
		_box(scenes[id], "Neighborhood Cross Street", Vector3(float(xcell) * 128.0 + 64.0, 0.04, 192), Vector3(128, 0.16, 8), Color("#666c66"), true)
	for id in scenes:
		var node: Node3D = scenes[id]
		node.name = "Chunk_%d_%d" % [id.x, id.y]
		_save(node)
	print("COMPACT_CORRIDOR_AUTHORED chunks=%d" % scenes.size())
	quit()
