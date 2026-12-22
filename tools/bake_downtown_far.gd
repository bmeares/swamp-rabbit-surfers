extends SceneTree
# Downtown from a distance. A 256 m tile that holds a December building (or leaves a City block out) cannot use the City's
# own merged far mesh: it drew one node per building, forty of them in some tiles, and built them all when the tile came
# into view. This bake makes one mesh of the tile's City blocks and one of its December buildings. Blocks under a hero
# facade stay out: the game adds those itself (world_builder.gd _dt_far_add).
# It also records each building's own wall colour and seed, so the boxes beyond (far_field.gd) match the building.
#   godot --headless --path game -s ../tools/bake_downtown_far.gd -- --write     about two minutes: it builds the city first
#   godot --headless --path game -s ../tools/bake_downtown_far.gd -- --check     only compares the record with its sources
const DIR := "res://assets/v3/downtown_far"
const RECORD := "res://data/downtown_far.json"
const CATALOG := "res://assets/v2/downtown/downtown_catalog.json"

class Clock:
	extends Node
	signal changed
	var hour := 12.0
class Host:
	extends Node3D
	var env: Node
	var wj: Dictionary = {}

func _initialize(): call_deferred("run")

func fail(message: String):
	push_error(message)
	quit(1)

func run():
	var args := OS.get_cmdline_user_args()
	if "--check" in args:
		_check()
		return
	if "--write" not in args and OS.get_environment("SRS_ALLOW_DATA_WRITE") != "1":
		fail("Generator requires --write; see docs/TESTING.md")
		return
	var host := Host.new()
	host.env = Clock.new()
	host.add_child(host.env)
	root.add_child(host)
	var world: Node = load("res://world/world_builder.gd").new()
	world.name = "World"
	world.async_boot = true
	world.force_quality = "Ultra"
	world.world_json = JSON.parse_string(FileAccess.get_file_as_string("res://data/world.json"))
	load("res://world/deck_clean.gd").clean(world.world_json)
	host.add_child(world)
	await world.build()  # only the finished city knows which blocks it leaves out
	world.set_process(false)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(DIR))
	var data := {"version": 1, "sources": {}, "tiles": {}, "looks": {}}
	var triangles := 0
	for k: Vector2i in world.dt_tiles:
		for b: Dictionary in world.dt_tiles[k].b:
			if not world.dt_skip.has(b.slug): data.looks[b.slug] = _look(world, b)
		if not world._dt_split(k): continue
		var plain := []
		var december := []
		for b: Dictionary in world.dt_tiles[k].b:
			if world.dt_far_apart(b): continue
			(december if world.dt_whole.has(b.slug) else plain).append(b)
		if plain.is_empty() and december.is_empty(): continue
		var tile := Node3D.new()
		tile.name = "far_%d_%d" % [k.x, k.y]
		for part: Array in [["city", plain], ["december", december]]:
			if part[1].is_empty(): continue
			var mesh := _merge(part[1])
			for i in mesh.get_surface_count(): triangles += mesh.surface_get_array_index_len(i) / 3
			var group := Node3D.new()
			group.name = part[0]
			tile.add_child(group)
			group.owner = tile
			var mi := MeshInstance3D.new()
			mi.mesh = mesh
			group.add_child(mi)
			mi.owner = tile
		var scene := PackedScene.new()
		scene.pack(tile)
		tile.free()
		var path := DIR.path_join("far_%d_%d.scn" % [k.x, k.y])
		if ResourceSaver.save(scene, path, ResourceSaver.FLAG_COMPRESS) != OK:
			fail("Could not save " + path)
			return
		for b: Dictionary in plain + december: data.sources[b.lod1] = FileAccess.get_md5(b.lod1)
		data.tiles["%d,%d" % [k.x, k.y]] = {"path": path, "md5": FileAccess.get_md5(path), "city": _slugs(plain), "december": _slugs(december)}
	var out := FileAccess.open(RECORD + ".tmp", FileAccess.WRITE)
	out.store_string(JSON.stringify(data, "", true) + "\n")
	out.close()
	DirAccess.rename_absolute(ProjectSettings.globalize_path(RECORD + ".tmp"), ProjectSettings.globalize_path(RECORD))
	print("DOWNTOWN_FAR_BAKE PASS tiles=%d looks=%d triangles=%d" % [data.tiles.size(), data.looks.size(), triangles])
	quit()

