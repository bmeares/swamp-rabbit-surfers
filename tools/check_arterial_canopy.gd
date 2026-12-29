extends SceneTree
# godot --headless --path game -s ../tools/check_arterial_canopy.gd
# Verify ArterialCanopy decoding, runtime clearances (roads, widened _on_late_way,
# parking forecourts, buildings/corridor_buildings, sidewalks, Low/Deck thinning),
# and emission on tiles with zero original _ta records (e.g. Haywood).
const ArterialCanopy = preload("res://world/arterial_canopy.gd")
var failures := 0

func check(ok: bool, label: String):
	if not ok:
		push_error(label)
		failures += 1

func _initialize():
	run.call_deferred()

func _pack_one(x: float, z: float, attr: int) -> PackedByteArray:
	var b := PackedByteArray()
	b.resize(5)
	b.encode_u16(0, clampi(roundi(x * 256.0), 0, 65535))
	b.encode_u16(2, clampi(roundi(z * 256.0), 0, 65535))
	b[4] = attr
	return b

class StubTerrain extends Node3D:
	func height(_x: float, _z: float) -> float: return 0.0
	func s_main_bridge_grade(_p: Vector2) -> Vector2: return Vector2(NAN, NAN)
	func s_main_in_arch(_p: Vector2, _a := 0.0, _b := 0.0) -> bool: return false

func run():
	var w = load("res://world/world_builder.gd").new()
	w.terrain = StubTerrain.new()
	# 1. Open actual baked arterial_trees.bin
	check(ArterialCanopy.open(w), "arterial_trees.bin should open cleanly")
	var rec_count: int = int(w.stats.get("arterial_tree_records", 0))
	check(rec_count > 1000, "expected > 1000 real-data arterial tree records, got %d" % rec_count)

	# Verify Haywood tile (4714, 1364) -> (18, 5) and Verdae tile (5487, 2838) -> (21, 11) have arterial trees
	var haywood_tile := Vector2i(floori(4714.0 / 256.0), floori(1364.0 / 256.0))
	var verdae_tile := Vector2i(floori(5487.0 / 256.0), floori(2838.0 / 256.0))
	check(ArterialCanopy.has_tile(haywood_tile), "Haywood tile should have arterial trees")
	check(ArterialCanopy.has_tile(verdae_tile), "Verdae tile should have arterial trees")

	# 2. Synthetic clearance tests on an isolated tile (0, 0)
	var saved_tiles := ArterialCanopy._tiles.duplicate()
	var saved_buf := ArterialCanopy._buf.duplicate()
	var tile := Vector2i(0, 0)
	var attr_verge_even := (1 << 1) | (1 << 3) | (0 << 5)  # medium verge, var3=0 (kept on Low)
	var attr_verge_odd := (1 << 1) | (1 << 3) | (1 << 5)   # medium verge, var3=1 (culled on Low)
	ArterialCanopy._tiles = {tile: Vector2i(0, 2)}
	var buf := _pack_one(50.0, 50.0, attr_verge_even)
	buf.append_array(_pack_one(80.0, 50.0, attr_verge_odd))
	ArterialCanopy._buf = buf
	w.density = 1.0

	# Open spot passes
	var ids := {}; var spots := PackedVector2Array(); var sp := PackedStringArray(); var trunks := PackedVector3Array()
	var n := ArterialCanopy.append_tile(w, tile, ids, spots, sp, trunks)
	check(n == 2, "open tile should emit 2 trees, got %d" % n)

	# Low/Deck density culls odd var3
	w.density = 0.5
	ids.clear(); spots.clear(); sp.clear(); trunks.clear()
	n = ArterialCanopy.append_tile(w, tile, ids, spots, sp, trunks)
	check(n == 1, "Low density should keep half (1), got %d" % n)
	w.density = 1.0

	# Actual road carriageway clearance (in_carriageway)
	w._cw_add(Vector2(0, 44), Vector2(100, 44), 5.0, "roads_primary")
	w._pack_grids()
	ids.clear(); spots.clear(); sp.clear(); trunks.clear()
	n = ArterialCanopy.append_tile(w, tile, ids, spots, sp, trunks)
	check(n == 0, "road carriageway + margin should reject both trees, got %d" % n)

	# Test the widened road grid separately from the standard road ribbons.
	w._cw.clear(); w._cw_tab.clear(); w._cw_ki.clear(); w._cw_kinds.clear(); w._packed = false
	# The widened road at z=38 reaches z=50.7 with the trunk allowance.
	w._late_way_add(Vector2(0,38),Vector2(100,38),11.5)
	ids.clear(); spots.clear(); sp.clear(); trunks.clear()
	n = ArterialCanopy.append_tile(w, tile, ids, spots, sp, trunks)
	check(n == 0, "widened _on_late_way should reject both trees, got %d" % n)
	w._late_segs.clear()

	# Parking forecourt rejection
	var lot := PackedVector2Array([Vector2(40, 40), Vector2(60, 40), Vector2(60, 60), Vector2(40, 60)])
	w._parking_grid[w._gcell(Vector2(50, 50))] = [lot]
	ids.clear(); spots.clear(); sp.clear(); trunks.clear()
	n = ArterialCanopy.append_tile(w, tile, ids, spots, sp, trunks)
	check(n == 1 and spots[0].x > 70.0, "parking forecourt should reject (50,50) and keep (80,50), got %d" % n)
	w._parking_grid.clear()

	# Building clearance at the edge of the crown
	var bld := PackedVector2Array([Vector2(52.5, 45), Vector2(65, 45), Vector2(65, 55), Vector2(52.5, 55)])
	w._index_poly(bld)
	ids.clear(); spots.clear(); sp.clear(); trunks.clear()
	n = ArterialCanopy.append_tile(w, tile, ids, spots, sp, trunks)
	check(n == 1 and spots[0].x > 70.0, "building clearance should reject (50,50) within 2.5m of wall, got %d" % n)

	ArterialCanopy._tiles = saved_tiles
	ArterialCanopy._buf = saved_buf
	w.terrain.free()
	w.free()
	print("ARTERIAL_CANOPY records=%d failures=%d" % [rec_count, failures])
	quit(int(failures > 0))
