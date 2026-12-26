extends SceneTree
# b37 MOVE checks: (1) Swamp Rabbit ear hops on foot and on every ground vehicle (0 / 3 / 14 ears), the helmet beads dim
# per hop and relight on landing; (2) vehicles are solid: land on a car roof and be carried, a moving car's front knocks
# the rider down (cars stop, calm get-up, no explosion), a slow side bump only pushes.
# XDG_DATA_HOME=$(mktemp -d /tmp/srs-data.XXXXXX) godot --headless --path game --fixed-fps 60 -s res://player/tests/check_b37_move.gd -- --cam
# Stills (a GPU: the Mac): add `--render --out=/abs/dir`.
var main: Node
var p: CharacterBody3D
var fails := 0
var passes := 0
var render := false
var out_dir := "user://b37_move"
var hops_seen := 0

func check(ok: bool, label: String):
	print("B37M ", "PASS " if ok else "FAIL ", label)
	if ok: passes += 1
	else: fails += 1

var peak_y := -INF
func frames(n: int):
	for i in n:
		await physics_frame
		peak_y = maxf(peak_y, p.global_position.y if p else -INF)

func shot(name: String, settle := 12):
	if not render: return
	for i in settle: await process_frame
	await RenderingServer.frame_post_draw
	root.get_viewport().get_texture().get_image().save_png(out_dir.path_join(name + ".png"))
	print("B37M still ", name)

func _initialize(): call_deferred("run")

func _place(at: Vector3):
	p.global_position = at + Vector3.UP * 0.3
	p.velocity = Vector3.ZERO
	p._cam_fresh = true

func set_ears(n: int):
	var ids := []
	for i in n: ids.append("test_%d" % i)
	main.save.rabbit_ears = ids
	main.econ[1] = main.save

# Direct placements skip the normal pre-move sample. Start the sweep at the new
# position, with the car's current velocity and the active quality's tick rate.
func sample_contact():
	p.contact._leave()  # A preceding drop onto the roof can have seated the rider again.
	var dt := 1.0 / Engine.physics_ticks_per_second
	p.contact._list_frame = -1
	p.contact.carry(dt)
	p.contact.after_move(dt)

func on_hop(_i: int):
	hops_seen += 1

# Jump, then mash Jump in the air; returns [hops fired, beads lit at the apex run's end, beads total]
func hop_run(mode: String, ears: int, snap := "") -> Array:
	set_ears(ears)
	p.mode = mode
	p.speed = 0.0
	var g: Vector3 = main.ground(Vector2(p.global_position.x, p.global_position.z))
	_place(g)
	await frames(20)
	hops_seen = 0
	var n_lit := -1
	var y0: float = p.global_position.y
	peak_y = y0
	# b40: the head ears are gone; the HUD draws the hop icons
	Input.action_press("jump")
	await frames(ceili(.30 * Engine.physics_ticks_per_second))
	Input.action_release("jump")
	await frames(1)
	var presses := 0
	var apex := 0.0
	while presses < 20 and not (presses > 3 and p.is_on_floor()):  # one take-off: stop at the landing
		if hops_seen < ears:  # b40: a press after the last hop is a buffered jump on landing (a second take-off)
			Input.action_press("jump")
			await frames(ceili(.20 * Engine.physics_ticks_per_second))
			Input.action_release("jump")
			await frames(1)
		else:
			await frames(5)
		presses += 1
		apex = maxf(apex, p.global_position.y - y0)
		if hops_seen == ears and ears > 0 and n_lit < 0:
			await frames(2)
			var hs: Dictionary = main.get_node("HUD").hop_state()  # b40 MOVE: HUD ear icons replaced the head beads
			n_lit = int(hs.lit) if float(hs.alpha) > 0.5 else -2
		if snap != "" and hops_seen == mini(ears, 5) and presses < 20:
			await shot(snap, 4)
			snap = ""
	apex = peak_y - y0
	var lit := n_lit if ears > 0 else 0
	var total: int = int(main.get_node("HUD").hop_state().total)
	# land and relight
	for i in 240:
		await physics_frame
		peak_y = maxf(peak_y, p.global_position.y)
		if p.is_on_floor(): break
	apex = peak_y - y0
	await frames(30)
	var hs2: Dictionary = main.get_node("HUD").hop_state()  # landed: the icons have faded out and the hops are refreshed
	var lit2: int = int(hs2.lit) if float(hs2.alpha) < 0.01 else -1
	return [hops_seen, lit, total, lit2, apex]

