extends SceneTree
# b36 CAMERA checks (docs/CHECKPOINT-b36-camera.md): in each passive state (Greenlink bus, trolley, Bike Taxi, bench,
# hammock, reading a book, waving) the right stick orbits the camera round the vehicle / rider, LB/RB zooms, touch and
# mouse look work, a seated rider is not stood up by the right stick, a carried rider's view eases back to the state's
# own view after the idle time, and when the state ends the follow camera carries on from the orbit (no jump) and
# eases back behind the rider. A camera owner (another current camera) is never overridden.
# XDG_DATA_HOME=$(mktemp -d /tmp/srs-data.XXXXXX) godot --headless --path game --fixed-fps 60 -s res://camera/tests/check_b36_camera.gd -- --cam
# Stills (a GPU: the Mac): add `--render --out=/abs/dir` (bus and reading from a few orbit angles).
var main: Node
var p: CharacterBody3D
var pc: Node
var fails := 0
var passes := 0
var render := false
var out_dir := "user://b36_camera"
var TOUCH: GDScript

func check(ok: bool, label: String):
	print("B36C ", "PASS " if ok else "FAIL ", label)
	if ok: passes += 1
	else: fails += 1

func frames(n: int):
	for i in n: await physics_frame

func cur() -> Camera3D:
	return root.get_viewport().get_camera_3d()

static func ang(v: Vector3) -> float:
	return atan2(v.x, v.z)

func heading(n: Node3D) -> float:
	return atan2(n.global_basis.z.x, n.global_basis.z.z)

func shot(name: String):
	if not render: return
	for i in 20: await process_frame
	await RenderingServer.frame_post_draw
	var img := root.get_viewport().get_texture().get_image()
	img.save_png(out_dir.path_join(name + ".png"))
	print("B36C still ", name)

func _initialize(): call_deferred("run")

