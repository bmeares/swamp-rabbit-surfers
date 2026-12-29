extends SceneTree
# tools/run_check.sh check_auro_bank
# The bridge check covers colliders. Check the visible meshes too, since the
# seasonal MultiMeshes are deliberately non-solid.
const Grounds = preload("res://world/unity_grounds.gd")

func _initialize():
	run.call_deferred()

func run():
	var city = load("res://world/world_builder.gd").new()
	city.world_json = JSON.parse_string(FileAccess.get_file_as_string("res://data/world.json"))
	load("res://world/deck_clean.gd").clean(city.world_json)
	city.terrain = load("res://world/terrain.gd").new(true)
	city.prepare_ground_raster(false)
	var paths := []
	for id in [10, 13, 17]:
		city._index_line(city.world_json.trail[id], 3., true)
		var path := PackedVector2Array()
		for p: Array in city.world_json.trail[id]: path.append(Vector2(p[0], p[1]))
		paths.append(path)
	var errors := 0
	# Use the actual junction builder, including its cleaned and deduplicated arms.
	var trails: Array = city.world_json.trail
	city._trail_junctions({"trail": [trails[10], trails[13], trails[17]]})
	var junctions: Array = city._passes[-1][1]
	var apron: PackedVector2Array = junctions[0] if junctions.size() == 1 else PackedVector2Array()
	var width := 0.
	for i in range(-140, 100):
		var q := Grounds.MAYBERRY_FORK + Vector2(.726, .688) * (i * .1) + Vector2(-.688, .726) * 2.1
		if Geometry2D.is_point_in_polygon(q, apron): width += .1
	print("AURO opening_m=%.1f" % width)
	if width < 15. or width > 18. or not Geometry2D.intersect_polygons(apron, PackedVector2Array(Grounds.MAYBERRY_BED)).is_empty():
		push_error("Mayberry fork missed the surveyed opening or cut into the serviceberry bed")
		errors += 1
	for v in apron:
		if not city._reserved_apron(v):
			push_error("Unprotected groundcover at %s" % v)
			errors += 1
	var samples := 0
	var dips := 0
	for i in range(-58, 21):
		for j in range(-39, 38):
			var q := Grounds.MAYBERRY_FORK + Vector2(i, j) * .25
			if not Geometry2D.is_point_in_polygon(q, apron): continue
			samples += 1
			if not is_equal_approx(city.lift_at(q), city.Y.trail): dips += 1
	print("AURO apron samples=", samples, " dips=", dips)
	if samples == 0 or dips > 0:
		push_error("Rider drops below the surface inside the flare")
		errors += 1
	# Even an empty river survey includes Little Creek. The real batches
	# also add Willard and Hudson. Compare Auro's own planting by tier
	# and check that the full batch includes that exact contribution.
	city._unity_waterline = city._unity_river_garden([])
	var full: Dictionary = city._unity_waterline
	var auro := {"winterberry": [], "river_stone": [], "switchgrass": []}
	var small := auro.duplicate(true)
	Grounds.auro_bank(city.terrain, trails, auro, false)
	city._unity_banks(trails)
	if city._specs.size() != 3 or not city._unity_waterline.is_empty():
		push_error("Auro planting failed to join the three waterline batches")
		errors += 1
	Grounds.auro_bank(city.terrain, city.world_json.trail, small, true)
	Grounds.add_mulch(city, city.world_json.trail)
	var bark := city.get_node_or_null("auro_mulch") as MeshInstance3D
	if not bark or not bark.mesh:
		push_error("Missing Auro mulch")
		city.terrain.free()
		city.free()
		quit(1)
		return
	var bark_verts: PackedVector3Array = bark.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var worst := 0.
	for v in bark_verts:
		worst = maxf(worst, absf(v.y - city.terrain.height(v.x, v.z) - .04))
	print("AURO mulch tris=", bark.mesh.get_faces().size() / 3, " height_error_m=%.5f" % worst)
	if bark_verts.is_empty() or worst > .005:
		push_error("Auro mulch failed to follow the terrain")
		errors += 1
	if small.river_stone != auro.river_stone or small.winterberry != auro.winterberry or not small.switchgrass.is_empty():
		push_error("Auro bank moved between quality tiers")
		errors += 1
	for id in full:
		if auro[id].is_empty() or full[id].slice(-auro[id].size()) != auro[id]:
			push_error("Missing or displaced Auro %s in the waterline batch" % id)
			errors += 1
		var key := "res://world/market/%s.res" % id
		var source: Array = city._mm_source(key, "", null)
		var mesh: Mesh = source[0]
		var mat: ShaderMaterial = source[2]
		for season in ["winter", "summer"]:
			city._season_key(key, season)
			if (mat.get_shader_parameter("dormant") == true) != (id != "river_stone" and season == "winter"):
				push_error("%s in %s has wrong dormancy" % [id, season])
				errors += 1
		var verts: PackedVector3Array = mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
		var margin := INF
		for t: Transform3D in full[id]:
			var bottom := INF
			var top := -INF
			for v in t * verts:
				var height: float = v.y - city.terrain.height(v.x, v.z)
				bottom = minf(bottom, height)
				top = maxf(top, height)
				var p := Vector2(v.x, v.z)
				if Geometry2D.is_point_in_polygon(p, apron): margin = 0.
				for path: PackedVector2Array in paths:
					for i in path.size() - 1:
						var closest := Geometry2D.get_closest_point_to_segment(p, path[i], path[i + 1])
						margin = minf(margin, p.distance_to(closest) - 2.)
			if bottom > .01 or top < .08:
				push_error("%s at %s misses ground or is buried (%.2f..%.2f)" % [id, t.origin, bottom, top])
				errors += 1
		print("AURO ", id, " batch=", full[id].size(), " high=", auro[id].size(), " small=", small[id].size(),
			" margin_m=%.3f" % margin, " tris=", mesh.get_faces().size() / 3 * full[id].size())
		if full[id].is_empty() or margin < .20:
			push_error("Missing %s or too close to the riding surface" % id)
			errors += 1
	city.terrain.free()
	city.free()
	print("AURO ", "PASS" if errors == 0 else "FAIL", " errors=", errors)
	quit(0 if errors == 0 else 1)
