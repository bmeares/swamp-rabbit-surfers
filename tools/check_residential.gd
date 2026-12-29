extends SceneTree
# godot --headless --path game -s ../tools/check_residential.gd -- --no-build-cache
# Exercise the world builder, its door catalog and a streamed Woodside tile.
const EAST := Vector2(-2127.1, -1380.2)
const CENTER := Rect2(1985., 480., 92., 131.)
var failures := 0

func check(ok: bool, message: String):
	if ok: return
	if failures < 12: push_error(message)
	failures += 1

func _initialize(): call_deferred("run")

func run():
	var w = load("res://world/world_builder.gd").new()
	w.name = "World"
	w.stream_focus = EAST
	root.add_child(w)
	w.set_process(false)
	if not w.stats.has("residential"):
		push_error("Residential survey was not installed")
		quit(1)
		return
	var stats: Dictionary = w.stats.residential
	print("RESIDENTIAL ", stats)
	check(stats.homes >= 9500 and stats.flags > 5000 and stats.beds > 400, "City coverage or frontages missing")
	check(stats.fitted_walks >= 1300, "Lost walks from fitted porches to sidewalks or curbs")
	for key in ["WOODSIDE", "NICHOLTOWN", "GOWER ESTATES", "GREATER SULLIVAN", "CROFTSTONE", "GREENLINE-SPARTANBURG", "PLEASANT VALLEY"]:
		check(stats.districts.get(key, 0) >= (700 if key == "NICHOLTOWN" else 60), "Missing housing in " + key)
	var city = JSON.parse_string(FileAccess.get_file_as_string("res://data/world.json"))
	var east := PackedVector2Array()
	for r in city.roads:
		if r.name == "East 8th Street":
			for q in r.pts: east.append(Vector2(q[0], q[1]))
	check(east.size() >= 2, "Missing East 8th centerline")
	# Exercise the real house entry index independently of NPC schedules.
	# Use no named homes here so we can check the entire previous sequence.
	var life = load("res://content/lifestyle.gd").new()
	# Keep this fixture off-tree. _ready would normally parent these nodes.
	for node in [life.layer, life.singer, life.backing]:
		life.add_child(node)
	life.main = root
	life.catalog = {"homes":[], "venues":[]}
	life.doorstep = load("res://content/doorstep.gd").new()
	var doors := {}
	for entry in life.all_entries():
		check(not doors.has(entry.id), "Duplicate door " + entry.id)
		doors[entry.id] = Vector2(entry.x, entry.z)
	# Compare physical entrances against the released pack, independently
	# of the current kit order. A removed lot must not donate its serial.
	var old: Array = JSON.parse_string(FileAccess.get_file_as_string("res://data/content/door_ids_272.json"))
	check(old.size() == 5002, "Legacy visit table is incomplete")
	var existing := 0
	var by_way := {}
	var moved := 0
	var retired := 0
	for i in old.size():
		if old[i].size() == 3:
			var way: String = old[i][2]
			check(not by_way.has(way), "Duplicate survey way " + way)
			by_way[way] = "house_%d" % i
			continue
		var id := "house_%d" % i
		if i == 4877: # Old porch inside the restored Mills Mill.
			check(not doors.has(id), "Removed mill porch donated its visit")
			continue
		check(doors.has(id), "Lost an unchanged porch " + id)
		if not doors.has(id): continue
		var q := Vector2(old[i][0], old[i][1]) * .1
		check(q.distance_to(doors[id]) < .072, "Visit %s moved away from %s" % [id,q])
		existing += 1
	check(doors.get("house_5", Vector2.INF).distance_to(Vector2(-1661.,-527.77)) < .02, "West Greenville visit moved")
	var added := 0
	var sides := [0,0]
	var cottages := 0
	var tiles := {}
	for id: String in w.kits:
		if not w.house_catalog.has(id): continue
		var entry: Array = w.house_catalog[id].markers_godot_m.entrance
		var first: int = stats.first.get(id, w.kits[id].size())
		for i in w.kits[id].size():
			var xf: Transform3D = w.kits[id][i]
			var c := Vector2(xf.origin.x, xf.origin.z)
			var d := xf * Vector3(entry[0], entry[1], entry[2])
			var door := Vector2(d.x, d.z)
			var way: String = w.house_ways.get(c, "")
			if by_way.has(way):
				var visit: String = by_way[way]
				check(doors.get(visit) == door, "Wrong house for %s, %s" % [visit,way])
				var outward := Vector2(-xf.basis.z.x, -xf.basis.z.z).normalized()
				check(not w.in_carriageway(door + outward * 1.5, .65), "Moved porch in road " + way)
				by_way.erase(way)
				moved += 1
			if i < first: continue
			added += 1
			var key := "house_lot_%d_%d" % [roundi(c.x*10.), roundi(c.y*10.)]
			check(doors.get(key) == door, "Missing door at %s" % c)
			var facing := Vector2(-xf.basis.z.x, -xf.basis.z.z).normalized()
			check(not w.in_carriageway(door+facing*1.5, .65), "Door in roadway at %s" % c)
			var roof: PackedVector2Array = w._kit_home_poly(id, xf, Vector3.ZERO)
			check(not w.trail_corridor_hit(roof, w.SRT_CLEAR), "Trail overlap at %s" % c)
			check(not CENTER.intersects(w._surface_bounds(roof)), "Community grounds overlap at %s" % c)
			check(not w._poly_at(c).is_empty(), "Unindexed home at %s" % c)
			if c.distance_squared_to(EAST) > 300.*300.: continue
			var closest := Vector2.INF
			for j in east.size()-1:
				var q := Geometry2D.get_closest_point_to_segment(c, east[j], east[j+1])
				if c.distance_squared_to(q) < c.distance_squared_to(closest): closest = q
			if c.distance_to(closest) > 25.: continue
			sides[int(c.y > closest.y)] += 1
			if id.begins_with("house_mill_cottage"): cottages += 1
			tiles[w._tkey(c)] = true
			check(w._kit_boxes[id].size() >= 2, "Missing shell/porch collision at %s" % c)
	# An outbuilding, a shop or a house without a safe, fitted porch
	# has no visit. A new address cannot inherit its old serial.
	for id in by_way.values():
		check(not doors.has(id), "Old visit survived without its house " + id)
		retired += 1
	check(doors.has("house_911"), "Restoring the mill envelope lost the separate Talley Street visit")
	check(existing == 4671 and moved == 273 and retired == 57 and added == stats.homes, "Legacy or supplemental door count changed")
	print("RESIDENTIAL doors unchanged=", existing, " moved=", moved, " retired=", retired + 1, " new=", added, " East 8th sides=", sides, " cottages=", cottages)
	check(sides[0] + sides[1] == 35 and mini(sides[0],sides[1]) >= 15 and cottages >= 20, "Incomplete East 8th rows")
	for tile in tiles:
		check(w.tiles.has(tile) and w.tile_bodies.has(tile), "Missing streamed tile or collision %s" % tile)
	life.doorstep.free()
	life.free()
	print("RESIDENTIAL ", "PASS" if failures == 0 else "FAIL", " problems=", failures)
	quit(int(failures > 0))
