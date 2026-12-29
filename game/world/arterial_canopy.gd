extends RefCounted
## Selective real-data arterial corridor treeline, landscaped strips, parking islands
## and skyline fill (game/data/arterial_trees.bin, format ART1).
##
## Worker-safe once open() completes on the main thread: reads only immutable packed
## tables and WorldBuilder's finished road, parking, walk, building and keep grids.
## Clears actual carriageway widths (in_carriageway) and widened outer arterials
## (_on_late_way) so trunks stay clear of the surveyed 4–7 lane sections.

const DATA := "res://data/arterial_trees.bin"
const META := "res://data/arterial_trees.json"
const Canopy = preload("res://world/canopy.gd")

const STRATUM_ISLAND := 0
const STRATUM_VERGE := 1
const STRATUM_SKYLINE := 2
const STRATUM_WOOD_EDGE := 3

const ROAD_EXTRA_MARGIN := 0.8  # extra clearance beyond TREE_ROAD_MARGIN against actual carriageways
const STRUCT_PAD := [2.6, 3.6, 4.8]  # young / medium / mature trunk-to-building clearance, m

static var _tiles := {}
static var _buf := PackedByteArray()
static var _ready := false
static var _disabled := -1

static func enabled() -> bool:
	if _disabled < 0:
		var env := OS.get_environment("SRS_ARTERIAL_TREES")
		var off := env == "0" or "--no-arterial-trees" in OS.get_cmdline_user_args()
		_disabled = int(off)
	return _disabled == 0

static func open(w) -> bool:
	if not enabled() or w.trees_legacy:
		return false
	if _ready:
		w.stats.arterial_tree_records = _buf.size() / 5
		return true
	if not FileAccess.file_exists(DATA) or not FileAccess.file_exists(META):
		return false
	var meta = JSON.parse_string(FileAccess.get_file_as_string(META))
	if not meta is Dictionary:
		return false
	var raw := FileAccess.get_file_as_bytes(DATA).decompress(int(meta.bytes), FileAccess.COMPRESSION_DEFLATE)
	if raw.size() < 8 or raw.slice(0, 4).get_string_from_ascii() != "ART1":
		push_error("Missing or invalid arterial tree bake")
		return false
	var n := raw.decode_u32(4)
	var o := 8
	_tiles.clear()
	for i in n:
		_tiles[Vector2i(raw.decode_s16(o), raw.decode_s16(o + 2))] = Vector2i(raw.decode_u32(o + 4), raw.decode_u32(o + 8))
		o += 12
	_buf = raw.slice(8 + n * 12)
	_ready = true
	w.stats.arterial_tree_records = _buf.size() / 5
	return true

static func has_tile(k: Vector2i) -> bool:
	return _ready and enabled() and _tiles.has(k)

static func _species(stratum: int, ev: int, u: float) -> String:
	match stratum:
		STRATUM_ISLAND:
			if ev == 1:
				return "southern_magnolia"
			return "crepe_myrtle" if u < 0.42 else ("red_maple" if u < 0.70 else ("dogwood" if u < 0.86 else "willow_oak"))
		STRATUM_VERGE:
			if ev == 1:
				return "southern_magnolia" if u < 0.72 else "loblolly_pine"
			return "crepe_myrtle" if u < 0.32 else ("red_maple" if u < 0.62 else ("willow_oak" if u < 0.86 else "dogwood"))
		STRATUM_WOOD_EDGE:
			if ev == 1:
				return "loblolly_pine" if u < 0.85 else "southern_magnolia"
			return "willow_oak" if u < 0.50 else ("red_maple" if u < 0.84 else ("dogwood" if u < 0.94 else "crepe_myrtle"))
		_:  # STRATUM_SKYLINE
			if ev == 1:
				return "loblolly_pine" if u < 0.76 else "southern_magnolia"
			return "willow_oak" if u < 0.48 else ("red_maple" if u < 0.80 else ("dogwood" if u < 0.92 else "crepe_myrtle"))