func run():
	for a in OS.get_cmdline_user_args():
		if a == "--render": render = true
		elif a.begins_with("--out="): out_dir = a.trim_prefix("--out=")
	DirAccess.make_dir_recursive_absolute(out_dir if out_dir.is_absolute_path() else ProjectSettings.globalize_path(out_dir))
	TOUCH = load("res://ui/touch_controls.gd")
	load("res://world/env.gd").save_quality("High" if render else "Basic")
	main = load("res://main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	main._offline()
	await process_frame
	if main.menus and main.menus.title_ui: main.menus.hide_title()
	var deadline := Time.get_ticks_msec() + 240000
	while not main.world_ready and Time.get_ticks_msec() < deadline: await process_frame
	if render:  # _offline() skips begin(): 3D is still disabled and the world hidden behind the loading art
		root.disable_3d = false
		var wn := main.get_node_or_null("World")
		if wn: wn.visible = true
	await frames(10)
	p = main.me()
	main.env.frozen = true
	main.env.set_hour(15.0)
	main.save.bucks = 500
	main.econ[1] = main.save
	pc = p.get("_passive")
	check(pc != null and pc.is_in_group("passive_cam"), "the rider has its passive orbit camera (camera/passive_cam.gd)")
	if pc == null or p.cam == null:
		print("B36C needs `-- --cam` headless")
		_finish()
		return
	var c: Node = main.content

	# ------------------------------------------------------------------ Greenlink bus
	var bus: Dictionary = c.buses[0] if c.buses.size() > 0 else {}
	if bus.is_empty():
		check(false, "a Greenlink bus exists")
	else:
		_place(bus.node.global_position + Vector3(4, 0, 0))
		c.board(p, bus)
		await carried("bus", func(): return bus.node.global_position + Vector3.UP * 2.2, bus.node, 7.0)
		if render:
			for i in 3:
				await orbit(0.5)
				await shot("bus_%d" % i)
		await orbit(0.6)
		await ends("bus", func(): c.alight(p))

	# ------------------------------------------------------------------ the trolley
	var crowd := root.get_node_or_null("Crowd")
	var tr = crowd.get("trolley") if crowd else null
	if tr == null or tr.t.is_empty() or not is_instance_valid(tr.t.get("node")):
		check(false, "the trolley exists")
	else:
		_place(tr.t.node.global_position + Vector3(4, 0, 0))
		c.board(p, tr.t)
		await carried("trolley", func(): return tr.t.node.global_position + Vector3.UP * 2.2, tr.t.node, 7.0)
		await orbit(0.6)
		await ends("trolley", func(): c.alight(p))

	# ------------------------------------------------------------------ Bike Taxi passenger
	var cabs = crowd.get("pedicab") if crowd else null
	var g0: Vector3 = main.ground(Vector2(main.lm.falls_park.x, main.lm.falls_park.z) + Vector2(30, 0))
	print("B36C   pedicab start ground %s (finite %s), rider %s" % [g0, g0.is_finite(), p.global_position])
	_place(g0)
	await frames(10)
	print("B36C   after place: rider %s cam %s" % [p.global_position, p.cam.global_position])
	var why: String = cabs.call_cab("unity_park") if cabs else "no pedicab"
	if why != "":
		check(false, "a Bike Taxi can be called (%s)" % why)
	else:
		var cab: Dictionary = cabs.job.cab
		cab.xz = Vector2(p.global_position.x, p.global_position.z)
		cabs.job.state = "wait"
		check(cabs.use(p) and cabs.job.state == "ride", "boarded the Bike Taxi")
		await frames(5)
		var nf := 0
		for i in 60:
			await physics_frame
			if not (cab.node.global_transform.origin.is_finite() and cab.node.global_basis.x.is_finite() and p.cam.global_position.is_finite()):
				nf += 1
		print("B36C   pedicab: %d / 60 frames non-finite (cab %s rot %s cam %s xz %s line len %s s %s)" % [nf, cab.node.global_position, cab.node.rotation, p.cam.global_position, cab.xz, cab.line.get("len"), cab.get("s")])
		await carried("pedicab", func(): return cab.node.global_position + Vector3.UP * 1.5, cab.node, 2.2)
		await orbit(0.6)
		await ends("pedicab", func(): cabs.use(p))

	# ------------------------------------------------------------------ a bench (sit.gd's SitCam)
	_place(main.ground(Vector2(main.lm.unity_park.x, main.lm.unity_park.z) + Vector2(-60, 40)))
	await frames(20)
	c.sitting = true
	c.seat_kind = "bench"
	c.seat_name = "test bench"
	p.parked = true
	p.hold_clip = "sit"
	await frames(150)  # sit.gd blends its view in over 1.6 s
	var sit: Node = root.get_node("Interact").explore.sit
	check(sit.seated and cur() == sit.cam and pc.kind == "seat", "seated: sit.gd's camera is current, the orbit sees it (%s)" % pc.kind)
	if render:
		for i in 3:
			await orbit(0.5)
			await shot("bench_%d" % i)
	await still_state("bench", func(): return p.global_position + Vector3.UP * 1.0)
	# the right stick (a real joypad event) must not stand the rider up
	var ev := InputEventJoypadMotion.new()
	ev.axis = JOY_AXIS_RIGHT_X
	ev.axis_value = 1.0
	Input.parse_input_event(ev)
	await frames(30)
	ev = InputEventJoypadMotion.new()
	ev.axis = JOY_AXIS_RIGHT_X
	ev.axis_value = 0.0
	Input.parse_input_event(ev)
	await frames(3)
	check(c.sitting and sit.seated, "a right-stick push looks around instead of standing the rider up")
	var a0 := ang(cur().global_position - p.global_position)
	TOUCH.look += Vector2(500, 0)  # a one-finger drag outside the UI (touch_controls' look area)
	await frames(3)
	check(absf(angle_difference(a0, ang(cur().global_position - p.global_position))) > deg_to_rad(15), "a touch drag orbits the seated view")
	await ends("bench", func(): sit.stand_up())

	# ------------------------------------------------------------------ the hammock (seat_kind hammock)
	var xz := Vector2(p.global_position.x, p.global_position.z)
	c.hang(p, xz - Vector2(2.2, 0), xz + Vector2(2.2, 0), "")
	await frames(150)
	check(pc.kind == "seat", "hammock: the orbit drives sit.gd's view (%s)" % pc.kind)
	await still_state("hammock", func(): return p.global_position + Vector3.UP * 1.0)
	await ends("hammock", func(): sit.stand_up())

	# ------------------------------------------------------------------ Actions: read a book, wave
	await frames(30)
	main.lifestyle.read_book()
	await frames(10)
	check(main.lifestyle.actions.active == "Read a book" and pc.kind == "action", "reading a book: action state (%s)" % pc.kind)
	var still := cur().global_transform
	await frames(20)
	check(cur().global_transform.is_equal_approx(still), "with no input the reading camera stays as it was")
	await still_state("read", func(): return p.global_position + Vector3.UP * 1.1)
	if render:
		for i in 3:
			await orbit(0.45)
			await shot("read_%d" % i)
	# mouse look (right drag lands in player._mouse_look)
	var b0 := ang(cur().global_position - p.global_position)
	p._mouse_look += Vector2(400, 0)
	await frames(3)
	check(absf(angle_difference(b0, ang(cur().global_position - p.global_position))) > deg_to_rad(40), "right-mouse drag orbits while reading")
	# a camera owner: another current camera is left alone
	var owner_cam := Camera3D.new()
	main.add_child(owner_cam)
	owner_cam.global_transform = Transform3D(Basis(), p.global_position + Vector3(0, 30, 0))
	owner_cam.make_current()
	var pcam_before: Transform3D = p.cam.global_transform
	Input.action_press("look_right", 1.0)
	await frames(30)
	Input.action_release("look_right")
	check(pc.kind == "" and p.cam.global_transform.is_equal_approx(pcam_before) and owner_cam.global_position.y > p.global_position.y + 29.0,
		"another camera owns the view: the orbit stays out (kind '%s')" % pc.kind)
	owner_cam.free()
	p.cam.make_current()
	await frames(3)
	await ends("read", func(): main.lifestyle.close_book())
	var wave: Array = main.lifestyle.actions.ITEMS.filter(func(it): return it[3] == "wave")[0]
	main.lifestyle.actions.start(wave)
	await frames(10)
	check(pc.kind == "action", "waving: action state")
	await still_state("wave", func(): return p.global_position + Vector3.UP * 1.1)
	await ends("wave", func(): main.lifestyle.actions.stop())
	_finish()

func _place(at: Vector3):
	p.global_position = at + Vector3.UP * 0.3
	p.velocity = Vector3.ZERO
	p._cam_fresh = true

# Right stick for `secs`.
func orbit(secs: float):
	Input.action_press("look_right", 1.0)
	await frames(int(secs * 60))
	Input.action_release("look_right")
	await frames(2)

func key(code: Key, down: bool):
	var ev := InputEventKey.new()
	ev.physical_keycode = code
	ev.keycode = code
	ev.pressed = down
	Input.parse_input_event(ev)

func pad(button: JoyButton, down: bool):
	var ev := InputEventJoypadButton.new()
	ev.button_index = button
	ev.pressed = down
	Input.parse_input_event(ev)

func zoom_check(label: String, pivot: Callable):
	var d0: float = cur().global_position.distance_to(pivot.call())
	key(KEY_X, true)
	await frames(30)
	key(KEY_X, false)
	await frames(2)
	var d1: float = cur().global_position.distance_to(pivot.call())
	key(KEY_Z, true)
	await frames(60)
	key(KEY_Z, false)
	await frames(2)
	var d2: float = cur().global_position.distance_to(pivot.call())
	check(d1 < d0 - 0.3 and d2 > d1 + 0.3, "%s: X / Z keys zoom (%.1f -> in %.1f -> out %.1f m)" % [label, d0, d1, d2])
	# R3 steps the zoom (eased): from the far end it wraps to the nearest step
	var z0: float = pc.zoom
	pad(JOY_BUTTON_RIGHT_STICK, true)
	await frames(2)
	pad(JOY_BUTTON_RIGHT_STICK, false)
	await frames(90)
	var want := 0.6
	for z in pc.ZOOM_STEPS:
		if z > z0 + 0.05:
			want = z
			break
	check(absf(pc.zoom - want) < 0.02, "%s: R3 steps the zoom (x%.2f -> x%.2f, want x%.2f)" % [label, z0, pc.zoom, want])
	pad(JOY_BUTTON_RIGHT_STICK, true)
	await frames(2)
	pad(JOY_BUTTON_RIGHT_STICK, false)
	await frames(90)
	var want2 := 0.6
	for z in pc.ZOOM_STEPS:
		if z > want + 0.05:
			want2 = z
			break
	check(absf(pc.zoom - want2) < 0.02 and pc.kind != "", "%s: R3 again (x%.2f, want x%.2f; still in the state)" % [label, pc.zoom, want2])
	# a two-finger pinch (spread) zooms in
	var z1: float = pc.zoom
	var spread := z1 > 0.75  # spread to zoom in, else pinch together to zoom out
	var x0 := 1000.0 if spread else 1200.0
	touch(0, Vector2(900, 400), true)
	touch(1, Vector2(x0, 400), true)
	for i in 10:
		drag(1, Vector2(x0 + (20.0 if spread else -20.0) * (i + 1), 400))
		await frames(1)
	touch(1, Vector2(x0, 400), false)
	touch(0, Vector2(900, 400), false)
	await frames(2)
	check((pc.zoom < z1 - 0.1) if spread else (pc.zoom > z1 + 0.1), "%s: a two-finger pinch zooms (x%.2f -> x%.2f)" % [label, z1, pc.zoom])

func touch(i: int, at: Vector2, down: bool):
	var ev := InputEventScreenTouch.new()
	ev.index = i
	ev.position = at
	ev.pressed = down
	Input.parse_input_event(ev)

func drag(i: int, at: Vector2):
	var ev := InputEventScreenDrag.new()
	ev.index = i
	ev.position = at
	Input.parse_input_event(ev)

func pitch_check(label: String, pivot: Callable):
	pc.canopy_avoid = false  # b37: trees at the test spot would dip / shorten the arm; this measures the raw orbit pitch
	Input.action_press("look_down", 1.0)
	await frames(240)
	Input.action_release("look_down")
	await frames(2)
	var v: Vector3 = cur().global_position - pivot.call()
	var pdeg := rad_to_deg(asin(v.y / v.length()))
	Input.action_press("look_up", 1.0)
	await frames(240)
	Input.action_release("look_up")
	await frames(2)
	v = cur().global_position - pivot.call()
	var pdeg2 := rad_to_deg(asin(v.y / v.length()))
	pc.canopy_avoid = true
	check(pdeg <= 66.0 and pdeg > 40.0 and pdeg2 >= (21.0 if label in ["bus", "trolley"] else -11.0) and pdeg2 < (24.0 if label in ["bus", "trolley"] else 10.0), "%s: pitch clamps (down-stick %.0f deg, up-stick %.0f deg)" % [label, pdeg, pdeg2])

# A carried state: orbit, zoom, pitch, then idle -> eases back to the state's own view relative to the vehicle.
func carried(label: String, pivot: Callable, node: Node3D, min_arm: float):
	await frames(90)
	check(pc.kind in ["ride", "pedicab"], "%s: passive state '%s'" % [label, pc.kind])
	var rel0 := angle_difference(heading(node), ang(cur().global_position - pivot.call()))
	await orbit(0.8)
	var rel1 := angle_difference(heading(node), ang(cur().global_position - pivot.call()))
	check(pc.orbiting and absf(angle_difference(rel0, rel1)) > deg_to_rad(60), "%s: the right stick orbits (%.0f -> %.0f deg round the vehicle)" % [label, rad_to_deg(rel0), rad_to_deg(rel1)])
	var d: float = cur().global_position.distance_to(pivot.call())
	check(d >= min_arm - 0.6, "%s: the camera stays outside the vehicle (%.1f m from its centre)" % [label, d])
	await zoom_check(label, pivot)
	await pitch_check(label, pivot)
	await capture_check(label)
	await frames(int((pc.IDLE_RETURN + pc.BLEND_OUT + 1.6) * 60))
	var rel2 := angle_difference(heading(node), ang(cur().global_position - pivot.call()))
	check(not pc.orbiting and absf(angle_difference(rel0, rel2)) < deg_to_rad(25), "%s: idle %.0f s -> eases back to its own view (%.0f deg, was %.0f)" % [label, pc.IDLE_RETURN, rad_to_deg(rel2), rad_to_deg(rel0)])

# A screen that captures the shoulders (collection tabs, home placement, build mode) keeps the orbit out.
class Capture extends Node:
	func is_capturing_shoulder_input() -> bool: return true

func capture_check(label: String):
	var cap := Capture.new()
	cap.add_to_group("shoulder_capture")
	root.add_child(cap)
	await frames(2)
	var before := cur().global_transform
	Input.action_press("look_right", 1.0)
	await frames(20)
	Input.action_release("look_right")
	var kind_then: String = pc.kind
	var same := cur().global_transform.is_equal_approx(before) or label in ["bus", "trolley", "pedicab"]  # a carrier's own view still moves
	cap.free()
	await frames(2)
	check(kind_then == "" and same, "%s: a shoulder_capture screen keeps the orbit out (kind '%s')" % [label, kind_then])

# A still state (seat, hammock, action): orbit all the way round, zoom, pitch.
func still_state(label: String, pivot: Callable):
	var a0 := ang(cur().global_position - pivot.call())
	await orbit(0.7)
	var a1 := ang(cur().global_position - pivot.call())
	check(pc.driving and absf(angle_difference(a0, a1)) > deg_to_rad(60), "%s: the right stick orbits the rider (%.0f -> %.0f deg)" % [label, rad_to_deg(a0), rad_to_deg(a1)])
	await orbit(2.0)  # yaw all the way round: no clamp
	var turned := 0.0
	var last := ang(cur().global_position - pivot.call())
	Input.action_press("look_right", 1.0)
	for i in 180:
		await physics_frame
		var a := ang(cur().global_position - pivot.call())
		turned += absf(angle_difference(last, a))
		last = a
	Input.action_release("look_right")
	await frames(2)
	check(turned > deg_to_rad(330), "%s: yaw goes all the way round (%.0f deg in 3 s)" % [label, rad_to_deg(turned)])
	await zoom_check(label, pivot)
	await pitch_check(label, pivot)
	await capture_check(label)
	Input.action_press("look_up", 1.0)
	await frames(25)
	Input.action_release("look_up")
	await orbit(0.5)

# The state ends: no jump into the follow camera, then it eases back behind the rider.
func ends(label: String, stop: Callable):
	var was_driving: bool = pc.driving
	var before := cur().global_position
	stop.call()
	var worst := 0.0
	var prev := before
	var steps := []
	for i in 10:
		await physics_frame
		var st: float = cur().global_position.distance_to(prev)
		steps.append("%.2f" % st)
		worst = maxf(worst, st)
		prev = cur().global_position
	print("B36C   %s ends: per-frame camera steps %s" % [label, ", ".join(steps)])
	var teleported: bool = label in ["bus", "trolley", "pedicab"]  # the rider steps off beside the vehicle
	check(was_driving and cur() == p.cam and (worst < (2.5 if teleported else 0.6)), "%s ends: the follow camera carries on from the orbit (largest step %.2f m)" % [label, worst])
	await frames(240)
	check(not p.parked and absf(rad_to_deg(p.cam_yaw)) < 8.0 and not pc.driving, "%s ends: eased back behind the rider (yaw offset %.1f deg)" % [label, rad_to_deg(p.cam_yaw)])

func _finish():
	print("B36C %d passed, %d failed" % [passes, fails])
	quit(1 if fails > 0 else 0)
