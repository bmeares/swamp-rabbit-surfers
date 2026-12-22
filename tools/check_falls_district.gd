extends SceneTree

class FlatTerrain:
	extends Node
	var tree_spots: Array[Vector2] = []
	var terrain: Node
	func _init() -> void:
		terrain = self
	func height(_x: float, _z: float) -> float:
		return 0.0
	func falls_y(_p: Vector2) -> float:
		return 0.0

func _initialize() -> void:
	call_deferred("_check")

func _check() -> void:
	var core: PackedScene = load("res://assets/v3/falls_core.glb")
	assert(core != null, "Falls core model did not import")
	var model: Node3D = core.instantiate()
	root.add_child(model)
	for child in model.get_children():
		print("CORE_NODE ", child.name, " ", child.get_class())
	var visual: MeshInstance3D = model.find_child("falls_park_terrain", true, false)
	var collider: StaticBody3D = model.find_child("terrain", true, false)
	var water: MeshInstance3D = model.find_child("water", true, false)
	assert(visual != null and collider != null and water != null, "Core named nodes missing")
	# --- three-cascade falls: sheets, mist, granite hop rocks (convex colliders) ---
	var sheets: MeshInstance3D = model.find_child("cascade_sheets", true, false)
	assert(sheets != null and sheets.mesh.get_surface_count() == 1, "Cascade sheet mesh missing (one material)")
	var mists := model.find_children("mist_*", "Node3D", true, false)
	assert(mists.size() >= 6, "Cascade mist anchors missing")
	var stones := []
	for n in model.find_children("rock_*", "StaticBody3D", true, false):
		var cs: CollisionShape3D = n.get_child(0)
		assert(cs.shape is ConvexPolygonShape3D, "Rock collider must be convex: %s" % n.name)
		var lo := Vector3(INF, INF, INF)
		var hi := Vector3(-INF, -INF, -INF)
		for p: Vector3 in cs.shape.points:
			lo = lo.min(p)
			hi = hi.max(p)
		stones.append({"n": str(n.name), "c": Vector2((lo.x + hi.x) * 0.5, (lo.z + hi.z) * 0.5),
			"r": (hi.x - lo.x + hi.z - lo.z) * 0.25, "top": hi.y, "flat": hi.y - lo.y})
	stones.sort_custom(func(a, b): return a.n < b.n)
	assert(stones.size() >= 20, "Too few granite rocks: %d" % stones.size())
	var max_gap := 0.0
	var max_step := 0.0
	for i in range(8):  # rock_00..rock_08 = the pool crossing route east -> west
		var a: Dictionary = stones[i]
		var b: Dictionary = stones[i + 1]
		max_gap = maxf(max_gap, a.c.distance_to(b.c) - a.r - b.r)
		max_step = maxf(max_step, absf(a.top - b.top))
	assert(max_gap <= 1.5 and max_step <= 0.8, "Hop route too hard: gap %.2f step %.2f" % [max_gap, max_step])
	print("FALLS_HOP rocks=", stones.size(), " route_max_gap=", snappedf(max_gap, 0.01), " route_max_step=", snappedf(max_step, 0.01))
	var vs: PackedVector3Array = visual.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var shape: ConcavePolygonShape3D = collider.get_child(0).shape
	assert(vs.size() > 9000 and shape.get_faces().size() > 20000, "Ground grid too sparse")
	var worst := 0.0
	var collision_vertices := {}
	for v in shape.get_faces():
		var key := Vector3i(floori(v.x * 50.0), floori(v.y * 50.0), floori(v.z * 50.0))
		collision_vertices.get_or_add(key, []).append(v)
	var missing := 0
	for v in vs:
		var key := Vector3i(floori(v.x * 50.0), floori(v.y * 50.0), floori(v.z * 50.0))
		var nearest := INF
		for dx in range(-1,2):
			for dy in range(-1,2):
				for dz in range(-1,2):
					for cv in collision_vertices.get(key + Vector3i(dx,dy,dz), []):
						nearest = minf(nearest, v.distance_to(cv))
		if nearest > 0.01:
			missing += 1
		else:
			worst = maxf(worst, nearest)
	assert(missing == 0, "%d visual ground vertices absent from collider" % missing)
	var swim: Node = load("res://interact/swim.gd").new()
	swim._has_falls = true
	swim._falls = Transform3D.IDENTITY
	swim._load_pool_profile()
	var swim_samples := 0
	var water_vertices: PackedVector3Array = water.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	for k in range(0, water_vertices.size(), 17):  # the narrower shoreline-fitted strip has fewer interior vertices per stride
		var wp: Vector3 = model.to_local(water.to_global(water_vertices[k]))
		if wp.z < -35.0 or wp.z > -6.0:
			continue
		var slice: Vector4 = swim._pool_slice(wp)
		if not is_finite(slice.y) or wp.x < slice.z + 2.0 or wp.x > slice.w - 2.0:
			continue
		var water_hit: Dictionary = swim.water_at(Vector2(wp.x, wp.z))
		assert(water_hit.kind == "pool" and absf(water_hit.surface - wp.y) <= 0.05,
			"Swim surface differs from rendered water at %s: %s vs %.3f" % [wp, water_hit, wp.y])
		swim_samples += 1
	assert(swim_samples >= 50, "Too few lower-pool swim samples")
	swim.free()
	var terrain := FlatTerrain.new()
	root.add_child(terrain)
	model.reparent(terrain)
	var district := FallsDistrict.new()
	district.configure(terrain, Transform3D.IDENTITY)
	root.add_child(district)
	assert(district.find_child("Reedy_upstream_join", true, false) != null,
		"Authored upstream river connector missing")
	assert(district.find_child("Reedy_upstream_bed", true, false) != null and
		district.find_child("Reedy_upstream_bed_collision", true, false) != null,
		"Upstream channel bed visual/collision pair missing")
	assert(district.find_child("Reedy_upstream_shores", true, false) != null and
		district.find_child("Reedy_upstream_shore_collision", true, false) != null,
		"Upstream shoreline visual/collision pair missing")
	assert(district.collision_count >= 20, "District lacks walk and structure collision")
	assert(district.walk_meshes.has("walk"), "GIS walking paths missing")
	await physics_frame
	var terrace := district.find_child("west_stone_garden_terrace", true, false) as MeshInstance3D
	assert(terrace != null, "West-bank stone terrace missing")
	var terrace_hit := root.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(
		Vector3(-49.4, 2.0, 81.0), Vector3(-49.4, -1.0, 81.0)))
	assert(not terrace_hit.is_empty() and absf(terrace_hit.position.y - 0.09) < 0.02,
		"West-bank terrace must have top-facing visible/collision triangles")
	for edge in [Vector2(6.0,-39.95), Vector2(6.0,-40.0), Vector2(6.0,-40.05), Vector2(62.0,0.0), Vector2(62.05,0.0)]:
		var hit := root.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(
			Vector3(edge.x,3.0,edge.y),Vector3(edge.x,-3.0,edge.y)))
		print("PERIMETER_PROBE ", edge, " collider=", hit.get("collider", null), " y=", hit.get("position", Vector3.ZERO).y)
	# --- raised Liberty Bridge: the json's deck numbers, the runtime transform and the two flush landings agree ---
	var tiers: Dictionary = district.plan.tiers
	var dk: Dictionary = tiers.deck
	assert(absf(float(dk.y_east) - FallsDistrict.DECK_Y_E) < 1e-6 and absf(float(dk.y_west) - FallsDistrict.DECK_Y_W) < 1e-6 and absf(float(dk.half_x) - FallsDistrict.DECK_HALF_X) < 1e-6,
		"tiers.deck (build_falls_district.py) differs from FallsDistrict.DECK_Y_E/W/HALF_X: rerun the builder or edit the consts")
	var bxf := FallsDistrict.deck_local_xf()
	var ye := (bxf * Vector3(-FallsDistrict.DECK_HALF_X, 0, 0)).y
	var yw := (bxf * Vector3(FallsDistrict.DECK_HALF_X, 0, 0)).y
	assert(absf(ye - FallsDistrict.DECK_Y_E) < 0.05 and absf(yw - FallsDistrict.DECK_Y_W) < 0.05, "deck_local_xf does not land the deck ends at DECK_Y_E/W: %.3f %.3f" % [ye, yw])
	var landings := 0
	for pth: Dictionary in tiers.paths:
		if pth.id in ["falls_west_deck_landing", "falls_east_plateau_path"]:
			var sx: float = float(pth.pts[0][0])
			assert(absf(float(pth.y_start) - FallsDistrict.deck_y_at(sx)) < 0.01, "%s does not start flush on the deck (y_start %.3f vs deck %.3f)" % [pth.id, float(pth.y_start), FallsDistrict.deck_y_at(sx)])
			landings += 1
	assert(landings == 2, "both Liberty Bridge landing paths must exist")
	assert(tiers.stairs.size() == 1, "the east deck stair is gone (only the west SRT-to-shelf stair remains)")
	print("FALLS_DECK y_east=%.2f y_west=%.2f slope=%.3f%%" % [ye, yw, (yw - ye) / (2.0 * FallsDistrict.DECK_HALF_X) * 100.0])
	print("FALLS_CHECK PASS ground_vertices=", vs.size(), " worst_delta_m=", worst,
		" district_colliders=", district.collision_count,
		" paths=", district.plan.paths.size(), " features=", district.plan.features.size(),
		" swim_samples=", swim_samples)
	quit()