static func _clears_structures(w, p: Vector2, pad: float) -> bool:
	var pad2 := pad * pad
	var lo: Vector2i = w._gcell(p - Vector2.ONE * pad)
	var hi: Vector2i = w._gcell(p + Vector2.ONE * pad)
	for x in range(lo.x, hi.x + 1):
		for z in range(lo.y, hi.y + 1):
			var cell := Vector2i(x, z)
			for rings: Array in [w.bld_grid.get(cell, []), w._keep_rings(cell)]:
				for ring: PackedVector2Array in rings:
					if not w._surface_bounds(ring).grow(pad).has_point(p):
						continue
					if Geometry2D.is_point_in_polygon(p, ring):
						return false
					for i in ring.size():
						var q := Geometry2D.get_closest_point_to_segment(p, ring[i - 1], ring[i])
						if p.distance_squared_to(q) < pad2:
							return false
	return true

static func append_tile(w, k: Vector2i, ids: Dictionary, spots: PackedVector2Array, species: PackedStringArray, trunks: PackedVector3Array) -> int:
	if not _ready or not enabled():
		return 0
	var e: Vector2i = _tiles.get(k, Vector2i.ZERO)
	if e.y == 0:
		return 0
	var r := RandomNumberGenerator.new()
	r.seed = hash(k) ^ 0x4A71E
	var t0 := Vector2(k) * float(w.TILE)
	var low: bool = w.density < 1.0
	var road_margin: float = w.TREE_ROAD_MARGIN + ROAD_EXTRA_MARGIN
	var added := 0
	for i in e.y:
		var o := (e.x + i) * 5
		var attr: int = _buf[o + 4]
		var var3 := attr >> 5
		if low and var3 % w.TREE_LOW_KEEP != 0:
			continue
		var p := t0 + Vector2(_buf.decode_u16(o), _buf.decode_u16(o + 2)) / 256.0
		var u := r.randf()
		var yaw := r.randf() * TAU
		if w._in_falls(p) or w._in_keep(p) or w._near_inv(p) or w._in_river_water(p) or w._in_pond(p) or w._story_clear(p):
			continue
		# Preserve open parking forecourts and actual road carriageways (including widened arterials).
		if w._on_parking(p) or w.in_carriageway(p, road_margin) or w._tree_on_walk(p) or not w._poly_at(p).is_empty():
			continue
		var stratum := (attr >> 3) & 3
		var ev := attr & 1
		var ai := mini((attr >> 1) & 3, 2)
		var sp := _species(stratum, ev, u)
		if sp == "crepe_myrtle" or sp == "dogwood":
			ai = 1  # young dogwood/crepe_myrtle read as 3 m shrubs at arterial scale; use medium ornamental crowns
		elif stratum == STRATUM_ISLAND or stratum == STRATUM_VERGE:
			ai = mini(ai, 1)
		var sc := 0.85 + float(var3) / 7.0 * 0.35
		var low_crown: bool = ai == 0 or sp == "crepe_myrtle" or sp == "dogwood"
		if not w._late_segs.is_empty() and w._on_late_way(p, w.LATE_CROWN[ai] * sc, low_crown):
			continue
		if not _clears_structures(w, p, STRUCT_PAD[ai]):
			continue
		var id: String = sp + "_" + w.AGE_NAMES[ai]
		if w._crown_over_walk(p, id, sc, false) != Vector2.ZERO:
			var lid := Canopy.limbed_id(id)
			if lid != "" and w._crown_over_walk(p, lid, sc, false) == Vector2.ZERO:
				id = lid
			else:
				continue
		var g: Vector3 = w._at(p)
		ids.get_or_add(id, []).append(Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3.ONE * sc), g))
		spots.append(p)
		species.append(id)
		if ai > 0 and (attr & 0x20) == 0:
			trunks.append(g + Vector3(0, 2.0, 0))
		added += 1
	return added