func _slugs(list: Array) -> Array:
	var out := list.map(func(b): return b.slug)
	out.sort()
	return out

# The wall colour and seed most of a City block's walls carry; a December building has its colour on record.
func _look(world: Node, b: Dictionary) -> Array:
	if world.dt_whole.has(b.slug): return [str(world.dt_whole[b.slug].colour).trim_prefix("#"), snappedf(fposmod(float(b.position[0]) * 0.113, 1.0), 0.00001)]
	var walls := {}
	var scene: Node3D = load(b.lod1).instantiate()
	for mi: MeshInstance3D in scene.find_children("*", "MeshInstance3D", true, false):
		for si in mi.mesh.get_surface_count():
			var a := mi.mesh.surface_get_arrays(si)
			var normals: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
			if not a[Mesh.ARRAY_COLOR] is PackedColorArray or not a[Mesh.ARRAY_TEX_UV] is PackedVector2Array: continue
			for i in normals.size():
				if absf(normals[i].y) > 0.5: continue
				var look := [(a[Mesh.ARRAY_COLOR][i] as Color).to_html(false), snappedf(fposmod(a[Mesh.ARRAY_TEX_UV][i].x, 1.0), 0.00001)]
				walls[look] = walls.get(look, 0) + 1
	scene.free()
	var best := ["b9b0a3", snappedf(fposmod(float(b.position[0]) * 0.113, 1.0), 0.00001)]
	var most := 0
	for look: Array in walls:
		if walls[look] > most:
			most = walls[look]
			best = look
	return best

# Every far mesh of these buildings in one surface, in world coordinates (the tile node stands at the origin).
func _merge(list: Array) -> ArrayMesh:
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var c := PackedColorArray()
	var u := PackedVector2Array()
	var w := PackedVector2Array()
	var ix := PackedInt32Array()
	for b: Dictionary in list:
		var scene: Node3D = load(b.lod1).instantiate()
		var at := Transform3D(Basis(), Vector3(b.position[0], b.position[1], b.position[2]))
		for mi: MeshInstance3D in scene.find_children("*", "MeshInstance3D", true, false):
			var xf := Transform3D()
			var up: Node = mi
			while up != scene and up is Node3D:
				xf = (up as Node3D).transform * xf
				up = up.get_parent()
			xf = at * scene.transform * xf
			for si in mi.mesh.get_surface_count():
				var a := mi.mesh.surface_get_arrays(si)
				var from := v.size()
				var count: int = a[Mesh.ARRAY_VERTEX].size()
				assert(a[Mesh.ARRAY_COLOR] is PackedColorArray and a[Mesh.ARRAY_TEX_UV] is PackedVector2Array and a[Mesh.ARRAY_TEX_UV2] is PackedVector2Array, "%s misses a vertex channel" % b.lod1)
				for i in count:
					v.append(xf * a[Mesh.ARRAY_VERTEX][i])
					n.append((xf.basis * a[Mesh.ARRAY_NORMAL][i]).normalized())
				c.append_array(a[Mesh.ARRAY_COLOR])
				u.append_array(a[Mesh.ARRAY_TEX_UV])
				w.append_array(a[Mesh.ARRAY_TEX_UV2])
				for i: int in (a[Mesh.ARRAY_INDEX] if a[Mesh.ARRAY_INDEX] is PackedInt32Array else PackedInt32Array(range(count))): ix.append(from + i)
		scene.free()
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = v
	arrays[Mesh.ARRAY_NORMAL] = n
	arrays[Mesh.ARRAY_COLOR] = c
	arrays[Mesh.ARRAY_TEX_UV] = u
	arrays[Mesh.ARRAY_TEX_UV2] = w
	arrays[Mesh.ARRAY_INDEX] = ix
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh

func _check():
	var data = JSON.parse_string(FileAccess.get_file_as_string(RECORD)) if FileAccess.file_exists(RECORD) else null
	if not data is Dictionary or data.get("version") != 1:
		fail("Missing far downtown; run bake_downtown_far.gd -- --write")
		return
	for path: String in data.sources:
		if FileAccess.get_md5(path) != data.sources[path]:
			fail("A building changed since the far downtown was baked: " + path)
			return
	for tile: String in data.tiles:
		if FileAccess.get_md5(data.tiles[tile].path) != data.tiles[tile].md5:
			fail("Far downtown tile differs from its record: " + tile)
			return
	print("DOWNTOWN_FAR_CHECK PASS tiles=%d" % data.tiles.size())
	quit()
