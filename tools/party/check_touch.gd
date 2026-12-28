extends SceneTree
## tools/run_check.sh --fps tools/party/check_touch.gd
## Route real window coordinates through the touch seat. Also sample the full faces, including their rims.
const CATALOG := preload("res://games/catalog.gd")
const SIZES := [Vector2i(844, 390), Vector2i(390, 844), Vector2i(768, 1024), Vector2i(1024, 768),
	Vector2i(320, 568), Vector2i(568, 320), Vector2i(720, 720)]
class Host extends Node:
	var game := "cup_main"
	var phase := "play"
	var curtain := {"closed": false}
	var touch
	var place: Node
	var link: Node
	func cue(_event): pass

var host := Host.new()
var pad
var seat
var hud
var failures := 0
var samples := 0

func _initialize(): run.call_deferred()

func check(ok: bool, what: String):
	if not ok:
		failures += 1
		print("PARTY TOUCH FAIL ", what, " at ", root.size)

func settle():
	for i in 3: await physics_frame

func resize(dims: Vector2i):
	root.size = dims
	await settle()
	check(pad.area == root.get_visible_rect(), "automatic resize")
	# Simulate asymmetric display cutouts in physical pixels, in both orientations.
	if dims.x in [844, 390]:
		var safe := Rect2(49, 0, 771, 369) if dims.x == 844 else Rect2(0, 54, 390, 756)
		pad._layout(root.get_final_transform().affine_inverse() * safe)
		await settle()

func finger(index: int, pos: Vector2, pressed: bool, canceled := false):
	var e := InputEventScreenTouch.new()
	e.index = index
	e.position = root.get_final_transform() * pos
	e.pressed = pressed
	e.canceled = canceled
	Input.parse_input_event(e)
	Input.flush_buffered_events()

func drag(index: int, pos: Vector2):
	var e := InputEventScreenDrag.new()
	e.index = index
	e.position = root.get_final_transform() * pos
	Input.parse_input_event(e)
	Input.flush_buffered_events()

func faces(buttons: Array):
	if pad._spots.size() != buttons.size() or not pad._spots.has_all(buttons):
		check(false, "expected %s buttons in %s" % [buttons, host.phase])
		return
	for b in buttons:
		var spot: Array = pad._spots[b]
		var p: Vector2 = spot[0]
		var reach: float = spot[1] * pad.REACH
		check(pad.area.grow(-reach).has_point(p), b + " in the safe area")
		check(p.x - reach > pad.area.get_center().x, b + " clear of the stick")
		for other in buttons:
			if other == b: continue
			var q: Array = pad._spots[other]
			check(p.distance_to(q[0]) > reach + q[1] * pad.REACH, b + " clear of " + other)
		var e := InputEventScreenTouch.new()
		e.index = 6
		var missed := 0
		for x in range(-30, 31):
			for y in range(-30, 31):
				if x * x + y * y > 900: continue
				samples += 1
				e.position = spot[0] + Vector2(x, y) * spot[1] / 30.0
				e.pressed = true
				pad._input(e)
				if pad._held.get(e.index, "") != b: missed += 1
				e.pressed = false
				pad._input(e)
		check(missed == 0, "%s %s misrouted %d/2821 taps" % [host.game, b, missed])

func cup_hud(panel, map: Control):
	var item: Vector2 = panel.position + panel._item_center()
	var radius: float = 55 * panel.k # fully expanded pickup with outline and shadow
	var course := map.get_global_rect()
	check(pad.area.grow(-radius).has_point(item), "held item fits")
	check(pad.area.encloses(course), "map fits after rotation")
	check(not course.grow(radius).has_point(item), "map clear of held item")
	for b in pad._spots:
		var spot: Array = pad._spots[b]
		var reach: float = spot[1] * pad.REACH
		check(not course.grow(reach).has_point(spot[0]), "map clear of " + b)
		check(item.distance_to(spot[0]) > radius + reach, "held item clear of " + b)

func drive(race):
	var kart = race.karts[seat.id]
	var origin: Vector2 = pad.area.position + pad.area.size * Vector2(.18, .8)
	finger(0, origin, true)
	drag(0, origin + Vector2.RIGHT * pad.area.size.x * .14)
	finger(1, pad._spots.rt[0], true)
	finger(2, pad._spots.x[0], true)
	await settle()
	seat.read()
	check(seat.move.x > .95 and seat.gas == 1 and seat.hit("x") and not seat.held("rb"), "steer, Go and Item")
	kart.item = "umbrella"
	kart.shield = 0
	race.steer(seat, null, 1.0 / 60)
	check(kart.item == "" and kart.shield > 0, "use the umbrella")
	finger(2, pad._spots.x[0], false)
	await settle()
	seat.read()
	check(seat.let("x") and seat.gas == 1 and seat.move.x > .95, "lift only the item finger")
	finger(1, pad._spots.rt[0], false)
	finger(0, origin, false)
	await settle()
	seat.read()
	check(seat.down.is_empty() and seat.move == Vector2.ZERO, "let go")

