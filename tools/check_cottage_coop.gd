extends SceneTree
# tools/run_check.sh --fps --timeout=300 check_cottage_coop -- --cam
# Use real pad bindings, bodies, furniture, doors and the co-op manager in a private game.
var main: Node
var home: Node
var p1: CharacterBody3D
var p2: CharacterBody3D
var failures := 0

func _initialize(): run.call_deferred()

func check(ok: bool, label: String):
	print("COTTAGE_COOP ", "PASS " if ok else "FAIL ", label)
	if not ok: failures += 1

func frames(n: int):
	for i in n: await physics_frame

func tap(device: int, button: int):
	for down in [true, false]:
		await process_frame
		var e := InputEventJoypadButton.new()
		e.device = device
		e.button_index = button
		e.pressed = down
		Input.parse_input_event(e)
		await frames(3)

func stick(device: int, axis: int, value: float):
	var e := InputEventJoypadMotion.new()
	e.device = device
	e.axis = axis
	e.axis_value = value
	Input.parse_input_event(e)

func walk(device: int, axis: int, amount: float, ticks := 12) -> Vector3:
	var rider := p2 if device else p1
	var before := rider.global_position
	stick(device, axis, amount)
	await frames(ticks)
	stick(device, axis, 0)
	await frames(10)
	var delta := rider.global_position - before
	print("COTTAGE_COOP P", device+1, " axis=", axis, " amount=", amount, " from=", before, " delta=", delta)
	return delta

func run():
	# Keep the Christmas present (which has priority over the door) off the porch.
	load("res://events/christmas/calendar.gd").pretend = "2026-04-05"
	root.size = Vector2i(1280, 800)
	load("res://world/env.gd").save_quality("Basic")
	main = load("res://main.tscn").instantiate()
	main.SAVE = "user://cottage-coop.json"
	root.add_child(main)
	current_scene = main
	await frames(4)
	main.save.free_play = true
	main.save.new_slot = true
	main.save.position = [-293.66, 24.0, -1188.22]
	main.save.calendar_month = 4
	main.save.time = {"hour":15.0, "season":"spring", "day":0}
	await main.begin(false)
	await frames(26)
	p1 = main.me()
	if not p1.cam: # The normal headless shortcut skips the camera that drives the solo-stage input gate.
		p1.cam = Camera3D.new()
		p1.cam.top_level = true
		p1.add_child(p1.cam)
		p1.cam.make_current()
	home = main.get_node("Home")
	home.grant_key("free_play")
	await main.teleport(home.door_out().origin, true)
	p1.global_transform = home.door_out()
	p1.mode = "walk"
	await frames(12)
	p2 = main.coop.join(1, 0).rider
	await frames(15)
	check(main.coop.split_active() and home.at_door(p1), "split views at the cottage door")
	var host := p1.global_position
	check((await walk(1, JOY_AXIS_LEFT_Y, -1)).slide(Vector3.UP).length() > .4, "P2 can walk before entry")
	check(host.distance_to(p1.global_position) < .15, "P2 stick leaves P1 alone outside")
	await tap(0, JOY_BUTTON_X)
	await frames(60)
	check(home.inside and not main.coop.split_active(), "P1 opens the door into a shared room")
	if not home.inside: return await finish()
	check(not main.coop._solo_stage(), "the room camera accepts guest input")
	check(p2.indoors and p2.house_view == home.view and p2.mode == "walk" and p2.is_on_floor(), "P2 stands inside with the room controls")
	host = p1.global_position
	var left := await walk(1, JOY_AXIS_LEFT_X, -1)
	check(left.x < -.65 and absf(left.z) < .25, "P2 walks left across the picture")
	var forward := await walk(1, JOY_AXIS_LEFT_Y, -1)
	check(forward.z < -.65 and absf(forward.x) < .25, "P2 changes direction and walks up the picture")
	check(host.distance_to(p1.global_position) < .15, "P2 stick leaves P1 alone inside")
	await tap(1, JOY_BUTTON_A)
	check(p2.is_on_floor() and p2.velocity.y <= .01, "P2 obeys the indoor jump rule")
	await frames(60)
	check(home.unread_n() > 0, "warming the catalog leaves new mail unopened")
	var start := Time.get_ticks_usec()
	home.open_catalog()
	print("COTTAGE_COOP catalog first open ", Time.get_ticks_usec() - start, " us")
	await frames(8)
	check(main.lifestyle.panel.name == "CottageCatalog" and p1.parked, "catalog owns input")
	await tap(1, JOY_BUTTON_B)
	await frames(8)
	check(main.lifestyle.panel == null and not p1.parked, "P2 can close the shared catalog")
	if main.lifestyle.panel: main.lifestyle.close_panel()
	await frames(4)
	var right := await walk(1, JOY_AXIS_LEFT_X, 1)
	check(right.x > .65, "P2 walks again after closing the catalog")
	check((await walk(0, JOY_AXIS_LEFT_Y, -1)).z < -.65, "P1 can walk into the room")
	p2.global_position = home.room.to_global(home.ROOM.CATALOG + Vector3(0, .05, -.9))
	await frames(6)
	await tap(1, JOY_BUTTON_X)
	check(main.lifestyle.panel != null and main.lifestyle.panel.name == "CottageCatalog", "P2 can browse the catalog at the stand")
	if main.lifestyle.panel: await tap(1, JOY_BUTTON_B)
	await frames(4)
	await walk(1, JOY_AXIS_LEFT_X, 1)
	await walk(1, JOY_AXIS_LEFT_Y, 1, 7)
	check(home.near_exit(p2), "P2 walks from the stand to the exit")
	await tap(1, JOY_BUTTON_X)
	await frames(48)
	check(not home.inside and not p1.indoors and not p2.indoors and not p2.parked, "P2 opens the exit for both riders")
	if home.inside: return await finish()
	check((await walk(1, JOY_AXIS_LEFT_Y, -1)).slide(Vector3.UP).length() > .4, "P2 can walk outside after exiting")
	p1.global_transform = home.door_out().translated(home.lot_xf.basis.x * -1.5)
	p2.global_transform = home.door_out()
	home.state().view = "eyes"
	p2.mode = "bike"
	await frames(8)
	p1.knock(Vector2(-5, -4))
	await tap(1, JOY_BUTTON_X)
	await frames(48)
	check(home.inside and p2.indoors and p2.mode == "walk" and p2.house_view == home.view and not home.view.eyes, "P2 can bring the group inside on foot even with a saved solo eye view")
	if not home.inside: return await finish()
	check(home.near_exit(p1) and not p1.has_node("BonkPose") and p1.knock_t == 0.0, "an outdoor bump does not push the host off the mat")
	check((await walk(1, JOY_AXIS_LEFT_X, -1)).x < -.65, "P2 can walk on the second visit")
	await furniture()
	check(home.near_exit(p1), "P1 can still reach the door after the guest enters")
	await tap(0, JOY_BUTTON_X)
	await frames(60)
	check(not home.inside and not p2.indoors and p2.house_view == null and not p2.parked and main.coop.split_active(), "shared exit restores split controls")
	if not home.inside: await drop_in()
	await finish()

