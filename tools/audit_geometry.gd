# b47 GEOMETRY deep audit (optional, not in the release gate): building overlaps / one inside another, coincident
# facades, wedge slots, hero-skin missing/inverted walls and z-fights, ground-layer z-fights on the Main St tiles, and
# building colliders. Ranked JSON report with world coordinates and building ids.
#   cd game && XDG_DATA_HOME=$(mktemp -d) godot --headless --path . -s res://../tools/audit_geometry.gd -- \
#       [--city] [--no-ground] [--no-colliders] [--report=/abs/path.json] [--top=40] [--build-cache]
# Default scope is the Main St core (tools/geometry_audit.gd CORE_*); --city runs the 2D checks city-wide.
# Read-only (docs/TESTING.md): writes only the report (default build/b47/geometry/audit.json).
extends SceneTree

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	var args := OS.get_cmdline_user_args()
	var city := "--city" in args
	var top := 40
	var report := ProjectSettings.globalize_path("res://").path_join("../build/b47/geometry/audit.json").simplify_path()
	for a in args:
		if a.begins_with("--report="): report = a.trim_prefix("--report=")
		elif a.begins_with("--top="): top = int(a.trim_prefix("--top="))
	var t0 := Time.get_ticks_msec()
	var w: Node3D = load("res://world/world_builder.gd").new()
	w.force_quality = "Low"
	root.add_child(w)
	await process_frame
	var t_build := Time.get_ticks_msec() - t0
	var A = load("res://../tools/geometry_audit.gd").new()
	A.setup(w)
	var core: Rect2 = A.core_rect()
	A.collect(func(r: Rect2, poly: PackedVector2Array) -> bool:
		return city or (r.intersects(core) and A.main_dist(A.centroid(poly)) < A.CORE_BUF + 30.0))
	A.pairs()
	var t_pairs := Time.get_ticks_msec()
	A.hero_skins(not city)
	var t_skins := Time.get_ticks_msec()
	# Main St tiles: built synchronously, ground layers compared on a 1 m grid; colliders put in the tree.
	var keys := []
	for s in A.main_segs:
		for f in 9:
			var p: Vector2 = s[0].lerp(s[1], f / 8.0)
			for off in [Vector2(-A.CORE_BUF, -A.CORE_BUF), Vector2(A.CORE_BUF, A.CORE_BUF), Vector2(-A.CORE_BUF, A.CORE_BUF), Vector2(A.CORE_BUF, -A.CORE_BUF)]:
				var k: Vector2i = w._tkey(p + off)
				if not keys.has(k): keys.append(k)
	if "--no-ground" not in args or "--no-colliders" not in args:
		for k in keys:
			var at: Vector2 = (Vector2(k) + Vector2.ONE * 0.5) * float(w.TILE)
			w.terrain.cam.global_position = Vector3(at.x, w.terrain.height(at.x, at.y), at.y)
			w.terrain.stream(at)
			if not w._built.has(k): w._build_tile(k)
	if "--no-ground" not in args:
		A.ground(keys, func(p: Vector2) -> bool: return A.in_core(p))
	var t_ground := Time.get_ticks_msec()
	if "--no-colliders" not in args:
		var focus := []
		for s in A.main_segs:
			for f in 5:
				var p: Vector2 = s[0].lerp(s[1], f / 4.0)
				focus.append(Vector3(p.x, w.terrain.height(p.x, p.y), p.y))
		w.update_colliders(focus)
		w._dt_stream(focus.map(func(v: Vector3) -> Vector2: return Vector2(v.x, v.z)), true)
		for i in 3: await physics_frame
		A.colliders(w.get_world_3d().direct_space_state, func(v: Dictionary) -> bool: return A.in_core(A.centroid(v.poly)))
	var t_end := Time.get_ticks_msec()
	var ranked: Array = A.ranked()
	var out := {"scope": "city" if city else "main_st_core", "counts": A.counts(), "stats": A.stats,
		"ms": {"build": t_build, "pairs": t_pairs - t0 - t_build, "skins": t_skins - t_pairs, "ground": t_ground - t_skins, "colliders": t_end - t_ground},
		"findings": ranked}
	DirAccess.make_dir_recursive_absolute(report.get_base_dir())
	var f := FileAccess.open(report, FileAccess.WRITE)
	f.store_string(JSON.stringify(out, "  "))
	f.close()
	print("GEOMETRY AUDIT %s: %d findings %s  stats %s  ms %s" % [out.scope, ranked.size(), JSON.stringify(out.counts), JSON.stringify(A.stats), JSON.stringify(out.ms)])
	for i in mini(top, ranked.size()):
		var e: Dictionary = ranked[i]
		print("  %3d %-15s sev %7.1f %s at (%.1f, %.1f)%s  %s  %s" % [i + 1, e.kind, e.sev, "CORE" if e.core else "    ", e.at[0], e.at[1], "" if e.y == null else " y %.1f" % e.y, e.ids, e.detail])
	print("GEOMETRY AUDIT report: ", report)
	quit(0)
