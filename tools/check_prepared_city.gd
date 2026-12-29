extends SceneTree
# Verify serialized scenes preserve the reference runtime geometry and collision.
const ARENA = preload("res://world/wellness_arena.gd")
func _initialize(): call_deferred("run")
func run():
	var world: Node=load("res://world/world_builder.gd").new(); world._dt_load()
	var manifest: Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://data/prepared_city.json"))
	var checked:=0
	var arena_checked := false
	for source: String in manifest.scenes:
		var slug:=source.get_file().get_basename().trim_suffix("_lod1")
		var records: Array=world.dt_list.filter(func(b): return b.slug==slug)
		if records.size()!=1: fail("Missing catalog entry "+source); return
		var reference: Node3D=load(source).instantiate()
		if slug == ARENA.SLUG:
			if source != records[0].path or not manifest.scenes[source].get("native_only",false):
				fail("Unexpected arena LOD or platform: "+source); return
			ARENA.prepare(records[0],reference)
			arena_checked = true
		else: world._dt_hero_inset(records[0],reference)
		var prepared: Node3D=load(manifest.scenes[source].path).instantiate()
		if not prepared.get_meta("wellness_arena" if slug == ARENA.SLUG else "hero_inset",false): fail("Lost preparation metadata "+source); return
		for type in ["MeshInstance3D","CollisionShape3D"]:
			var before:=reference.find_children("*",type,true,false)
			var after:=prepared.find_children("*",type,true,false)
			if before.size()!=after.size(): fail("Lost nodes "+source); return
			for i in before.size():
				if reference.get_path_to(before[i])!=prepared.get_path_to(after[i]) or before[i].transform!=after[i].transform:
					fail("Changed node placement "+source); return
				if type=="MeshInstance3D":
					var a: Mesh=before[i].mesh; var b: Mesh=after[i].mesh
					if a.get_surface_count()!=b.get_surface_count(): fail("Lost surfaces "+source); return
					for si in a.get_surface_count():
						if hash(a.surface_get_arrays(si))!=hash(b.surface_get_arrays(si)): fail("Changed geometry "+source); return
				else:
					if before[i].shape.get_class()!=after[i].shape.get_class() or before[i].disabled!=after[i].disabled:
						fail("Changed collision "+source); return
					if before[i].shape is ConcavePolygonShape3D and before[i].shape.get_faces()!=after[i].shape.get_faces():
						fail("Changed collision faces "+source); return
		if world._dt_resource_path(source)!=manifest.scenes[source].path: fail("Prepared scene not selected "+source); return
		reference.free(); prepared.free(); checked+=1
	if not arena_checked: fail("Missing prepared arena"); return
	world.free(); print("PREPARED_CITY_GEOMETRY PASS scenes=",checked); quit()
func fail(message: String): push_error(message); quit(1)
