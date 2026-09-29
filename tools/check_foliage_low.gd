extends SceneTree

# Checks that the Low profile actually selects the authored lighter near trees and
# that simplification keeps the canopy envelope close to the source model.
const DIR := "res://assets/v2/foliage/"

func _summary(path: String) -> Dictionary:
	var root: Node3D = load(path).instantiate()
	var tris := 0
	var bounds := AABB()
	var has_bounds := false
	for mi: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
		if mi.mesh == null:
			continue
		for s in mi.mesh.get_surface_count():
			var arrays := mi.mesh.surface_get_arrays(s)
			var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
			var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			tris += indices.size() / 3 if not indices.is_empty() else vertices.size() / 3
		var b := mi.transform * mi.get_aabb()
		bounds = b if not has_bounds else bounds.merge(b)
		has_bounds = true
	root.free()
	return {"tris": tris, "bounds": bounds, "valid": has_bounds}

func _initialize() -> void:
	var world: Node3D = load("res://world/world_builder.gd").new()
	world.fx_quality = "Low"
	var dir := DirAccess.open(DIR)
	var failures := 0
	var checked := 0
	for file in dir.get_files():
		if not file.ends_with("_low.glb"):
			continue
		var id: String = file.trim_suffix("_low.glb")
		var low_path := DIR + file
		var full_path := DIR + id + ".glb"
		if not ResourceLoader.exists(full_path):
			failures += 1
			print("FOLIAGE_LOW FAIL missing source: ", id)
			continue
		var selected: String = world._tree_near_mesh(id)
		var low := _summary(low_path)
		var full := _summary(full_path)
		var lb: AABB = low.bounds
		var fb: AABB = full.bounds
		var dims_ok: bool = low.valid and full.valid
		for axis in 3:
			var source_size: float = fb.size[axis]
			var delta: float = absf(lb.size[axis] - source_size) / maxf(source_size, 0.01)
			# Low trees keep the same height; a wider leaf card envelope is acceptable,
			# but reject a collapsed or dramatically oversized crown.
			var ratio: float = lb.size[axis] / maxf(source_size, 0.01)
			dims_ok = dims_ok and (absf(ratio - 1.0) <= 0.01 if axis == 1 else ratio >= 0.55 and ratio <= 1.5)
		var tris_ok: bool = low.tris > 0 and low.tris < full.tris * 0.75
		var ok: bool = selected == low_path and tris_ok and dims_ok
		failures += int(not ok)
		checked += 1
		print("FOLIAGE_LOW %s %s: triangles %d/%d, bounds %s/%s %s" % ["PASS" if ok else "FAIL", id, low.tris, full.tris, lb.size, fb.size, "preserved" if dims_ok else "changed"])
	# Species without authored Low models must remain valid through the full-mesh fallback.
	var fallback_id := "dogwood_mature"
	var fallback_ok: bool = not ResourceLoader.exists(DIR + fallback_id + "_low.glb") and world._tree_near_mesh(fallback_id) == DIR + fallback_id + ".glb"
	failures += int(not fallback_ok)
	print("FOLIAGE_LOW %s fallback=%s" % ["PASS" if fallback_ok else "FAIL", fallback_id])
	world.free()
	print("FOLIAGE_LOW_RESULT checked=%d failures=%d" % [checked, failures])
	quit(0 if checked > 0 and failures == 0 else 1)
