extends SceneTree
## Supplement simplified hulls using the street faces of the detailed December models.
## Run with Godot 4.8 stable, --headless --path game -s ../tools/bake_storefront_walls.gd -- --write
## Omit --write to check the committed data.
const PATH := "res://data/storefront_walls.json"
const LAYER := 128
const SAMPLE := .6

func _initialize(): run.call_deferred()

func run():
	for child in root.get_children(): child.process_mode = Node.PROCESS_MODE_DISABLED
	var world = load("res://world/world_builder.gd").new()
	world.async_boot = true
	root.add_child(world)
	world.set_process(false)
	world.set_physics_process(false)
	world.terrain = load("res://world/terrain.gd").new(true)
	world._dt_load()
	var data := {}
	var count := 0
	for b in world.dt_list:
		if b.kind != "building" or world.dt_skip.has(b.slug): continue
		# The high sidewalk on this hillside lot is above the usual survey skirt.
		if not world.dt_whole.has(b.slug) and b.slug != "dt_p1089_m1012": continue
		var model = world._dt_scene(b.path).instantiate()
		world.add_child(model)
		model.position = Vector3(b.position[0], b.position[1], b.position[2])
		for mesh in model.find_children("*", "MeshInstance3D", true, false):
			if not mesh.mesh: continue
			var body := StaticBody3D.new()
			body.collision_layer = LAYER
			var col := CollisionShape3D.new()
			col.shape = mesh.mesh.create_trimesh_shape()
			col.shape.backface_collision = true
			body.add_child(col)
			mesh.add_child(body)
		await physics_frame
		# Use only the main footprint. Additional rings can describe rooftop equipment.
		var ring := PackedVector2Array()
		for pt in b.footprint[0]: ring.append(Vector2(pt[0], pt[1]))
		var walls := []
		for i in ring.size():
			measure(world.terrain, ring[i-1], ring[i], i, walls)
		model.free()
		if walls.size():
			data[b.slug] = walls
			count += walls.size()
	var result := JSON.stringify(data, "", true) + "\n"
	print("STOREFRONTS buildings=", data.size(), " wall strips=", count)
	if data.is_empty():
		quit(1)
		return
	if "--write" in OS.get_cmdline_user_args():
		var out := FileAccess.open(PATH, FileAccess.WRITE)
		out.store_string(result)
		out.close()
	world.terrain.free()
	world.free()
	quit(0 if result == FileAccess.get_file_as_string(PATH) else 1)

# Store consecutive, verified spans as [edge, start, end, divisions, minimum ground,
# maximum ground]. Three heights rule out paving, railings and overhead details.
func measure(terrain, a: Vector2, b: Vector2, edge: int, walls: Array):
	if a.distance_to(b) < .5: return
	var n := ceili(a.distance_to(b) / SAMPLE)
	var normal := (b-a).orthogonal().normalized()
	var delta := Vector3(normal.x, 0, normal.y) * .32
	var first := -1
	var lo := INF
	var hi := -INF
	for i in n+1:
		if i < n:
			var p := a.lerp(b, (i+.5)/n)
			var y: float = terrain.height(p.x, p.y)
			var at := Vector3(p.x, y, p.y)
			if face(at + Vector3.UP * .7, delta) and face(at + Vector3.UP * .95, delta) and face(at + Vector3.UP * 1.35, delta):
				if first < 0: first = i
				lo = minf(lo, y)
				hi = maxf(hi, y)
				continue
		if first >= 0:
			walls.append([edge, first, i, n, floori(lo), ceili(hi)])
			first = -1
			lo = INF
			hi = -INF

func face(p: Vector3, delta: Vector3) -> bool:
	var query := PhysicsRayQueryParameters3D.create(p + delta, p - delta, LAYER)
	var hit := root.world_3d.direct_space_state.intersect_ray(query)
	return not hit.is_empty() and absf(hit.normal.y) < .25
