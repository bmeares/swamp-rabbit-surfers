# Terrain from res://data/heightmap_4m.*: absolute height (y + ground_m) at the Liberty Bridge, Main St
# and the Paris Mountain summit within 10 m of the tools/bwg values; Terrain3D's own height and a
# physics ray agree with the sampler; the chunked fallback terrain collides at the same heights.
# Terrain3D regions stream around its proxy camera (terrain.gd radius), so each probe moves it there first.
# Run: godot --headless --path game -s ../tools/check_terrain.gd
extends SceneTree

# Godot XZ from data/geo/frame.json's TM (pyproj) for the lat/lon tools/bwg reported.
const PROBES = {"liberty_bridge": [Vector2(0, 0), 275.5], "main_st": [Vector2(213.1, -593.5), 295.7],
	"paris_mountain_summit": [Vector2(-929.1, -10677.9), 623.0]}

func _initialize():
	var bad := 0
	for t3d in [true, false]:
		var t0 := Time.get_ticks_msec()
		var tr: Node3D = load("res://world/terrain.gd").new()
		tr.use_terrain3d = t3d and ClassDB.class_exists("Terrain3D")
		root.add_child(tr)
		await process_frame
		var ms := Time.get_ticks_msec() - t0
		var ground: float = tr.meta.ground_m
		print("%s: %dx%d px %.0f m, load+build %d ms, synthetic=%s ground_m=%.1f" % ["Terrain3D" if tr.t3d else "fallback chunks",
			tr.meta.cols, tr.meta.rows, tr.px, ms, tr.meta.get("synthetic", false), ground])
		bad += int(t3d and ClassDB.class_exists("Terrain3D") and tr.t3d == null)
		for k in PROBES:
			var xz: Vector2 = PROBES[k][0]
			var h: float = tr.height(xz.x, xz.y)
			if k == "paris_mountain_summit":  # the pixel is approximate: highest sample within 20 m
				for dx in range(-20, 21, 4):
					for dz in range(-20, 21, 4):
						h = maxf(h, tr.height(xz.x + dx, xz.y + dz))
			if tr.cam:
				tr.cam.global_position = Vector3(xz.x, h, xz.y)
			for i in 3: await physics_frame
			var hit = root.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(xz.x, 2000, xz.y), Vector3(xz.x, -2000, xz.y)))
			var ray: float = hit.position.y if hit else INF
			var h0: float = tr.height(xz.x, xz.y)
			var t3h: float = tr.t3d.data.get_height(Vector3(xz.x, 0, xz.y)) if tr.t3d else h0
			print("  %-22s y=%7.2f abs=%6.1f m (want %.1f) terrain3d=%s ray=%.2f" % [k, h, h + ground, PROBES[k][1], "%.2f" % t3h if tr.t3d else "-", ray])
			bad += int(absf(h + ground - PROBES[k][1]) > 10.0 or absf(ray - h0) > 0.5 or absf(t3h - h0) > 0.05)
		if tr.t3d:  # splat: grass at the bridge lawn, forest floor on the summit, dirt on the trail at Unity Park
			var ids := []
			for v in [Vector2(0, 0), Vector2(-929, -10678), Vector2(-1088, -736)]:  # regions stream around the proxy camera
				tr.cam.global_position = Vector3(v.x, 0, v.y)
				await physics_frame
				ids.append(tr.t3d.data.get_control_base_id(Vector3(v.x, 0, v.y)))
			print("  textures=%d %s splat base ids bridge/summit/unity trail=%s (want [0, 1, 2])" % [tr.t3d.assets.get_texture_count(),
				range(tr.t3d.assets.get_texture_count()).map(func(i): return tr.t3d.assets.get_texture(i).name), ids])
			bad += int(tr.t3d.assets.get_texture_count() != 3 or ids != [0, 1, 2])
		tr.free()
	print("PASS" if bad == 0 else "FAIL")
	quit(bad)
