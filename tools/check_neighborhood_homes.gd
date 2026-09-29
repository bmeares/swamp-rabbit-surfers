# Per-neighbourhood house coverage: footprints inside the polygon vs house kits placed on them (headless).
# Run: gd --headless --path game -s res://../tools/check_neighborhood_homes.gd  (or copy under game/)
extends SceneTree

const KEYS = ["HAYNIE-SIRRINE", "ALTA VISTA"]

func _initialize():
	var world: Node3D = load("res://world/world_builder.gd").new()
	root.add_child(world)
	await process_frame
	world._fb_open()
	var grid := {}
	for module: String in world.kits:
		if module.begins_with("house_") or module.begins_with("townhouse") or module.begins_with("mixed"):
			for xf: Transform3D in world.kits[module]:
				var p := Vector2(xf.origin.x, xf.origin.z)
				grid.get_or_add(Vector2i((p / 16.0).floor()), []).append([p, module])
	print("NBHOMES house_counts=", world.house_counts)
	print("NBHOMES log=", world.nb_home_log)
	print("NBHOMES props=", world.stats.get("props", []).filter(func(x): return x.begins_with("playground") or x.begins_with("driveway")))
	for key in KEYS:
		var polys := []
		for np in world.nb_polys:
			if np.key == key:
				for ring in np.rings:
					polys.append(PackedVector2Array(ring.map(world._v2)))
		var total := 0; var placed := 0; var by := {}; var missed := []
		for i in world._fb_n():
			var b: Dictionary = world._fbd(i)
			var c: Vector2 = world._centroid(b.pts)
			var inside := false
			for pl in polys:
				if Geometry2D.is_point_in_polygon(c, pl):
					inside = true
			if not inside:
				continue
			total += 1
			var best := 9.0
			var mod := ""
			var cell := Vector2i((c / 16.0).floor())
			for dx in range(-1, 2):
				for dz in range(-1, 2):
					for e in grid.get(cell + Vector2i(dx, dz), []):
						if e[0].distance_to(c) < best:
							best = e[0].distance_to(c); mod = e[1]
			if mod != "":
				placed += 1
				by[mod] = by.get(mod, 0) + 1
			else:
				missed.append([snappedf(c.x, 0.1), snappedf(c.y, 0.1), b.get("type", ""), snappedf(world._area(b.pts), 1)])
		var kit_by := {}
		for module: String in world.kits:
			if module.begins_with("house_"):
				for xf: Transform3D in world.kits[module]:
					for pl in polys:
						if Geometry2D.is_point_in_polygon(Vector2(xf.origin.x, xf.origin.z), pl):
							kit_by[module] = kit_by.get(module, 0) + 1
							break
		print("NBHOMES %s kits_in_polygon=%s" % [key, kit_by])
		print("NBHOMES %s footprints=%d houses=%d by=%s" % [key, total, placed, by])
		print("NBHOMES %s missed=%s" % [key, missed])
	var mc := Vector2(-318.5, 920.5)  # 4 McHan St (Nominatim: OSM way 571507040, 34.8371548, -82.4046039)
	for module: String in world.kits:
		if module.begins_with("house_"):
			for xf: Transform3D in world.kits[module]:
				if Vector2(xf.origin.x, xf.origin.z).distance_to(mc) < 6.0:
					var fwd := -xf.basis.z
					print("NBHOMES 4_McHan module=%s origin=(%.1f, %.1f, %.1f) front_dir=(%.2f, %.2f)" % [module, xf.origin.x, xf.origin.y, xf.origin.z, fwd.x, fwd.z])
	# McHan St / Seawright Ln (Bennett 2026-09-29): every house whose front street is one of them is a Craftsman bungalow.
	var craft_n := 0; var craft_bad := []; var craft_by := {}
	for module: String in world.kits:
		if not module.begins_with("house_"):
			continue
		for xf: Transform3D in world.kits[module]:
			var q := Vector2(xf.origin.x, xf.origin.z)
			var ahead := q + Vector2(-xf.basis.z.x, -xf.basis.z.z) * 12.0  # the street a house fronts is 8-14 m ahead of its origin
			var near_line := false
			for line in world.NB_CRAFT_STREETS:
				for i in line.size() - 1:
					if ahead.distance_to(Geometry2D.get_closest_point_to_segment(ahead, line[i], line[i + 1])) < 6.0:
						near_line = true
			if not near_line:
				continue
			craft_n += 1
			craft_by[module] = craft_by.get(module, 0) + 1
			if not module.begins_with("house_craftsman_bungalow_"):
				craft_bad.append([module, snappedf(q.x, 0.1), snappedf(q.y, 0.1)])
	print("NBHOMES craftsman_streets houses=%d by=%s not_craftsman=%s" % [craft_n, craft_by, craft_bad])
	print("NBHOMES_CRAFTSMAN ", "PASS" if craft_n > 0 and craft_bad.is_empty() else "FAIL")
	quit()
