# Headless contract check for furman_bell_tower and paris_mountain_fire_tower_ruin (LOD0 + LOD1).
# XDG_DATA_HOME=$(mktemp -d /tmp/srs-data.XXXXXX) godot --headless --path game -s ../assets-src/check_furman_paris.gd
extends SceneTree

const DIR := "res://assets/v2/landmarks/"
const SPECS := {
	"furman_bell_tower": {"budget": 60000, "lod1": 8000,
		"nodes": ["tower", "amphitheater", "walk", "bell", "entrance", "light_0", "light_7", "front_reference"]},
	"paris_mountain_fire_tower_ruin": {"budget": 15000, "lod1": 2000,
		"nodes": ["footings", "leg_stubs", "fallen_section", "interpretive_sign", "bench", "outcrop", "sign", "viewpoint", "entrance", "front_reference"]},
}

func tris(n: Node) -> int:
	var t := 0
	if n is MeshInstance3D and not String(n.name).ends_with("-colonly"):
		var m: Mesh = n.mesh
		for s in m.get_surface_count():
			var a := m.surface_get_arrays(s)
			var idx = a[Mesh.ARRAY_INDEX]
			t += (idx.size() if idx != null else a[Mesh.ARRAY_VERTEX].size()) / 3
	for c in n.get_children():
		t += tris(c)
	return t

func names(n: Node, out: Dictionary) -> void:
	out[String(n.name)] = n
	for c in n.get_children():
		names(c, out)

func load_glb(path: String) -> Node:
	var doc := GLTFDocument.new()
	var st := GLTFState.new()
	var err := doc.append_from_file(ProjectSettings.globalize_path(path), st)
	if err != OK:
		return null
	return doc.generate_scene(st)

func _init() -> void:
	var fail := 0
	for id in SPECS:
		var spec: Dictionary = SPECS[id]
		for lod in [0, 1]:
			var path: String = DIR + id + ("_lod1" if lod == 1 else "") + ".glb"
			var root := load_glb(path)
			if root == null:
				print("FAIL load ", path); fail += 1; continue
			var t := tris(root)
			var limit: int = spec.budget if lod == 0 else spec.lod1
			var all := {}
			names(root, all)
			var missing := []
			for k in spec.nodes:
				if not all.has(k): missing.append(k)
			var aabb := AABB()
			var first := true
			for k in all:
				var n = all[k]
				if n is MeshInstance3D and not String(k).ends_with("-colonly"):
					var b: AABB = n.global_transform * n.mesh.get_aabb() if n.is_inside_tree() else n.transform * n.mesh.get_aabb()
					aabb = b if first else aabb.merge(b)
					first = false
			var ok := t <= limit and missing.is_empty() and absf(aabb.position.y) < 0.03
			var markers := {}
			for k in all:
				if all[k] is Node3D and not (all[k] is MeshInstance3D) and all[k] != root:
					var p: Vector3 = all[k].transform.origin
					markers[k] = [snappedf(p.x, .01), snappedf(p.y, .01), snappedf(p.z, .01)]
			print(JSON.stringify({"asset": path, "lod": lod, "triangles": t, "limit": limit, "missing": missing,
				"aabb_min": [aabb.position.x, aabb.position.y, aabb.position.z], "aabb_size": [aabb.size.x, aabb.size.y, aabb.size.z],
				"markers": markers.size(), "pass": ok}))
			if id == "paris_mountain_fire_tower_ruin" and all.has("viewpoint"):
				var vb: Basis = all["viewpoint"].transform.basis
				print("viewpoint forward (-Z) = ", -vb.z)
			if not ok: fail += 1
			root.free()
	print("CHECK ", "PASS" if fail == 0 else "FAIL %d" % fail)
	quit(1 if fail else 0)
