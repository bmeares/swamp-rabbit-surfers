# Headless contract check for the Opus batch-2 assets (LOD0 + LOD1 where present):
# travelers_rest_depot, greenville_zoo_gate, statue_vardry_mcbee, mice_on_main.
# XDG_DATA_HOME=$(mktemp -d /tmp/srs-data.XXXXXX) godot --headless --path game -s ../assets-src/check_opus_batch2.gd
extends SceneTree

const SPECS := {
	"landmarks/travelers_rest_depot": {"budget": 30000, "lod1": 4000,
		"nodes": ["platform", "depot", "market_shed", "furnishings", "entrance", "kiosk", "bench_0", "bench_1", "bench_2",
			"light_0", "light_6", "lamp_0", "trail_sign", "platform-colonly", "front_reference"]},
	"landmarks/greenville_zoo_gate": {"budget": 25000, "lod1": 3000,
		"nodes": ["plaza", "gate", "ticket_building", "turnstiles", "furnishings", "fence", "entrance", "sign",
			"light_0", "light_3", "uplight_0", "lamp_0", "platform-colonly", "front_reference"]},
	"props/statue_vardry_mcbee": {"budget": 12000, "lod1": 2000,
		"nodes": ["figure", "bench", "plinth", "plaque", "seat", "plinth-colonly", "front_reference"]},
	"props/mice_on_main": {"budget": 6000, "lod1": -1,
		"nodes": ["mouse_1", "mouse_2", "mouse_3", "mouse_4", "mouse_5", "mouse_6", "mouse_7", "mouse_8", "mouse_9", "front_reference"]},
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
			if lod == 1 and spec.lod1 < 0:
				continue
			var path: String = "res://assets/v2/" + id + ("_lod1" if lod == 1 else "") + ".glb"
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
			var mats := {}
			for k in all:
				var n = all[k]
				if n is MeshInstance3D and not String(k).ends_with("-colonly"):
					var b: AABB = n.transform * n.mesh.get_aabb()
					aabb = b if first else aabb.merge(b)
					first = false
					for s in n.mesh.get_surface_count():
						var m = n.mesh.surface_get_material(s)
						mats[m.resource_name if m else "none"] = true
			var ok := t <= limit and missing.is_empty() and absf(aabb.position.y) < 0.03 and mats.size() == 1
			var markers := 0
			for k in all:
				if all[k] is Node3D and not (all[k] is MeshInstance3D) and all[k] != root:
					markers += 1
			if id.ends_with("mice_on_main"):
				for i in range(1, 10):
					var m: Node3D = all.get("mouse_%d" % i)
					if m == null or m.transform.origin.length() > 1e-4:
						print("mouse_%d not at origin" % i); ok = false
			print(JSON.stringify({"asset": path, "lod": lod, "triangles": t, "limit": limit, "missing": missing,
				"aabb_min": [snappedf(aabb.position.x, .01), snappedf(aabb.position.y, .001), snappedf(aabb.position.z, .01)],
				"aabb_size": [snappedf(aabb.size.x, .01), snappedf(aabb.size.y, .01), snappedf(aabb.size.z, .01)],
				"materials": mats.keys(), "markers": markers, "pass": ok}))
			if not ok: fail += 1
			root.free()
	print("CHECK ", "PASS" if fail == 0 else "FAIL %d" % fail)
	quit(1 if fail else 0)
