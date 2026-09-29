# Diagnose a College Street collision gap against the actual streamed Terrain3D region.
extends SceneTree

func _initialize():
	var world: Node3D = load("res://world/world_builder.gd").new()
	root.add_child(world)
	await process_frame
	var support := world.get_node_or_null("college_street_terrain_support") as StaticBody3D
	if support:
		support.collision_layer = 0
	var t = world.terrain
	var focus := Vector2(-16.0, -1106.0)
	t.cam.global_position = Vector3(focus.x, t.height(focus.x, focus.y) + 2.0, focus.y)
	t.stream(focus)
	t.t3d.get_collision().update(true)
	for frame in 10:
		await physics_frame
	var loc := Vector2i(-1, -2)
	var region = null
	for r in t.t3d.data.get_regions_active():
		if r.get_location() == loc:
			region = r
			break
	assert(region != null)
	var h: Image = region.get_height_map()
	var c: Image = region.get_control_map()
	var bad := []
	var lo := INF
	var hi := -INF
	for z in h.get_height():
		for x in h.get_width():
			var y := h.get_pixel(x, z).r
			lo = minf(lo, y)
			hi = maxf(hi, y)
			if not is_finite(y) or y < -50.0 or y > 400.0:
				bad.append([x, z, y])
	print("TERRAIN_REGION %s size=%s height_format=%s control_format=%s range=[%.5f,%.5f] bad=%d first=%s" % [loc, h.get_size(), h.get_format(), c.get_format(), lo, hi, bad.size(), bad.slice(0, 30)])
	for cz in range(-71, -67):
		for cx in range(-3, 1):
			var vals := []
			var controls := {}
			for z in range(cz * 16, (cz + 1) * 16 + 4, 4):
				for x in range(cx * 16, (cx + 1) * 16 + 4, 4):
					var ix := int((x - loc.x * t._reg_m) / t.px)
					var iz := int((z - loc.y * t._reg_m) / t.px)
					if ix < 0 or ix >= h.get_width() or iz < 0 or iz >= h.get_height():
						continue
					vals.append(h.get_pixel(ix, iz).r)
					var ctl := int(c.get_pixel(ix, iz).r)
					controls[ctl] = int(controls.get(ctl, 0)) + 1
			var p := Vector2(cx * 16 + 8, cz * 16 + 8)
			var y: float = t.height(p.x, p.y)
			var hit: Dictionary = root.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(p.x, y + 10, p.y), Vector3(p.x, y - 10, p.y)))
			print("TERRAIN_CELL (%d,%d) points=%d min=%.5f max=%.5f controls=%s ray=%s" % [cx, cz, vals.size(), vals.min() if vals else NAN, vals.max() if vals else NAN, controls, str(hit.get("position", "none"))])
	var collision = t.t3d.get_collision()
	var body: RID = collision.get_rid()
	var ps := PhysicsServer3D
	var alt_shape := RID()
	var alt_body := RID()
	print("TERRAIN_BODY rid=%s shape_count=%d" % [body, ps.body_get_shape_count(body)])
	for i in ps.body_get_shape_count(body):
		var shape: RID = ps.body_get_shape(body, i)
		var xf: Transform3D = ps.body_get_shape_transform(body, i)
		if absf(xf.origin.x - focus.x) > 40.0 or absf(xf.origin.z - focus.y) > 40.0:
			continue
		var raw_data = ps.shape_get_data(shape)
		if not raw_data is Dictionary:
			print("TERRAIN_SHAPE %d origin=%s type=%s UNCONFIGURED" % [i, xf.origin, ps.shape_get_type(shape)])
			continue
		var data: Dictionary = raw_data
		var values: PackedFloat32Array = data.get("heights", PackedFloat32Array())
		var nonfinite := 0
		var vlo := INF
		var vhi := -INF
		for v in values:
			if not is_finite(v):
				nonfinite += 1
			else:
				vlo = minf(vlo, v)
				vhi = maxf(vhi, v)
		print("TERRAIN_SHAPE %d origin=%s type=%s width=%s depth=%s heights=%d nonfinite=%d min=%s max=%s" % [i, xf.origin, ps.shape_get_type(shape), data.get("width"), data.get("depth"), values.size(), nonfinite, str(vlo), str(vhi)])
		print("TERRAIN_SHAPE_DETAIL %d basis=%s data_keys=%s" % [i, xf.basis, data.keys()])
		if i == 42:
			var dump_path := "res://../.claude/mailbox/game-v3-build/evidence/codex-college-shape42.json"
			var dump := {"width": data.width, "depth": data.depth, "min_height": data.min_height,
				"max_height": data.max_height, "heights": Array(values),
				"origin": [xf.origin.x, xf.origin.y, xf.origin.z],
				"basis": [[xf.basis.x.x, xf.basis.x.y, xf.basis.x.z],
					[xf.basis.y.x, xf.basis.y.y, xf.basis.y.z],
					[xf.basis.z.x, xf.basis.z.y, xf.basis.z.z]]}
			var dump_file := FileAccess.open(dump_path, FileAccess.WRITE)
			dump_file.store_string(JSON.stringify(dump))
			dump_file.close()
			var alt_data := data.duplicate(true)
			var alt_values: PackedFloat32Array = values.duplicate()
			for ai in alt_values.size():
				alt_values[ai] /= 4.0
			alt_data["heights"] = alt_values
			alt_data["min_height"] = float(data.min_height) / 4.0
			alt_data["max_height"] = float(data.max_height) / 4.0
			alt_shape = ps.heightmap_shape_create()
			ps.shape_set_data(alt_shape, alt_data)
			alt_body = ps.body_create()
			ps.body_set_mode(alt_body, PhysicsServer3D.BODY_MODE_STATIC)
			ps.body_set_space(alt_body, root.get_world_3d().space)
			ps.body_set_collision_layer(alt_body, 2)
			var uniform_xf := xf
			uniform_xf.basis.y *= 4.0
			ps.body_add_shape(alt_body, alt_shape, uniform_xf)
			var error := 0.0
			var worst := 0.0
			for sz in 17:
				for sx in 17:
					var wx: float = xf.origin.x - 32.0 + sx * 4.0
					var wz: float = xf.origin.z - 32.0 + sz * 4.0
					var sample: float = values[(16 - sz) + sx * 17]
					var delta: float = absf(sample - t.height(wx, wz))
					error += delta
					worst = maxf(worst, delta)
			print("TERRAIN_SHAPE_MAPPING mean_error=%.8f max_error=%.8f" % [error / 289.0, worst])
			for row in range(5, 13):
				print("TERRAIN_SHAPE_ROW %d %s" % [row, values.slice(row * int(data.width), (row + 1) * int(data.width))])
	for frame in 3:
		await physics_frame
	var report := JSON.parse_string(FileAccess.get_file_as_string("res://../.claude/mailbox/game-v3-build/evidence/codex-wp0-road-mesh-10tile-boundary48.json")) as Dictionary
	var miss_count := 0
	var hit_count := 0
	var alt_hit_count := 0
	var hit_deltas := []
	var examples := []
	for offender in report.offenders:
		if offender.type != "roads_primary" or offender.issue != "rendered_walk_missing_collider":
			continue
		var p := Vector2(float(offender.x), float(offender.z))
		var y: float = t.height(p.x, p.y)
		var hit: Dictionary = root.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(p.x, y + 150.0, p.y), Vector3(p.x, y - 150.0, p.y)))
		var alt_query := PhysicsRayQueryParameters3D.create(Vector3(p.x, y + 150.0, p.y), Vector3(p.x, y - 150.0, p.y), 2)
		var alt_hit: Dictionary = root.get_world_3d().direct_space_state.intersect_ray(alt_query)
		if not alt_hit.is_empty():
			alt_hit_count += 1
		if hit.is_empty():
			miss_count += 1
		else:
			hit_count += 1
			hit_deltas.append(float(hit.position.y) - y)
		if examples.size() < 12:
			examples.append({"x": p.x, "z": p.y, "expected": y, "hit": hit.get("position", "none"), "collider": str(hit.collider.get_path()) if hit.get("collider") is Node else "none"})
	print("TERRAIN_LONG_RAYS_114 hit=%d miss=%d uniform_scale_alt_hits=%d delta_min=%s delta_max=%s examples=%s" % [hit_count, miss_count, alt_hit_count, str(hit_deltas.min()) if hit_deltas else "none", str(hit_deltas.max()) if hit_deltas else "none", JSON.stringify(examples)])
	var good := []
	for z in range(-1140, -1080, 12):
		for x in range(-60, 0, 12):
			var y: float = t.height(x, z)
			var hit: Dictionary = root.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(x, y + 150.0, z), Vector3(x, y - 150.0, z)))
			good.append({"x": x, "z": z, "delta": float(hit.position.y) - y if hit else null, "collider": str(hit.collider.get_path()) if hit.get("collider") is Node else "none"})
	print("TERRAIN_LONG_RAYS_SHAPE42 " + JSON.stringify(good))
	ps.free_rid(alt_body)
	ps.free_rid(alt_shape)
	quit()