func run():
	for a in OS.get_cmdline_user_args():
		if a == "--render": render = true
		elif a.begins_with("--out="): out_dir = a.trim_prefix("--out=")
	DirAccess.make_dir_recursive_absolute(out_dir if out_dir.is_absolute_path() else ProjectSettings.globalize_path(out_dir))
	load("res://world/env.gd").save_quality("High" if render else "Basic")
	load("res://ui/comfort_prefs.gd").set_on("walk_point", false)
	main = load("res://main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	main._offline()
	await process_frame
	if main.menus and main.menus.title_ui: main.menus.hide_title()
	var deadline := Time.get_ticks_msec() + 240000
	while not main.world_ready and Time.get_ticks_msec() < deadline: await process_frame
	if render:
		root.disable_3d = false
		var wn := main.get_node_or_null("World")
		if wn: wn.visible = true
	await frames(10)
	p = main.me()
	main.env.frozen = true
	main.env.set_hour(15.0)
	p.air_hopped.connect(on_hop)
	var spot: Vector2 = Vector2(main.lm.falls_park.x, main.lm.falls_park.z) + Vector2(60, 0)
	_place(main.ground(spot))
	await frames(30)

	# ------------------------------------------------------------------ ear hops
	var snap_done := false
	var apexes := {}
	for mode in ["walk", "bike", "ebike", "skates", "scooter", "cargo_bike", "trishaw"]:
		for ears in ([0, 3, 14] if mode in ["walk", "bike"] else [3]):
			var r: Array = await hop_run(mode, ears, "bike_hops" if (mode == "bike" and ears == 14 and not snap_done) else "")
			if mode == "bike" and ears == 14: snap_done = true
			apexes[mode + str(ears)] = r[4]
			check(r[0] == ears, "%s with %d ears: %d midair hops (got %d)" % [mode, ears, ears, r[0]])
			if ears > 0:
				check(r[2] == ears and r[1] == 0 and r[3] == ears, "%s %d ears: HUD ear icons %d total, %d lit when all spent, %d lit + faded out after landing" % [mode, ears, r[2], r[1], r[3]])
	# b38 heights: one hop clears a ~1.55 m car roof (JUMP_H 1.9 / ground hop 1.8); ears add on top, never above the model
	var PL = load("res://player/player.gd")
	check(apexes["walk0"] > 1.6 and apexes["walk0"] < PL.reach_height(0) + 0.3, "walk 0 ears: apex %.2f m clears a car roof (model %.2f)" % [apexes["walk0"], PL.reach_height(0)])
	check(apexes["bike0"] > 1.6 and apexes["bike0"] < PL.HOP_H + 0.3, "bike 0 ears: ground hop apex %.2f m clears a car roof" % apexes["bike0"])
	check(apexes["walk3"] > apexes["walk0"] + 1.5 and apexes["walk3"] < PL.reach_height(3) + 0.7, "walk 3 ears: apex %.2f m (model %.2f)" % [apexes["walk3"], PL.reach_height(3)])
	check(apexes["walk14"] > apexes["walk3"] + 2.0 and apexes["walk14"] < PL.reach_height(14) + 0.7, "walk 14 ears: apex %.2f m (model %.2f)" % [apexes["walk14"], PL.reach_height(14)])
	# the same weakening per hop (the bunny-hop energy): hop 1 vs hop 3 on a bike
	var P = load("res://player/player.gd")
	check(is_equal_approx(P.hop_height(3, 1.0, P.WHEEL_HOP_H) / P.hop_height(2, 1.0, P.WHEEL_HOP_H), P.HOP_DECAY), "bike hops weaken by HOP_DECAY per hop")
	set_ears(0)
	p.mode = "walk"

	# ------------------------------------------------------------------ vehicle contact
	var crowd := root.get_node_or_null("Crowd")
	var tr = crowd.traffic
	var car = null
	var tries := 0
	while car == null and tries < 40:
		await frames(30)
		tries += 1
		var best := INF
		for c in tr.cars:
			if not c.dead and c.node != null and c.get("model", "sedan") == "sedan":
				var d: float = c.xz.distance_to(Vector2(p.global_position.x, p.global_position.z))
				if d < best:
					best = d
					car = c
	print("B37M cars %d, picked %s after %d tries" % [tr.cars.size(), car.xz if car else "none", tries])
	if car:
		_place(main.ground(car.xz + Vector2(6, 0)))
		await frames(20)
	check(car != null, "a car is within reach of the rider")
	if car == null:
		_finish()
		return
	# --- roof: hold the car still, drop the rider onto it
	tr.player_down(car.xz, 2.0)
	var fw := Vector2(-sin(car.yaw), -cos(car.yaw))
	var bounds: Vector3 = tr.contact_bounds(car)
	var roof: float = car.gy + bounds.y
	p.global_position = Vector3(car.xz.x, roof + 1.0, car.xz.y)
	p.velocity = Vector3.ZERO
	await frames(40)
	check(p.on_roof and absf(p.global_position.y - roof) < 0.05, "the rider lands on the car roof and stands there (y %.2f, roof %.2f)" % [p.global_position.y, roof])
	check(p.grounded(), "standing on the roof counts as grounded (jump / hop refresh)")
	await shot("on_car_roof", 20)
	var before := Vector2(p.global_position.x, p.global_position.z)
	# release the car: it drives off with her on top
	tr._down_t = 0.0
	car.v = 5.0
	var at0: Vector2 = car.xz
	await frames(60)
	var moved: float = car.xz.distance_to(at0)
	var rel: Vector2 = Vector2(p.global_position.x, p.global_position.z) - car.xz
	check(moved > 0.5 and (not p.on_roof or rel.length() < 3.0), "the rider is carried with the moving car (car moved %.1f m, rider offset %.1f m)" % [moved, rel.length()])
	p.contact._leave()
	# --- knock: a moving car's front
	tr._down_t = 0.0
	await frames(5)
	var half := Vector2(bounds.x, bounds.z)
	for mode in ["walk", "bike"]:
		p.mode = mode
		p.knock_t = 0.0
		p.contact.cooldown = 0.0
		p.speed = 0.0
		fw = Vector2(-sin(car.yaw), -cos(car.yaw))
		var cur: Vector2 = car.xz
		var at := cur + fw * (half.y + 0.35)
		p.global_position = Vector3(at.x, car.gy + 0.05, at.y)
		p.velocity = Vector3.ZERO
		car.v = 8.0
		var hits0: int = p.contact.hits
		sample_contact()
		check(p.contact.hits == hits0 + 1 and p.knock_t > 0.0, "%s: the front of a moving car knocks the rider down" % mode)
		check(car.v == 0.0 and tr._down_t > 0.0, "%s: the car stops and traffic holds" % mode)
		if mode == "bike":
			await frames(25)
			await shot("knock_off", 6)
		var p0 := p.global_position
		var max_speed := 0.0
		var last := p.global_position
		for i in 130:
			await physics_frame
			max_speed = maxf(max_speed, (p.global_position - last).length() * Engine.physics_ticks_per_second)
			last = p.global_position
		check(p.knock_t == 0.0 and p.global_position.is_finite() and max_speed < 12.0 and p.global_position.distance_to(p0) < 8.0, "%s: gentle tumble, then up again (no explosion: peak %.1f m/s, moved %.1f m)" % [mode, max_speed, p.global_position.distance_to(p0)])
		check(absf(p.visual.rotation.x) < 0.2 and absf(p.visual.rotation.z) < 0.2, "%s: the rider is upright again" % mode)
		# controls work again
		Input.action_press("move_forward")
		await frames(40)
		Input.action_release("move_forward")
		check(absf(p.speed) > 0.5 or p.global_position.distance_to(last) > 0.3, "%s: moves again after the get-up" % mode)
		tr._down_t = 0.0
		await frames(3)
	# --- b38: only a moving car's FRONT knocks; side, rear, parked/stopped never do
	p.mode = "walk"
	var cx: Vector2 = car.xz
	var cyaw: float = car.yaw
	var cf := Vector2(-sin(cyaw), -cos(cyaw))
	var crt := Vector2(-cf.y, cf.x)
	var cases := {
		"rear": [-cf * (half.y + 0.3), 8.0], "side": [crt * (half.x + 0.3), 8.0], "left side": [-crt * (half.x + 0.3), 8.0],
		"front of a stopped (parked) car": [cf * (half.y + 0.3), 0.0], "front of a crawling car": [cf * (half.y + 0.3), 0.8]}
	for k in cases:
		tr._down_t = 0.0
		p.knock_t = 0.0
		p.contact.cooldown = 0.0
		car.xz = cx
		var o: Vector2 = cx + cases[k][0]
		p.global_position = Vector3(o.x, car.gy + 0.05, o.y)
		p.velocity = Vector3.ZERO
		car.v = cases[k][1]
		var hk: int = p.contact.hits
		sample_contact()
		check(p.contact.hits == hk and p.knock_t == 0.0, "%s contact (car %.1f m/s) does not knock" % [k, cases[k][1]])
	# a hard hit from the side (rider sprinting into it) still never knocks
	tr._down_t = 0.0
	var o2: Vector2 = cx + crt * (half.x + 0.3)
	p.global_position = Vector3(o2.x, car.gy + 0.05, o2.y)
	p.velocity = Vector3(-crt.x * 9.0, 0, -crt.y * 9.0)
	car.v = 9.0
	var hk2: int = p.contact.hits
	sample_contact()
	check(p.contact.hits == hk2, "a fast side collision does not knock either")
	# the car drives AWAY from a rider standing at its nose-side but behind the direction of travel: reversing car never knocks
	tr._down_t = 0.0
	var o3: Vector2 = cx + cf * (half.y + 0.3)
	p.global_position = Vector3(o3.x, car.gy + 0.05, o3.y)
	p.velocity = Vector3.ZERO
	car.v = -6.0
	var hk3: int = p.contact.hits
	sample_contact()
	check(p.contact.hits == hk3, "a car moving away from the rider (reverse) does not knock")
	car.v = 0.0
	# front contact still knocks (same geometry as the first case)
	tr._down_t = 0.0
	p.contact.cooldown = 0.0
	p.knock_t = 0.0
	p.global_position = Vector3(o3.x, car.gy + 0.05, o3.y)
	car.v = 8.0
	var hk4: int = p.contact.hits
	sample_contact()
	check(p.contact.hits == hk4 + 1, "front contact of a moving car knocks")
	p.knock_t = 0.0
	tr._down_t = 0.0
	# --- b38: ONE hop from the road beside a car lands on its roof (walk and bike)
	for mode in ["walk", "bike"]:
		p.mode = mode
		set_ears(0)
		p.contact._leave()
		p.contact.cooldown = 0.0
		tr.player_down(car.xz, 6.0)
		car.v = 0.0
		var side: Vector2 = car.xz + crt * (half.x + 0.55)
		p.global_position = Vector3(side.x, car.gy + 0.05, side.y)
		p.velocity = Vector3.ZERO
		p.speed = 0.0
		p.rotation.y = atan2(-crt.x, -crt.y) * 1.0 + PI  # face the car's roof
		p._cam_fresh = true
		await frames(15)
		var roofy: float = car.gy + bounds.y
		var peak := 0.0
		Input.action_press("jump")
		await frames(2)
		Input.action_press("move_forward")
		for i in 90:
			await physics_frame
			if i == 22 and mode == "walk": await shot("hop_over_car_midair", 0)
			if i == ceili(.24 * Engine.physics_ticks_per_second): Input.action_release("move_forward")  # a short push: a bike would otherwise sail over the whole car
			peak = maxf(peak, p.global_position.y - car.gy)
			if p.on_roof: break
		Input.action_release("jump")
		Input.action_release("move_forward")
		if mode == "walk": await shot("hop_onto_car_roof", 10)
		check(peak > bounds.y + 0.1, "%s: a single hop rises %.2f m, above the %.2f m car roof" % [mode, peak, bounds.y])
		check(p.on_roof and absf(p.global_position.y - roofy) < 0.1, "%s: one hop from beside the car lands on its roof (on_roof %s)" % [mode, str(p.on_roof)])
		p.contact._leave()
		await frames(60)
	tr._down_t = 0.0
	# --- a slow bump from the side only pushes
	p.mode = "walk"
	p.contact.cooldown = 0.0
	var cur2: Vector2 = car.xz
	var rt := Vector2(-fw.y, fw.x)
	var yaw2: float = car.yaw
	fw = Vector2(-sin(yaw2), -cos(yaw2))
	rt = Vector2(-fw.y, fw.x)
	var sidep := cur2 + rt * (half.x + 0.3)
	p.global_position = Vector3(sidep.x, car.gy + 0.05, sidep.y)
	p.velocity = Vector3.ZERO
	car.v = 1.0
	var h1: int = p.contact.hits
	sample_contact()
	check(p.contact.hits == h1 and p.knock_t == 0.0, "a slow bump from the side does not knock the rider down")
	_finish()

func _finish():
	print("B37M %d passed, %d failed" % [passes, fails])
	quit(1 if fails > 0 else 0)
