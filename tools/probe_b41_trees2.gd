extends SceneTree
# b41 TREES2 probe (headless): boots the world, prints stats.crown_walk, and for every planted tree of the low-crown ids
# whose crown still hangs below CROWN_CLEAR over a walk, the lowest-leaf height (at planting scale 1) it would need:
# max over the walks it reaches of (CROWN_CLEAR - (foot - walk surface)) / scale. Also counts the limbed ids planted.
#   tools/run_check.sh --timeout=400 tools/probe_b41_trees2.gd
var host: Node

func _initialize(): call_deferred("run")

func run():
	host = load("res://main.tscn").instantiate()
	root.add_child(host)
	await process_frame
	host._offline()
	await process_frame
	if host.menus and host.menus.title_ui: host.menus.hide_title()
	var deadline := Time.get_ticks_msec() + 300000
	while not host.world_ready and Time.get_ticks_msec() < deadline: await process_frame
	var w: Node = host.get_node("World")
	print("T2 crown_walk ", w.stats.get("crown_walk", {}))
	var ids := ["dogwood_young", "dogwood_medium", "crepe_myrtle_young", "crepe_myrtle_medium", "red_maple_young", "red_maple_medium",
		"southern_magnolia_young", "southern_magnolia_medium", "southern_magnolia_mature", "willow_oak_young"]
	var tot := 0
	for id in w.nature:
		if str(id).contains("_limbed_"):
			print("T2 planted ", id, " ", w.nature[id].size())
	for id in ids + ids.map(func(x): return x.replace("_young", "_limbed_young").replace("_medium", "_limbed_medium").replace("_mature", "_limbed_mature")):
		var lo: PackedFloat32Array = w.crown_lo(id)
		if lo.is_empty(): continue
		var needs := []
		var n := 0
		for xf: Transform3D in w.nature.get(id, []):
			var p := Vector2(xf.origin.x, xf.origin.z)
			var s := xf.basis.get_scale().y
			n += 1
			if w._crown_over_walk(p, id, s) == Vector2.ZERO: continue
			var ring := 0.5 * s
			var foot: float = w._plant_at(p).y
			var need := 0.0
			for sg in w._walk_segs_near(p, ring * lo.size()):
				var q := Geometry2D.get_closest_point_to_segment(p, sg[0], sg[1])
				var edge: float = p.distance_to(q) - float(sg[2])
				var dy: float = foot - w.surface_y(q)
				for k in lo.size():
					if (k + 1) * ring <= edge: continue
					if lo[k] * s + dy < w.CROWN_CLEAR:
						need = maxf(need, (w.CROWN_CLEAR - dy) / s)
			needs.append(need)
		needs.sort()
		tot += needs.size()
		if needs.is_empty():
			print("T2 %s planted %d low 0" % [id, n])
		else:
			print("T2 %s planted %d low %d need lo@s1: p50 %.2f p90 %.2f p99 %.2f max %.2f (profile min %.2f)" % [id, n, needs.size(),
				needs[needs.size() / 2], needs[int(needs.size() * 0.9)], needs[int(needs.size() * 0.99)], needs[-1], Array(lo).min()])
	print("T2 total low ", tot)
	# still spots: 30 m cells with the most limbed crepe myrtles + dogwoods, within 1.5 km of downtown
	var cells := {}
	for id in w.nature:
		if str(id).begins_with("crepe_myrtle_limbed") or str(id).begins_with("dogwood_limbed"):
			for xf: Transform3D in w.nature[id]:
				var c := Vector2i((Vector2(xf.origin.x, xf.origin.z) / 30.0).floor())
				if Vector2(c).length() * 30.0 < 1500.0: cells[c] = cells.get(c, 0) + 1
	var ks := cells.keys()
	ks.sort_custom(func(a, b): return cells[a] > cells[b])
	for c in ks.slice(0, 8): print("T2 spot ", Vector2(c) * 30.0 + Vector2(15, 15), " n ", cells[c])
	# the limbed trees draw: near / LOD1 through canopy.gdshader with the limbed meshes, cards through their family's sprite
	var C = load("res://world/canopy.gd")
	var kinds := {}
	var bad := 0
	for spec: Array in w._specs:
		var n := String(spec[0])
		if not n.contains("_limbed"): continue
		var tail := n.get_slice("_limbed", 1)
		var k := n.get_slice("_limbed", 0).trim_prefix("nature_") + "_limbed" + tail.rstrip("0123456789_-")
		kinds[k] = kinds.get(k, 0) + 1
		if spec[4] == null:  # mesh tiers: the source must resolve to the canopy glb
			var cp: String = C.src(String(spec[1]))
			if not cp.begins_with(C.DIR) or not ResourceLoader.exists(cp): bad += 1; print("T2 BAD src ", n, " ", spec[1], " -> ", cp)
	print("T2 limbed MultiMesh specs: ", kinds, " bad ", bad)
	for k in w.foliage_mats:
		if String(k).contains("limbed"):
			print("T2 mat ", k, " ", w.foliage_mats[k].shader.resource_path)
	for s in ["spring", "summer", "fall", "winter"]:
		w.apply_season(s)
		var out := []
		for path in C.mats:
			if String(path).contains("limbed") and not String(path).ends_with("_lod1.glb"):
				var m: ShaderMaterial = C.mats[path]
				out.append("%s bloom %.2f leaf %s thin %.2f" % [String(path).get_file().get_basename(), m.get_shader_parameter("bloom"), Color(m.get_shader_parameter("leaf_color")).to_html(false), m.get_shader_parameter("thin")])
		var im = w.foliage_mats.get("impostor:red_maple_limbed_medium")
		print("T2 season ", s, " card tint ", Color(im.get_shader_parameter("season_tint")).to_html(false) if im else "none", " | ", ", ".join(out))
	quit(0)
