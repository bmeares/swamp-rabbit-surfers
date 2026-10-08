extends SceneTree
# b40 MOVE: radial crown profiles of the canopy trees for the follow cam (camera/canopy.gd). For every canopy glb, the
# crown's lowest and highest vertex in 0.5 m rings out from the trunk (the union over every direction), measured at
# planting scale 1. Writes res://camera/crown_profiles.json with --write (otherwise prints a summary).
#   godot --headless --path game -s ../tools/build_crown_profiles.gd -- --write
const DIR := "res://assets/v2/foliage/canopy/"
const RING := 0.5
func _initialize():
	var meta: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(DIR + "canopy_meta.json"))
	var out := {"ring_m": RING, "source": "tools/build_crown_profiles.gd from %s*.glb" % DIR, "trees": {}}
	for id in meta:
		var path: String = DIR + id + ".glb"
		if not ResourceLoader.exists(path): continue
		var n: Node3D = load(path).instantiate()
		var lo := []
		var hi := []
		for m: MeshInstance3D in n.find_children("*", "MeshInstance3D", true, false):
			var xf: Transform3D = m.transform
			for s in m.mesh.get_surface_count():
				for v0: Vector3 in m.mesh.surface_get_arrays(s)[Mesh.ARRAY_VERTEX]:
					var v: Vector3 = xf * v0
					var r := Vector2(v.x, v.z).length()
					if r < 1.0 and v.y < float(meta[id].height_m) * 0.5: continue  # trunk, root flare
					var k := int(r / RING)
					while lo.size() <= k:
						lo.append(INF)
						hi.append(-INF)
					lo[k] = minf(lo[k], v.y)
					hi[k] = maxf(hi[k], v.y)
		n.free()
		# fill empty rings inward (a ring with no vertices between filled ones takes its neighbours' envelope)
		for k in lo.size():
			if lo[k] == INF:
				var j := k + 1
				while j < lo.size() and lo[j] == INF: j += 1
				if j < lo.size(): lo[k] = lo[j]; hi[k] = hi[j]
				elif k > 0: lo[k] = lo[k - 1]; hi[k] = hi[k - 1]
		out.trees[id] = {"lo": lo.map(func(x): return snappedf(x, 0.01)), "hi": hi.map(func(x): return snappedf(x, 0.01))}
		print(id, " rings ", lo.size(), " r ", lo.size() * RING, " lo ", out.trees[id].lo.slice(0, 12))
	if "--write" in OS.get_cmdline_user_args():
		var f := FileAccess.open("res://camera/crown_profiles.json", FileAccess.WRITE)
		f.store_string(JSON.stringify(out, "", false))
		print("wrote res://camera/crown_profiles.json")
	quit()
