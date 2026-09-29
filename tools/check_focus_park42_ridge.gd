# Bounded WP0 ridge repair beside the SRT bridge west of Unity Park.
extends SceneTree

func _raw_height(image: Image, terrain: Node3D, p: Vector2) -> float:
	var uv: Vector2 = (p - terrain.origin) / terrain.px
	var ij := Vector2i(uv.floor())
	var fx := uv.x - ij.x
	var fz := uv.y - ij.y
	var nw: float = image.get_pixelv(ij).r
	var ne: float = image.get_pixelv(ij + Vector2i(1, 0)).r
	var sw: float = image.get_pixelv(ij + Vector2i(0, 1)).r
	var se: float = image.get_pixelv(ij + Vector2i(1, 1)).r
	return nw * (1.0 - fx) + ne * (fx - fz) + se * fz if fx >= fz else \
		nw * (1.0 - fz) + sw * (fz - fx) + se * fx

func _initialize():
	var terrain: Node3D = load("res://world/terrain.gd").new()
	terrain.focus0 = Vector2(-1380, -976)
	terrain.radius = 1300.0
	root.add_child(terrain)
	for frame in 12:
		await physics_frame
	var raw: PackedByteArray = FileAccess.get_file_as_bytes("res://data/heightmap_4m.bin").decompress(
		int(terrain.meta.bytes), FileAccess.COMPRESSION_DEFLATE)
	var before := Image.create_from_data(int(terrain.meta.cols), int(terrain.meta.rows), false, Image.FORMAT_RH, raw)
	var center := Vector2(-1380, -976)
	var ij := Vector2i(((center - terrain.origin) / terrain.px).round())
	var max_before := 0.0
	var max_after := 0.0
	var worst_at := Vector2i.ZERO
	var worst_side := Vector2i.ZERO
	for z in range(-13, 14):
		for x in range(-13, 14):
			var at := ij + Vector2i(x, z)
			for side in [Vector2i(1, 0), Vector2i(0, 1)]:
				max_before = maxf(max_before, absf(before.get_pixelv(at).r - before.get_pixelv(at + side).r))
				var diff := absf(terrain.img.get_pixelv(at).r - terrain.img.get_pixelv(at + side).r)
				if diff > max_after:
					max_after = diff
					worst_at = at
					worst_side = side
	var anchors := [Vector2(-1378.46199, -1014.72956), Vector2(-1401.08869, -995.03102)]
	var max_anchor_change := 0.0
	for p in anchors:
		max_anchor_change = maxf(max_anchor_change, absf(_raw_height(before, terrain, p) - terrain.height(p.x, p.y)))
	var contacts := []
	var max_contact_delta := 0.0
	for p in [Vector2(-1380.287, -976.6724), Vector2(-1382.268, -979.4703),
			Vector2(-1378.483, -977.5921), Vector2(-1383.339, -982.4213)]:
		var expected: float = terrain.height(p.x, p.y)
		var hit: Dictionary = root.get_world_3d().direct_space_state.intersect_ray(
			PhysicsRayQueryParameters3D.create(Vector3(p.x, expected + 10.0, p.y),
				Vector3(p.x, expected - 10.0, p.y)))
		var delta := absf(float(hit.position.y) - expected) if not hit.is_empty() else INF
		max_contact_delta = maxf(max_contact_delta, delta)
		contacts.append({"at": p, "before": _raw_height(before, terrain, p),
			"after": expected, "physical": float(hit.position.y) if not hit.is_empty() else null})
	var passed := max_before >= 7.0 and max_after <= 2.5 and max_anchor_change <= 0.05 and max_contact_delta <= 0.05
	print("PARK42_RIDGE before_neighbor_max_m=%.4f after_neighbor_max_m=%.4f worst_world=%s worst_side=%s worst_before=%s worst_after=%s bridge_anchor_max_change_m=%.4f physical_max_delta_m=%.5f contacts=%s" % [
		max_before, max_after, terrain.origin + Vector2(worst_at) * terrain.px, worst_side,
		[before.get_pixelv(worst_at).r, before.get_pixelv(worst_at + worst_side).r],
		[terrain.img.get_pixelv(worst_at).r, terrain.img.get_pixelv(worst_at + worst_side).r],
		max_anchor_change, max_contact_delta, contacts])
	print("PARK42_RIDGE %s" % ("PASS" if passed else "FAIL"))
	quit(int(not passed))
