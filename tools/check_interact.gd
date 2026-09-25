# Interactivity (game/interact/): the disturbance field fills when the rider moves through grass and
# decays; entering the Reedy at a reach switches to swim (wheels parked, returned), the swimmer climbs out
# at a bank; in the Falls Park lower pool the swimmer can't pass the lip; a glide launched from the Honor
# Tower deck lands within 90 s under 3 m/s down (map fast travel blocked meanwhile); the Three Parks Loop
# checkpoints pay only in order; a tree shake drops a nut once per game day. Backs up user://save.json.
# Run: godot --headless --path game -s ../tools/check_interact.gd
extends SceneTree

var main: Node
var p: CharacterBody3D
var ix: Node
var bad := 0

func ok(name: String, pass_: bool, info: String):
	print("%-8s %s  %s" % [name, "ok  " if pass_ else "FAIL", info])
	bad += int(not pass_)

func frames(n: int):
	for i in n:
		await physics_frame

func press(a: String):
	Input.action_press(a)
	await physics_frame
	await physics_frame
	Input.action_release(a)
	await physics_frame

func face(d: Vector2):
	p.rotation = Vector3(0, atan2(-d.x, -d.y), 0)

func put(v: Vector3):
	p.global_position = v
	p.velocity = Vector3.ZERO
	p.speed = 0.0
	await frames(8)

func bucks() -> int:
	return int(main.econ[main.multiplayer.get_unique_id()].bucks)