func furniture():
	var seat: Dictionary = home.living.has("seat")
	p2.global_transform = seat.node.global_transform * Transform3D(Basis(), Vector3(0, .05, 1.0))
	await frames(6)
	await tap(1, JOY_BUTTON_X)
	await frames(28)
	check(home.living.busy(p2) and p2.parked, "P2 can sit in the armchair")
	await tap(1, JOY_BUTTON_A)
	await frames(18)
	check(not p2.parked and not home.living.busy(p2) and p2.hold_clip.is_empty(), "P2 can get up with A")
	p2.global_position = home.room.to_global(home.ROOM.cell_center(Vector2i(9, 7)))
	await frames(6)
	home.state().owned.armchair += 1
	home.begin_placement("armchair")
	await frames(5)
	check(main.coop._solo_stage(), "the decorating camera still belongs to P1")
	check(home.primary() and home._player_blocked(p2), "place furniture where P2 was standing")
	home.end_placement()
	await frames(8)
	check(not home._player_blocked(p2) and p1.global_position.distance_to(p2.global_position) > .8 and p2.is_on_floor(), "P2 returns to clear floor away from P1")
	check((await walk(1, JOY_AXIS_LEFT_Y, -1)).z < -.45, "P2 can walk after decorating")

func drop_in():
	main.coop.leave(2)
	await frames(6)
	await home.enter_home(true)
	await frames(6)
	check(home.view.eyes, "the solo view preference is intact")
	main.coop.set_shared(true)
	p2 = main.coop.join(1, 0).rider
	await frames(28)
	check(p2.indoors and not home.view.eyes and home.view.cam.current, "a guest joining inside gets the room camera")
	check((await walk(1, JOY_AXIS_LEFT_X, -1)).x < -.65, "P2 walks after joining a shared view")
	p2.global_position.y -= 2.0
	await frames(25)
	check(p2.is_on_floor() and not home._player_blocked(p2), "a displaced guest recovers on clear floor")
	await walk(1, JOY_AXIS_LEFT_Y, 1, 16)
	check((await walk(1, JOY_AXIS_LEFT_Y, -1)).z < -.65, "P2 can reverse away from the front wall")
	home.living.begin(p2, home.living.has("seat"), true)
	main.lifestyle.leave()
	await frames(12)
	check(not home.inside and not p2.indoors and not p2.parked and not p2.house_view and p2.global_position.distance_to(p1.global_position) < 8, "leaving through lifestyle releases a seated guest outside")

func finish():
	if home.inside: await home.leave_home(true)
	main.coop.leave_all()
	await frames(3)
	main.queue_free()
	await frames(6)
	print("COTTAGE_COOP failures=", failures)
	quit(1 if failures else 0)
