extends SceneTree
## Run with tools/run_check.sh check_corridor_buildings. No city bake required.
const SURVEY := preload("res://world/corridor_buildings.gd")
var failures := 0

func _initialize():
	run.call_deferred()

func check(ok: bool, label: String):
	print("CORRIDOR ", "PASS " if ok else "FAIL ", label)
	if not ok: failures += 1

# Fixed entrance centres from the painted bay grid. Three shops sharing a
# single Wade Hampton wall span more than a metre of relief. Also check the
# low Laurens strip, an office and a Woods Lake loading bay.
func check_sills(w):
	var points := [Vector2(2332.45, -2574.21), Vector2(2343.16, -2582.52), Vector2(2353.88, -2590.83),
			Vector2(3292.62, 41.03), Vector2(3207.94, -3.83), Vector2(5104.10, -1112.24)]
	var tiles := {}
	for p: Vector2 in points:
		var k: Vector2i = w._tkey(p)
		if not w._bspecs.has(k):
			check(false, "missing entrance tile at %s" % p)
			continue
		if not tiles.has(k):
			w._boxes_emit(k)
			var st: SurfaceTool = w._st("buildings", p, Color.WHITE, true)
			tiles[k] = st.commit_to_arrays()
		var verts: PackedVector3Array = tiles[k][Mesh.ARRAY_VERTEX]
		var uv: PackedVector2Array = tiles[k][Mesh.ARRAY_TEX_UV]
		var uv2: PackedVector2Array = tiles[k][Mesh.ARRAY_TEX_UV2]
		var passed := false
		for i in range(0, verts.size(), 3):
			var a := verts[i]
			var b := verts[i + 1]
			if a.y != b.y or verts[i + 2].y <= b.y: continue
			if p.distance_to(Geometry2D.get_closest_point_to_segment(p, Vector2(a.x, a.z), Vector2(b.x, b.z))) > .02: continue
			var sill := a.y - uv2[i].x if uv[i].y < 0. else uv2[i].x
			var ground: float = w.terrain.height(p.x, p.y)
			passed = a.y < ground and ground - sill <= .5 and sill <= ground + .02 and verts[i + 2].y - sill > 3.32
			break
		check(passed, "wall reaches ground and painted sill meets grade at %s" % p)

func run():
	var w = load("res://world/world_builder.gd").new()
	w.world_json = JSON.parse_string(FileAccess.get_file_as_string("res://data/world.json"))
	load("res://world/deck_clean.gd").clean(w.world_json)
	w.terrain = load("res://world/terrain.gd").new(true)
	w.prepare_ground_raster(false)
	var state: int = w.rng.state
	var started := Time.get_ticks_usec()
	SURVEY.install(w)
	var elapsed := (Time.get_ticks_usec() - started) / 1000.
	check(w.stats.corridor_buildings > 3000 and w.stats.corridor_reserved == 0,
			"%d shells across %d tiles in %.1f ms" % [w.stats.corridor_buildings, w._bspecs.size(), elapsed])
	check(w.rng.state == state, "does not change world RNG")
	# Same encoding as the global build cache. An invalid method reference
	# would turn into a silent empty tile on the next launch.
	for key in ["_bspecs", "_later", "bld_grid", "corridor_large"]:
		var value = w._bc_dec(bytes_to_var(var_to_bytes(w._bc_enc(w.get(key)))))
		w.set(key, value)
	check(w._bc_fail == "" and "corridor_large" in w._bc_vars(), "build-cache round trip")
	var gaps := 0
	var clipped := 0
	var entrances := 0
	var invalid := 0
	var missed := 0
	var uses := {}
	var large := 0
	for k: Vector2i in w._bspecs:
		var emitters: Array = w._later[k]
		if emitters.size() != 1 or emitters[0].get_method() != &"_boxes_emit" or emitters[0].get_bound_arguments() != [k]:
			invalid += 1
		for spec in w._bspecs[k]:
			var ring: PackedVector2Array = spec[0]
			var tag: int = spec[2].a8 >> 5
			uses[tag] = uses.get(tag, 0) + 1
			var tris := Geometry2D.triangulate_polygon(ring)
			if tris.size() != 3 * (ring.size() - 2) or Geometry2D.is_polygon_clockwise(ring):
				if invalid < 4: print("Bad roof ", ring[0], " ", tris.size())
				invalid += 1
				continue
			var inside := (ring[tris[0]] + ring[tris[1]] + ring[tris[2]]) / 3.
			if w._area(ring) >= 6000.0: large += 1
			if w._poly_at(inside) != ring:
				missed += 1
			var low := INF
			var high := -INF
			for p in ring:
				var y: float = w.terrain.height(p.x,p.y)
				low = minf(low,y)
				high = maxf(high,y)
			var height: float = high + spec[1] - low + .3
			var style: Array = w.FOOT.door_style(height, spec[3], spec[2])
			for i in ring.size():
				var a := ring[i-1]
				var b := ring[i]
				var normal := (b - a).orthogonal().normalized()
				var length := a.distance_to(b)
				for x in w.FOOT.doors(length, height, style, spec[2].a8, normal):
					entrances += 1
					if minf(x, length - x) < (1.85 if tag == 2 else .85): clipped += 1
				var count := ceili(a.distance_to(b) * 2.)
				for j in count:
					var p := a.lerp(b, float(j) / count)
					var y: float = w.terrain.height(p.x,p.y)
					if y < low - .3 or y > high + spec[1] - 2.5:
						if gaps < 4: print("Bad wall ", p, " ", [low, high, y])
						gaps += 1
						break
	check(gaps == 0, "%d walls with a gap or buried roof on the graded terrain" % gaps)
	check(invalid == 0 and uses.size() == 6, "one emitter per tile, complete roofs and uses %s" % [uses])
	check(missed == 0 and large > 0 and w.corridor_large.size() == large,
			"%d unrecognized shells including %d large sites" % [missed, large])
	check(entrances > 30000 and clipped == 0, "%d of %d doors clipped at a corner" % [clipped, entrances])
	check_sills(w)
	var total: int = w.stats.corridor_buildings
	SURVEY.install(w)
	check(w.stats.corridor_buildings == 0 and w.stats.corridor_reserved == total, "occupied sites cannot duplicate")
	w._pack_boxes()
	var restored := 0
	for tile in w._bspecs.values(): restored += tile.off.size() - 1
	check(restored == total, "far-field packed count %d" % restored)
	w.terrain.free()
	w.free()
	quit(1 if failures else 0)