func _initialize():
	var backup := FileAccess.get_file_as_string("user://save.json") if FileAccess.file_exists("user://save.json") else ""
	DirAccess.remove_absolute("user://save.json")
	main = load("res://main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	main._offline()
	await process_frame
	ix = root.get_node("Interact")
	ix.enabled = true
	p = main.me()
	main.env.frozen = true
	main.env.set_hour(12.0)
	await frames(5)
	var w: Node3D = main.get_node("World")
	var sh: int = w.foliage_mats.values().filter(func(m): return m.shader == ix.field.shader).size()
	ok("shader", sh == w.foliage_mats.size() and sh > 0, "%d/%d foliage materials on foliage_wind_disturb (groundcover flatten=1: %d)" % [sh, w.foliage_mats.size(),
		w.foliage_mats.values().filter(func(m): return m.get_shader_parameter("flatten") == 1.0).size()])
	# 1. field: sprint from one trail-edge grass cluster to a neighbour 4-10 m away
	var gs: Array = w.nature.get("grass_cluster_1", [])
	var a := Vector2.ZERO
	var b := Vector2.ZERO
	for i in range(0, gs.size(), 7):
		a = Vector2(gs[i].origin.x, gs[i].origin.z)
		for j in range(i + 1, mini(i + 40, gs.size())):
			var q := Vector2(gs[j].origin.x, gs[j].origin.z)
			if q.distance_to(a) > 4.0 and q.distance_to(a) < 10.0 and ix.swim.water_at(a).depth == 0.0 and ix.swim.water_at(q).depth == 0.0:
				b = q
		if b != Vector2.ZERO:
			break
	await put(main.ground(a) + Vector3.UP * 0.3)
	face(b - a)
	Input.action_press("move_forward")
	Input.action_press("sprint")
	await frames(50)
	var pk: float = ix.field.peak()
	var here: Vector2 = ix.field.at(ix.xz(p.global_position) - Vector2(-p.global_transform.basis.z.x, -p.global_transform.basis.z.z) * 0.8)
	Input.action_release("move_forward")
	Input.action_release("sprint")
	await frames(130)
	ok("field", pk > 0.3 and here.length() > 0.1 and ix.field.peak() < 0.02 and ix.field.rustles > 0,
		"peak %.2f while sprinting (behind rider %.2f), %.3f after 2.2 s still; wind %s; rustle events %d%s" % [pk, here.length(), ix.field.peak(), ix.field.wind, ix.field.rustles,
		" (Audio has no \"rustle\" stream)" if ix.field.rustle_missing else ""])
	# 2. swim: a Reedy reach well away from the falls, arriving on the bike
	var s: Node = ix.swim
	var reach := Vector2.ZERO
	var bank := Vector2.ZERO
	for line in main.wj.river:
		for k in range(0, line.size() - 1):
			var c := Vector2(line[k][0], line[k][1])
			var c2 := Vector2(line[k + 1][0], line[k + 1][1])
			if c.length() < 600.0 or c.distance_to(c2) < 8.0 or s.water_at(c).kind != "river" or s.water_at(c).depth < 1.9:
				continue
			var side := (c2 - c).normalized().orthogonal()
			if s.water_at(c + side * 10.0).depth == 0.0 and w.terrain.height(c.x + side.x * 10.0, c.y + side.y * 10.0) - s.water_at(c).surface < 0.8:
				reach = c
				bank = side
				break
		if reach != Vector2.ZERO:
			break
	p.mode = "bike"
	await put(main.ground(reach - bank * 0.5) + Vector3.UP * 0.15)
	var in_swim: bool = s.swimming
	var parked_ok: bool = is_instance_valid(s.marker) and p.mode == "walk"
	face(bank)
	Input.action_press("move_forward")
	var n := 0
	while (s.swimming or s._clip_t > 0.0) and n < 60 * 25:
		await physics_frame
		n += 1
	Input.action_release("move_forward")
	await frames(5)
	ok("swim", in_swim and parked_ok and not s.swimming and s.exits >= 1 and p.mode == "bike" and s.water_at(ix.xz(p.global_position)).depth < 1.2,
		"reach at %s: swim=%s bike parked=%s clip=%s; climbed out after %.1f s at %s, mode %s, drips %s%s" % [reach.round(), in_swim, parked_ok, ix.clip("swim", "walk"), n / 60.0,
		ix.xz(p.global_position).round(), p.mode, p.has_node("interact_drip"), " (Audio has no \"splash\" stream)" if s.splash_missing else ""])
	# 3. the falls lip: sprint upstream in the lower pool for 12 s
	var fx: Transform3D = s._falls
	p.mode = "walk"
	await put(fx * Vector3(0, s.POOL_SURF + 0.1, -20))
	var pool_in: bool = s.swimming
	var up := fx.basis * Vector3.BACK
	face(Vector2(up.x, up.z))
	Input.action_press("move_forward")
	Input.action_press("sprint")
	var top := -INF
	for i in 60 * 12:
		await physics_frame
		top = maxf(top, (fx.affine_inverse() * p.global_position).z)
	Input.action_release("move_forward")
	Input.action_release("sprint")
	ok("lip", pool_in and s.swimming and top < s.LIP_Z, "lower pool swim=%s; 12 s sprinting upstream reached local z %.1f (lip %.0f), still swimming=%s" % [pool_in, top, s.LIP_Z, s.swimming])
	await put(fx * Vector3(0, 2, -80))  # out of the water (teleport exit)
	# 4. glide from the Honor Tower deck
	var g: Node = ix.glide
	var vp: Vector3 = w.elevators[0][1] if w.elevators else Vector3.ZERO
	var base: Vector3 = w.elevators[0][0] if w.elevators else Vector3.ZERO
	await put(vp + Vector3.UP * 0.2)
	await frames(20)
	face(Vector2(vp.x - base.x, vp.z - base.z).normalized())
	await press("jump")
	var launched: bool = g.active
	if main.map:
		main.map.visible = true
	await process_frame
	await process_frame
	var blocked: bool = main.map != null and not main.map.visible
	var t0 := Time.get_ticks_msec()
	while g.active and Time.get_ticks_msec() - t0 < 90000:
		await physics_frame
	var secs := (Time.get_ticks_msec() - t0) / 1000.0
	ok("glide", w.elevators.size() > 0 and launched and blocked and not g.active and g.landings == 1 and -g.last_vy < 3.0 and g.hard == 0,
		"Honor Tower deck y %.1f: launched=%s map blocked=%s; landed after %.1f s, %.0f m out, touchdown %.2f m/s down, clip %s, wing %s" % [vp.y, launched, blocked, secs,
		Vector2(p.global_position.x - vp.x, p.global_position.z - vp.z).length(), -g.last_vy, ix.clip("glide", "fly"), "glb" if g.WINGS.any(func(pth): return ResourceLoader.exists(pth)) else "placeholder arc"])
	# 5. Three Parks Loop: out of order pays nothing, in order pays each
	var lp: Node = ix.loop
	var order := []
	var gains := []
	if lp.route.size() > 0:
		await put(lp.route[lp.cp_idx[1]] + Vector3.UP * 0.5)
		order.append(lp.paid.size())
		for k in 3:
			var b0 := bucks()
			await put(lp.route[lp.cp_idx[k]] + Vector3.UP * 0.5)
			gains.append(bucks() - b0)
	ok("loop", order == [0] and lp.paid.map(func(e): return e[0]) == [0, 1, 2] and gains.all(func(x): return x >= lp.BUCKS),
		"route %.1f mi, %d points, %d wayfinding signs (first: %s); Falls first paid %s; in order paid %s, bucks +%s" % [lp.length_m() / lp.MI, lp.route.size(), lp.signs.size(),
		lp.signs[0][1].replace("\n", " / ") if lp.signs else "-", order, lp.paid.map(func(e): return e[0]), gains])
	# 6. tree shake: once per game day per tree
	var t: Node = ix.touch
	var ti := -1
	for i in w.tree_spots.size():
		if w.tree_spots[i].distance_to(ix.xz(main.lm.unity_park)) < 300.0 and s.water_at(w.tree_spots[i]).depth == 0.0:
			ti = i
			break
	await put(main.ground(w.tree_spots[ti] + Vector2(1.2, 0)) + Vector3.UP * 0.3)
	var d0: int = t.drops
	await press("use")
	var first: int = t.drops - d0
	await press("use")
	var again: int = t.drops - d0
	main.env.day += 1
	await press("use")
	var next_day: int = t.drops - d0
	ok("shake", t.shakes >= 3 and first == 1 and again == 1 and next_day == 2, "tree %d (%s): shakes %d, nut drops day1 %d, repeat %d, next day %d" % [ti, w.tree_species[ti], t.shakes, first, again, next_day])
	print("clips: swim->%s tread->%s climb_out->%s dive->%s glide->%s" % [ix.clip("swim", "walk"), ix.clip("tread", "idle"), ix.clip("climb_out", "-"), ix.clip("dive", "swim/walk"), ix.clip("glide", "fly")])
	if backup != "":
		var f := FileAccess.open("user://save.json", FileAccess.WRITE)
		f.store_string(backup)
	else:
		DirAccess.remove_absolute("user://save.json")
	print("FAIL %d" % bad if bad else "PASS")
	quit(1 if bad else 0)