func clear_of_buttons(control: Control):
	var box := control.get_global_rect()
	check(pad.area.grow(.1).encloses(box), host.game + " HUD fits")
	for b in pad._spots:
		var spot: Array = pad._spots[b]
		var p: Vector2 = spot[0]
		check(p.distance_to(p.clamp(box.position, box.end)) > spot[1] * pad.REACH, host.game + " HUD clear of " + b)

func short_games():
	var stage = load("res://games/stage.gd").new()
	host.add_child(stage)
	stage.host = host
	stage.playing = true
	stage.cam = Camera3D.new()
	stage.add_child(stage.cam)
	stage.cam.fov = 42
	pad.frame_game(stage.cam)
	for i in 12:
		var s = seat if i == 0 else stage.SEAT.new()
		s.id = i
		s.name = "Clementine"
		s.team = 1 - i % 2
		if i > 0: s.kind = stage.SEAT.CPU
		stage.seats.append(s)
		stage.score[i] = 12 - i
	for game in CATALOG.GAMES:
		host.game = game
		var info := CATALOG.of(game)
		stage.teams = info.teams
		hud.set_up(stage, info)
		for dims in SIZES:
			await resize(dims)
			var player: Vector2 = stage.cam.unproject_position(Vector3(9, 0, -20))
			check(root.get_visible_rect().has_point(player), "outer player in the picture")
			if dims.x * 3 >= dims.y * 4:
				check(is_equal_approx(stage.cam.fov, 42), "restore landscape field of view")
			for child in hud._clock_box.get_parent().get_children(): clear_of_buttons(child)
			if not stage.teams:
				for chip in hud._row.get_children(): clear_of_buttons(chip)
			for hint in hud.hints.get_children(): clear_of_buttons(hint)
		faces(["a", "x", "start"])

func run():
	for n in root.get_children(): n.process_mode = Node.PROCESS_MODE_DISABLED
	root.mode = Window.MODE_WINDOWED
	root.content_scale_factor = 1.15
	root.size = SIZES[0]
	root.add_child(host)
	hud = load("res://games/hud.gd").new()
	host.add_child(hud)
	pad = load("res://games/touch.gd").new()
	pad.show_node = host
	host.touch = pad
	pad.area_changed.connect(hud.fit_touch)
	host.add_child(pad)
	seat = load("res://games/seat.gd").new()
	seat.device = seat.TOUCH
	await settle()
	var race = load(CATALOG.of(host.game).script).new()
	race.host = host
	race.hud = hud
	host.add_child(race)
	race.seats = [seat]
	race.set_meta("info", CATALOG.of(host.game))
	race.rng.seed = 42
	race.build()
	race.playing = true
	hud.hide()
	check(not race._layer.visible, "clear the instruments for results")
	hud.show()
	check(race._layer.visible, "show the race map again")
	for dims in SIZES:
		await resize(dims)
		faces(["rt", "lt", "rb", "x", "start"])
		cup_hud(race.eyes[0][3], race._layer.get_child(-1))
		await drive(race)
	# A tap that starts and ends between ticks must be visible for exactly one tick.
	finger(1, pad._spots.rb[0], true)
	finger(1, pad._spots.rb[0], false)
	# A canceled second finger must neither undo the first nor fire its own action.
	finger(2, pad._spots.rb[0], true)
	finger(2, pad._spots.rb[0], false, true)
	finger(3, pad._spots.x[0], true)
	finger(3, pad._spots.x[0], false, true)
	await physics_frame
	seat.read()
	check(seat.hit("rb") and not seat.held("x"), "short Hop survives canceling other fingers")
	await physics_frame
	seat.read()
	check(seat.let("rb"), "short Hop released")
	finger(0, pad._spots.lt[0], true)
	await settle()
	seat.read()
	check(seat.brake == 1 and seat.gas == 0, "Stop")
	paused = true
	await settle()
	seat.read()
	check(seat.down.is_empty(), "pause clears held controls")
	faces(["a", "b", "start"])
	paused = false
	race.free()
	await short_games()
	host.phase = "lobby"
	host.place = load("res://games/lobby.gd").new()
	host.place.host = host
	await settle()
	faces(["a", "b"])
	host.place.seats = [seat]
	await settle()
	faces(["a", "b", "x", "y", "rb"])
	host.place.free()
	host.phase = "card"
	host.curtain.closed = true
	await settle()
	faces(["a"])
	host.free()
	print("PARTY TOUCH ", "PASS" if failures == 0 else "FAIL", " · ", samples, " face samples")
	quit(1 if failures else 0)
