extends SceneTree
# godot --headless --path game -s ../tools/check_street_canopy.gd
# Use the builder's actual grids and STA1 records without building a city.
const StreetCanopy = preload("res://world/street_canopy.gd")
var failures := 0

func check(ok: bool, label: String):
	if not ok:
		push_error(label)
		failures += 1

func _initialize():
	run.call_deferred()

func run():
	var w = load("res://world/world_builder.gd").new()
	var profiles: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/content/profiles.json"))
	check(StreetCanopy.mature_verge(profiles["EARLE STREET"]), "Earle should favor mature shade trees")
	check(not StreetCanopy.mature_verge(profiles["WEST END"]), "Young profile should stay young")

	# Record at (-1, 5), across the western tile edge from both probes.
	w._ta[Vector2i(-1, 0)] = Vector2i(0, 1)
	var peak := PackedByteArray([0, 255, 0, 5, StreetCanopy.LARGE_YARD | 32])
	w._ta_buf = peak
	w.density = 1.0
	check(StreetCanopy.displaced_peak(w, Vector2(1, 5)), "Lost peak in neighboring tile")
	check(not StreetCanopy.displaced_peak(w, Vector2(3, 5)), "Double-counted surviving peak")
	w.density = 0.5
	check(StreetCanopy.displaced_peak(w, Vector2(3, 5)), "Missed peak omitted by density")
	check(not StreetCanopy.displaced_peak(w, Vector2(5, 5)), "Peak outside crown")
	peak[4] |= 1
	w._ta_buf = peak
	check(not StreetCanopy.displaced_peak(w, Vector2(1, 5)), "Replaced an evergreen")

	w._cw_add(Vector2(0, 0), Vector2(100, 0), 3., "roads_residential")
	w._cw_add(Vector2(0, 50), Vector2(100, 50), 5., "roads_primary")
	var p := Vector2(61, 8)
	check(StreetCanopy.beside_homes(w, p), "Missing road before grid packing")
	w._pack_grids()
	check(StreetCanopy.beside_homes(w, p), "Missing packed residential road")
	check(not StreetCanopy.beside_homes(w, Vector2(61, 4)), "Too close to lane")
	check(not StreetCanopy.beside_homes(w, Vector2(61, 59)), "Primary road treated as residential")

	# The nearest roof edge crosses the crown in another 64 m grid cell.
	var roof := PackedVector2Array([Vector2(69, 1), Vector2(89, 1), Vector2(89, 17), Vector2(69, 17)])
	check(StreetCanopy.oak_fits(w, p, 1.), "Open planting site blocked")
	w._keep_grid[Vector2i(1, 0)] = [roof]
	check(not StreetCanopy.oak_fits(w, p, 1.), "Missed final roof edge")
	w._keep_grid.clear()
	w._index_poly(roof)
	check(not StreetCanopy.oak_fits(w, p, 1.), "Missed survey footprint")
	check(StreetCanopy.oak_fits(w, p, .85), "Smaller crown should fit")
	w.free()
	print("STREET_CANOPY failures=", failures)
	quit(int(failures > 0))
