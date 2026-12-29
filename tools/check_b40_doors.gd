extends SceneTree
# b40 HOME: every "Enter ..." trigger sits at its building's front door (Bennett saw the prompt out in the street).
# Lists every enter trigger (content/lifestyle.gd entries + the cottage) with its distance to the facade, whether its
# zone touches a carriageway, and checks the prompt shows at the door and not 4 m out in the street.
#   tools/run_check.sh --timeout=300 check_b40_doors          (CSV: build/b40/home/door_triggers.csv)
var main: Node
var fails := 0
var passes := 0

func check(ok: bool, label: String):
	print("B40D ", "PASS " if ok else "FAIL ", label)
	if ok: passes += 1
	else: fails += 1

func _initialize(): call_deferred("run")

func run():
	load("res://world/env.gd").save_quality("Basic")
	main = load("res://main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	# The title loads without a world. Start offline play before waiting
	# for its buildings and the active player.
	main._offline()
	await process_frame
	if main.menus and main.menus.title_ui: main.menus.hide_title()
	var deadline := Time.get_ticks_msec() + 240000
	while not (main.world_ready and main.me() != null):
		if Time.get_ticks_msec() >= deadline:
			push_error("Door check timed out before the city and rider loaded")
			quit(1)
			return
		await process_frame
	for i in 10: await physics_frame
	var w: Node = main.get_node("World")
	var life = main.lifestyle
	var p: Node3D = main.me()
	var all: Array = life.all_entries()
	var csv := PackedStringArray(["id,name,kind,door_x,door_z,nx,nz,facade_m,zone_in_road,ok"])
	var kinds := {}
	var worst := 0.0
	var no_face := []
	var in_road := []
	var far := []
	for v in all:
		var k := str(v.get("kind", ""))
		kinds[k] = int(kinds.get(k, 0)) + 1
		if k == "vendor": continue
		if not v.has("nx"):
			no_face.append(str(v.id))
			continue
		var door := Vector2(float(v.x), float(v.z))
		var n := Vector2(float(v.nx), float(v.nz))
		var fd := 0.0 if v.get("no_facade", false) else _facade_dist(w, door, str(v.id))
		if v.get("no_facade", false): print("B40D no footprint (landmark hall), zone faces the street: ", v.id)
		var mid: Vector2 = door + n * float(life.DOOR_DEPTH) * 0.5
		var road: bool = w.in_carriageway(mid, 0.0)
		if road: in_road.append(str(v.id))
		if fd > 1.2: far.append("%s %.1f m" % [v.id, fd])
		if fd < INF: worst = maxf(worst, fd)
		csv.append("%s,%s,%s,%.2f,%.2f,%.3f,%.3f,%.2f,%s,%s" % [v.id, str(v.name).replace(",", " "), k, door.x, door.y, n.x, n.y, fd if fd < INF else -1.0, road, not road and fd <= 1.2])
	print("B40D triggers by kind ", kinds)
	check(no_face.is_empty(), "every building trigger has a door facing (%d without: %s)" % [no_face.size(), no_face.slice(0, 8)])
	check(far.size() <= maxi(2, all.size() / 200), "triggers sit on their facade (worst %.2f m; %d over 1.2 m: %s)" % [worst, far.size(), far.slice(0, 10)])
	print("B40D zones over a carriageway: ", in_road)
	check(in_road.is_empty(), "trigger zones stay off the carriageway (%d of %d touch it; b40 POLISH2: none)" % [in_road.size(), all.size()])
	print("B40D porch steps (world_builder _porch_fix): ", w.stats.get("porch", {}))
	# functional: at the door the prompt shows; 4 m out (the street side) it doesn't
	var shown := 0
	var street := 0
	var tried := 0
	var miss := []
	for i in range(0, all.size(), maxi(1, all.size() / 300)):
		var v: Dictionary = all[i]
		if not v.has("nx"): continue
		tried += 1
		var door := Vector2(float(v.x), float(v.z))
		var n := Vector2(float(v.nx), float(v.nz))
		var y: float = float(v.y) if v.has("y") else main.ground(door, false, false).y
		var at := door + n * 0.8
		p.global_position = Vector3(at.x, y, at.y)
		var e: Dictionary = life.entry(p)
		if str(e.get("id", "")) == str(v.id): shown += 1
		elif miss.size() < 6: miss.append(str(v.id) + "→" + str(e.get("id", "none")))
		var out := door + n * 4.0
		p.global_position = Vector3(out.x, y, out.y)
		if str(life.entry(p).get("id", "")) == str(v.id): street += 1
	check(shown >= tried - maxi(1, tried / 100), "at the door (0.8 m out) the building's own prompt shows (%d / %d; %s)" % [shown, tried, miss])
	check(street == 0, "4 m out from the door, no prompt for that building (%d of %d still showed)" % [street, tried])
	# the cottage: the same zone
	var home: Node = get_first_node_in_group("home")
	if home:
		main.save.get_or_add("home", {})["key"] = true
		var d: Vector3 = home.door_world()
		var nn: Vector3 = home.lot_xf.basis.z.normalized()
		p.global_position = d + nn * 0.8
		var at_door: bool = home.near_door(p)
		p.global_position = d + nn * 4.0
		var out_door: bool = home.near_door(p)
		check(at_door and not out_door, "the cottage door prompt shows on the porch and not out on the walk")
		csv.append("b36_home,Your cottage,cottage,%.2f,%.2f,%.3f,%.3f,0.00,%s,true" % [d.x, d.z, nn.x, nn.z, w.in_carriageway(Vector2(d.x, d.z) + Vector2(nn.x, nn.z) * 0.75, 0.0)])
	var dir := ProjectSettings.globalize_path("res://").path_join("../build/b40/home")
	DirAccess.make_dir_recursive_absolute(dir)
	var f := FileAccess.open(dir.path_join("door_triggers.csv"), FileAccess.WRITE)
	if f: f.store_string("\n".join(csv) + "\n")
	print("B40D csv rows ", csv.size() - 1)
	print("B40D DONE %d passed, %d failed" % [passes, fails])
	quit(1 if fails > 0 else 0)

# Distance from the door point to the nearest building edge (footprints, city massing, or the house kit's front wall
# for neighbourhood houses: their door is the kit's entrance marker).
func _facade_dist(w: Node, q: Vector2, id: String) -> float:
	var best := INF
	if id.begins_with("house_") or id.begins_with("mchan"):
		return 0.0 if _near_house_entrance(w, q) else INF
	var polys: Array = []
	for dx in range(-1, 2):
		for dz in range(-1, 2):
			polys.append_array(w.bld_grid.get(w._gcell(q + Vector2(dx, dz) * 30.0), []))
	for e in w.dt_polys:
		if (e[1] as Rect2).grow(20.0).has_point(q): polys.append(e[0])
	for poly: PackedVector2Array in polys:
		for i in poly.size():
			best = minf(best, q.distance_to(Geometry2D.get_closest_point_to_segment(q, poly[i], poly[(i + 1) % poly.size()])))
	return best

var _ent_cache := {}
func _near_house_entrance(w: Node, q: Vector2) -> bool:
	if _ent_cache.is_empty():
		for id in w.kits:
			if not str(id).begins_with("house_"): continue
			var md: Dictionary = w.house_catalog.get(id, {})
			if md.is_empty(): continue
			var ent: Array = md.get("markers_godot_m", {}).get("entrance", [0, 0, 0])
			for xf: Transform3D in w.kits[id]:
				var d: Vector3 = xf * Vector3(ent[0], ent[1], ent[2])
				var point := Vector2(d.x, d.z)
				_ent_cache.get_or_add(Vector2i(point.floor()), []).append(point)
	var cell := Vector2i(q.floor())
	for dx in range(-1, 2):
		for dz in range(-1, 2):
			for e: Vector2 in _ent_cache.get(cell + Vector2i(dx, dz), []):
				if e.distance_to(q) < 0.3: return true
	return false
