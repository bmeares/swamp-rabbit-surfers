extends SceneTree
# Held toy props stay a few shared material draws and a bounded triangle count.
# b52 budget was 3 draws / 400 triangles per prop. 2.54.1 (10d9296) deliberately rebuilt the foam blaster with
# textured shells, grips, vents, rings and a rubber muzzle (five colour groups, 936 / 972 triangles measured b93); the
# foam budget follows that design. Paint and pickleball were not changed and keep the b52 budget.
const BUDGET := {"foam": [5, 1200], "paint": [3, 400], "pickleball": [3, 400]}
var fails := 0
func _initialize(): call_deferred("run")
func ok(value: bool, label: String):
	print("PARTY_TOYS ", "PASS " if value else "FAIL ", label)
	if not value: fails += 1
func run():
	var toys = load("res://party/toy_visuals.gd")
	for kind in ["foam", "paint", "pickleball"]:
		for maker in ["weapon", "stand"]:
			var n: Node3D = toys.call(maker, kind)
			var tris := 0
			var meshes = n.find_children("*", "MeshInstance3D", true, false)
			var materials := true
			for m in meshes:
				materials = materials and m.mesh.surface_get_material(0) != null
				var arrays = m.mesh.surface_get_arrays(0)
				tris += arrays[Mesh.ARRAY_INDEX].size() / 3 if arrays[Mesh.ARRAY_INDEX] != null else arrays[Mesh.ARRAY_VERTEX].size() / 3
			print("TOY ", kind, " ", maker, " triangles=", tris, " draws=", meshes.size())
			var draws: int = BUDGET[kind][0]
			var max_tris: int = BUDGET[kind][1]
			ok(meshes.size() >= 1 and meshes.size() <= draws and materials, "%s %s bakes into at most %d shared material draws" % [kind, maker, draws])
			ok(tris > 0 and tris < max_tris, "%s %s stays below %d triangles" % [kind, maker, max_tris])
			n.free()
	print("PARTY_TOYS failures=", fails)
	quit(1 if fails else 0)
