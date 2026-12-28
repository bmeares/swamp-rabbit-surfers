extends Node
## The Swamp Rabbit Games: Party Mode as a place of its own (since 2.68). It is a scene beside the city, not inside it: no streaming, no
## story, no save slot. main.gd's begin_party() comes here; leaving loads the title again.
##   lobby (lobby.gd) -> [ trail (trail.gd) -> card (curtain.gd) -> game (stage.gd) -> places (board.gd) ] x n -> prize (podium.gd) -> lobby
const KIT := preload("res://games/kit.gd")
const SEAT := preload("res://games/seat.gd")
const CREW := preload("res://games/crew.gd")
const CATALOG := preload("res://games/catalog.gd")
const DRAW := preload("res://world/draw_thread.gd")
const QUIET_NODES := ["Interact", "Crowd", "Weather", "Events", "Bench", "ControllerUI", "Audio"]     # the city's helpers rest while the party runs

static var auto := {}             # tests and --party-game: {"game": id | "night": n | "cup": true, "humans": 1, "cpus": 3, "secs": 20}

signal cued(c: Array)             # a sound or an effect: net.gd passes it on
var seats: Array = []
var stage: Node3D
var place: Node                   # lobby, trail, podium: whatever is not a game
var game := ""
var phase := "lobby"
var plan := {}                    # {"mode": "night"|"cup"|"one", "games": [...], "at": 0}
var crew := {}
var fx: Node3D
var snd: Node
var hud: CanvasLayer
var touch: CanvasLayer
var curtain: CanvasLayer
var pause: CanvasLayer
var link: Node                    # an online party (link.gd), null on the couch
var remote := false               # the host plays, this machine shows
var told := ""                    # Clover's last line
var notice := ""                  # what the lobby has to tell, e.g. why a room closed
var rng := RandomNumberGenerator.new()
var leaving := false
# what world/draw_thread.gd asks its owner
var world_ready := true
var begin_pending := false
var menus = null
var _was := {}
var _busy := false

func _ready():
	name = "Show"
	process_mode = Node.PROCESS_MODE_ALWAYS
	get_tree().paused = false
	rng.randomize()
	for n in QUIET_NODES: _quiet(get_node_or_null("/root/" + n), true)
	_was["ticks"] = Engine.physics_ticks_per_second
	_was["steps"] = Engine.max_physics_steps_per_frame
	_was["smooth"] = get_tree().physics_interpolation
	Engine.physics_ticks_per_second = 60
	Engine.max_physics_steps_per_frame = 4
	get_tree().physics_interpolation = true
	_picture(get_viewport())
	if DRAW.on and not DRAW.note.get("off", false):      # a crash in here counts for the drawing thread as well
		var watch := DRAW.new()
		watch.main = self
		add_child(watch)
	fx = preload("res://games/fx.gd").new()
	add_child(fx)
	snd = preload("res://games/snd.gd").new()
	add_child(snd)
	hud = preload("res://games/hud.gd").new()
	add_child(hud)
	curtain = preload("res://games/curtain.gd").new()
	add_child(curtain)
	pause = preload("res://games/pause.gd").new()
	pause.show_node = self
	add_child(pause)
	if preload("res://games/touch.gd").wanted():
		touch = preload("res://games/touch.gd").new()
		touch.show_node = self
		touch.area_changed.connect(hud.fit_touch)
		add_child(touch)
	crew = CREW.read()
	Input.joy_connection_changed.connect(_plug)
	curtain.close(KIT.MOSS, 0)
	var args := OS.get_cmdline_user_args()
	for a in args: if a.begins_with("--party-game="): auto = {"game": a.trim_prefix("--party-game=")}
	if not auto.is_empty(): _run_auto.call_deferred(auto)
	else: run.call_deferred()

## Sharp and smooth, without the city's expensive effects.
static func _picture(v: Viewport):
	var q: String = load("res://world/env.gd").load_quality()
	v.msaa_3d = Viewport.MSAA_2X if q in ["High", "Ultra"] else Viewport.MSAA_DISABLED
	v.screen_space_aa = Viewport.SCREEN_SPACE_AA_DISABLED if q in ["High", "Ultra"] else Viewport.SCREEN_SPACE_AA_FXAA
	v.use_taa = false
	v.use_occlusion_culling = false
	v.scaling_3d_scale = 1.0
	v.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
	v.mesh_lod_threshold = 1.0
	v.positional_shadow_atlas_size = 0
	v.disable_3d = false
	RenderingServer.directional_shadow_atlas_set_size(2048, true)
	RenderingServer.directional_soft_shadow_filter_set_quality(RenderingServer.SHADOW_QUALITY_SOFT_LOW)

## The city's helpers rest and leave the picture, also those that run on while the game is paused. _exit_tree() wakes them.
var _resting := []
func _quiet(n: Node, top := false):
	if n == null: return
	if top or not n.process_mode in [Node.PROCESS_MODE_INHERIT, Node.PROCESS_MODE_DISABLED]:
		_resting.append([n, "process_mode", n.process_mode])
		n.process_mode = Node.PROCESS_MODE_DISABLED
	if (n is Node3D or n is CanvasLayer) and not n is Camera3D and n.visible:
		_resting.append([n, "visible", true])
		n.visible = false
	for c in n.get_children(): _quiet(c)

func _exit_tree():
	leaving = true
	if link: link.close()
	for q in _resting: if is_instance_valid(q[0]): q[0].set(q[1], q[2])
	_resting.clear()
	Engine.physics_ticks_per_second = _was.ticks
	Engine.max_physics_steps_per_frame = _was.steps
	if get_tree():
		get_tree().physics_interpolation = _was.smooth
		get_tree().paused = false
	Engine.time_scale = 1.0

func _notification(what):
	if what == NOTIFICATION_WM_CLOSE_REQUEST: quit()

func quit():
	save_crew()
	DRAW.finish()
	if not OS.has_feature("mobile") and not OS.has_feature("web") and DisplayServer.get_name() != "headless": OS.kill(OS.get_process_id())
	get_tree().quit()

func leave():
	if leaving: return
	leaving = true
	if link:
		link.close()
		link.queue_free()
		link = null
	save_crew()
	if get_tree(): get_tree().paused = false
	await curtain.close(KIT.MOSS)
	if is_inside_tree(): get_tree().change_scene_to_file("res://main.tscn")

# ---- the people
func save_crew():
	for s in seats:
		if s.kind != SEAT.HUMAN: continue
		while crew.seats.size() <= s.id: crew.seats.append({})
		crew.seats[s.id] = {"name": s.name, "look": s.look, "kart": s.kart}
	CREW.write(crew)

func add_seat(kind: int, device := SEAT.NOBODY) -> RefCounted:
	if seats.size() >= 12: return null
	var used := seats.map(func(s): return s.id)
	var id := 0
	while id in used: id += 1
	var s := SEAT.new()
	s.id = id
	s.kind = kind
	s.device = device
	var c := CREW.seat(crew, id) if kind != SEAT.CPU else {"name": CREW.NAMES[(id * 5 + 3) % CREW.NAMES.size()], "look": CREW.chance(id * 977 + 5), "kart": (id * 5 + 2) % 6}
	s.name = c.name; s.look = c.look; s.kart = c.kart
	var names := seats.map(func(q): return q.name)
	while s.name in names: s.name = CREW.NAMES[(CREW.NAMES.find(s.name) + 1) % CREW.NAMES.size()]
	seats.append(s)
	seats.sort_custom(func(a, b): return a.id < b.id)
	s.still()
	return s

func drop_seat(s): seats.erase(s)
func humans() -> Array: return seats.filter(func(s): return s.human())
func leader() -> RefCounted:
	var h := humans()
	for s in h: if s.kind == SEAT.HUMAN and not s.gone: return s
	for s in h: if not s.gone: return s
	return h[0] if not h.is_empty() else null

func fill(n: int, level: int):   # CPUs until there are n of us
	seats = humans()
	while seats.size() < mini(12, n):
		var s = add_seat(SEAT.CPU)
		s.level = level

func _plug(device: int, on: bool):
	var mine := false
	for s in seats:
		if s.device == device: s.gone = not on; mine = true
	if on:   # another pad steps in for one that went away
		for s in seats:
			if s.gone and s.kind == SEAT.HUMAN and not seats.any(func(q): return q.device == device):
				s.device = device; s.gone = false
				return
	elif mine and stage and stage.playing and not remote: pause.open(null, "A controller was unplugged")

# ---- what everybody sees and hears
func cue(c: Array):
	_play(c)
	if link and not remote: link.tell(["c", c])
	cued.emit(c)

func _play(c: Array):
	match c[0]:
		"hurry": snd.hurry(c[1])
		"sound": snd.play(c[1], c[2], c[3], c[4])
		"pop": fx.word(c[1], c[2], c[3], c[4])
		"burst": fx.burst(c[1], c[2], c[3], c[4])
		"puff": fx.puff(c[1], c[2])
		"splash": fx.splash(c[1], c[2])
		"confetti": fx.confetti(c[1], c[2], c[3])
		"shake": if stage and stage.cam: stage.cam.shake(c[1])
		"banner": hud.word(c[1], c[2], c[3])

func tell(m: Array): if link and not remote: link.tell(m)
func word(text: String, c := KIT.GOLD, secs := 1.2, px := 104):
	hud.word(text, c, secs, px)
	tell(["word", text, c, secs, px])

# ---- the evening
func run():
	while not leaving and not remote and is_inside_tree():
		phase = "lobby"
		snd.music(snd.LOBBY, -6.0)
		seats = humans()
		tell(["lobby"])
		set_place(preload("res://games/lobby.gd").new())
		if link: link.let_in()
		await _settle(12)
		if leaving or remote or not is_inside_tree(): break
		curtain.open()
		var p: Dictionary = await place.done
		if remote or leaving or not is_inside_tree(): break
		if p.is_empty():
			leave()
			return
		save_crew()
		await evening(p)

func evening(p: Dictionary):
	plan = p
	plan.at = 0
	for s in seats: s.carrots = 0
	fill(int(p.get("total", 4)), int(p.get("level", 1)))
	while plan.at < plan.games.size() and not leaving and is_inside_tree():
		if plan.mode == "night":
			await curtain.close(KIT.MOSS)
			if leaving or not is_inside_tree(): break
			phase = "trail"
			snd.music(snd.LOBBY, -6.0)
			set_place(preload("res://games/trail.gd").new())
			tell(["place", "trail", plan, link.rows() if link else [], told])
			await _settle(10)
			if leaving or not is_inside_tree(): break
			curtain.open()
			await place.done
			if phase == "ended" or leaving or not is_inside_tree(): break
			for s in seats: s.set_meta("stone", s.carrots)
		var again := true
		while again and not leaving and is_inside_tree():
			again = await play(plan.games[plan.at])
		if phase == "ended" or leaving or not is_inside_tree(): break
		plan.at += 1
	if phase != "ended" and not leaving and is_inside_tree() and plan.mode != "one":
		await curtain.close(KIT.MOSS)
		if leaving or not is_inside_tree(): return
		phase = "podium"
		snd.music(snd.LOBBY, -6.0)
		set_place(preload("res://games/podium.gd").new())
		tell(["place", "podium", plan, link.rows() if link else [], told])
		await _settle(12)
		if leaving or not is_inside_tree(): return
		curtain.open()
		await place.done
	if not leaving and is_inside_tree(): await curtain.close(KIT.MOSS)

## One game from its card to its places. True: once more, please.
func play(id: String) -> bool:
	for n in QUIET_NODES: _quiet(get_node_or_null("/root/" + n))      # some of them grow parts later
	var info := CATALOG.of(id).duplicate()
	info.keep_hints = plan.get("keep_hints", false)
	if info.has("track"):
		info.auto_gas = plan.get("auto_gas", false)
		info.strong_steering = plan.get("strong_steering", false)
		if touch and humans().size() == 1 and leader().device == SEAT.TOUCH:
			var labels := preload("res://games/button.gd").DRIVING
			var controls := [["lr", "Steer"]]
			if not info.auto_gas: controls.append([labels.rt, "Drive"])
			info.how = controls + [[labels.lt, "Brake"], [labels.rb, "Hold to drift"], [labels.x, "Use"]]
		elif info.auto_gas or info.keep_hints:
			var controls := [["lr", "Steer"]]
			if not info.auto_gas: controls.append(info.how[0])
			controls.append(["lt", "Brake"])
			info.how = controls + info.how.slice(1)
	game = id
	phase = "card"
	await curtain.close(Color(info.color))
	_make_teams(info.teams)
	set_place(null)
	var line: String = preload("res://games/story.gd").before(self, id)
	curtain.card(info, line, seats, touch)
	var dice := rng.randi()
	tell(["game", id, dice, link.rows() if link else [], line, info.keep_hints])
	await get_tree().process_frame
	if leaving or not is_inside_tree(): return false
	await get_tree().process_frame
	if leaving or not is_inside_tree(): return false
	_set_stage(info, dice)
	# the card stays until all are ready; behind it the place is drawn already, so nothing stutters later
	await _all_ready()
	if leaving or not is_inside_tree(): return false
	snd.music(info.music)
	snd.hurry(false)
	for s in seats: s.still()
	hud.visible = true
	phase = "count"
	tell(["open"])
	curtain.open()
	await _count()
	if phase == "ended" or leaving or not is_inside_tree(): return await _clear(false)
	phase = "play"
	stage.playing = true
	stage.start()
	var warned := false
	while is_instance_valid(stage) and not stage.ended and phase == "play" and not leaving and is_inside_tree():
		await get_tree().physics_frame
		if not is_inside_tree() or not is_instance_valid(stage): break
		if stage.clock <= 10.0 and not warned and info.secs > 0:
			warned = true
			cue(["sound", "urgent", null, 0.0, 1.0])
			cue(["hurry", true])
		if stage.clock <= 0.0: stage.ended = true
	if phase in ["ended", "again"] or leaving or not is_inside_tree(): return await _clear(phase == "again")
	stage.playing = false
	phase = "over"
	cue(["hurry", false])
	cue(["sound", "end", null, 0.0, 1.0])
	word("Finish!", KIT.GOLD, 1.6)
	await _nap(1.9)
	if leaving or phase != "over" or not is_inside_tree(): return await _clear(false)
	phase = "places"
	tell(["places", stage.score, stage.team_score, plan])
	var board := _board()
	var pick: String = await board.done
	if is_instance_valid(board): board.queue_free()
	return await _clear(pick == "again")

func _board() -> CanvasLayer:
	if touch: hud.hide() # the live standings share space with the results
	var board := preload("res://games/board.gd").new()
	board.show_node = self
	add_child(board)
	return board

func _set_stage(info: Dictionary, dice: int):
	stage = load(info.script).new()
	stage.name = "Stage"
	stage.process_mode = Node.PROCESS_MODE_PAUSABLE
	stage.host = self
	stage.seats = seats
	stage.fx = fx
	stage.hud = hud
	stage.teams = info.teams
	stage.clock = float(info.secs) if info.secs > 0 else INF
	if auto.has("secs"): stage.clock = minf(stage.clock, float(auto.secs))
	stage.rng.seed = dice
	stage.remote = remote
	stage.set_meta("info", info)
	add_child(stage)
	stage.build()
	if touch and not stage.split and stage.cam and seats.any(func(s): return s.device == SEAT.TOUCH):
		touch.frame_game(stage.cam)
	hud.set_up(stage, info)
	hud.visible = false

func _all_ready():
	var t := 0.0
	var ok := {}
	while (t < 1.6 or not humans().all(func(s): return ok.has(s.id))) and t < 45.0 and not leaving and is_inside_tree():
		await get_tree().process_frame
		if not is_inside_tree(): return
		t += get_process_delta_time()
		for s in humans():
			if t > .5 and not ok.has(s.id) and (s.held("a") or s.gone or not auto.is_empty()):
				ok[s.id] = true
				curtain.mark(s.id)
				snd.play("click")
				tell(["mark", s.id])

func _clear(again: bool) -> bool:
	tell(["clear"])
	if not curtain.closed and is_inside_tree(): await curtain.close(KIT.MOSS)
	if is_instance_valid(hud):
		hud.wipe()
		hud.visible = false
	if get_tree(): get_tree().paused = false
	_drop(stage)
	stage = null
	return again and not leaving and is_inside_tree()

func _count():
	await _nap(.7)
	for n in ["3", "2", "1"]:
		if phase != "count" or leaving or not is_inside_tree(): return
		cue(["sound", "count", null, 0.0, 1.0])
		word(n, KIT.PAPER, .75, 150)
		await _nap(.75)
	if phase != "count" or leaving or not is_inside_tree(): return
	cue(["sound", "go", null, 0.0, 1.0])
	word("Go!", KIT.HONEY, .8, 170)

func _make_teams(on: bool):
	if not on: return
	var together: bool = plan.get("together", false) and link == null and humans().size() == 2 and seats.all(func(s): return s.kind != SEAT.FAR)
	while seats.size() % 2 == 1 or (together and seats.size() < 4):
		add_seat(SEAT.CPU).level = int(plan.get("level", 1))
	if together:
		# Blue starts on the left in all three games. Keep both people there on rematches.
		var on_gold := 0
		for s in seats:
			s.team = 0
			if s.kind == SEAT.CPU and on_gold < seats.size() / 2:
				s.team = 1
				on_gold += 1
		return
	var list := seats.duplicate()
	for i in range(list.size() - 1, 0, -1):
		var j := rng.randi() % (i + 1)
		var t = list[i]; list[i] = list[j]; list[j] = t
	list.sort_custom(func(a, b): return int(a.human()) > int(b.human()))   # people and CPUs evenly on both sides
	for i in list.size(): list[i].team = [0, 1, 1, 0][i % 4]

## Carrots for a finished game, by place. Returns {seat id: carrots}.
func reward() -> Dictionary:
	var info := CATALOG.of(game)
	var out := {}
	if info.teams:
		var a: int = stage.team_score[0]
		var b: int = stage.team_score[1]
		for s in seats: out[s.id] = CATALOG.TEAM_CARROTS[2] if a == b else CATALOG.TEAM_CARROTS[0 if (a > b) == (s.team == 0) else 1]
	else:
		var table: Array = CATALOG.CUP_CARROTS if CATALOG.CUPS.has(game) else CATALOG.STAGE_CARROTS
		var n := 0
		for tie in CATALOG.places(stage.points()):
			for id in tie: out[id] = table[mini(n, table.size() - 1)]
			n += tie.size()
	if plan.mode == "night" and plan.at == plan.games.size() - 1:
		for id in out: out[id] *= 2          # the last stop counts double
	return out

func set_place(p):
	_drop(place)
	place = p
	if p:
		p.host = self; p.remote = remote; p.seats = seats; p.fx = fx; p.hud = hud
		p.process_mode = Node.PROCESS_MODE_PAUSABLE
		add_child(p)

## Never free() here: the scene may be in the middle of its own signal.
func _drop(n):
	if not is_instance_valid(n): return
	n.process_mode = Node.PROCESS_MODE_DISABLED
	if n.get_parent(): n.get_parent().remove_child(n)
	n.queue_free()

func _nap(secs: float):
	var t := 0.0
	while t < secs and not leaving and is_inside_tree():
		await get_tree().process_frame
		if not is_inside_tree(): return
		if not get_tree().paused: t += minf(.05, get_process_delta_time())
func _settle(n: int):
	for i in n:
		if not is_inside_tree(): return
		await get_tree().process_frame

# ---- every tick: read all hands, then the rules
func _physics_process(dt: float):
	for s in seats:
		if s.kind == SEAT.HUMAN: s.read()
		elif s.kind == SEAT.FAR and not remote: s.read_far()
	pause.tick()
	if remote:
		if link: link.send_hands()
		if link and is_instance_valid(stage): _mirror(dt)
		return
	if get_tree().paused or not is_instance_valid(stage): return
	var on: bool = stage.playing and not stage.ended
	if on:
		stage.time += dt
		if stage.clock < INF: stage.clock = maxf(0, stage.clock - dt)
	for s in seats:
		if not stage.av.has(s.id): continue
		if s.kind == SEAT.CPU:
			if on: stage.think(s, stage.av[s.id], dt)
			else: s.put(Vector2.ZERO)
		if on: stage.steer(s, stage.av[s.id], dt)
		else: stage.av[s.id].walk(Vector3.ZERO, dt)
	if on: stage.tick(dt)
	if link: link.snapshot(stage)

func _process(dt: float):
	if get_tree().paused or not is_instance_valid(stage): return
	stage.frame(dt)
	stage._crowd_frame(dt)
	if stage.cam and stage.cam.has_method("frame") and not stage.split: stage.cam.frame(stage.focus(), dt)

# ---- a guest in somebody else's room
func _mirror(dt: float):
	if link == null: return
	if not link.snap.is_empty():
		var m: Array = link.snap
		link.snap = []
		stage.clock = m[0]; stage.playing = m[1]; stage.score = m[2]; stage.team_score = m[3]
		for id in m[4]: if stage.av.has(id): stage.av[id].net_to(m[4][id])
		stage.load_state(m[5])
	for a in stage.av.values(): a.net_step(dt)

func enter_room(l: Node):        # the lobby found a room: from now on follow its host
	link = l
	remote = true
	save_crew()
	link.lost.connect(_room_lost)
	follow()

func open_room(l: Node):
	link = l
	link.lost.connect(_room_lost)

func _room_lost(why: String):
	if link: link.queue_free()
	link = null
	notice = why
	for s in seats: if s.kind == SEAT.FAR: s.kind = SEAT.CPU
	if remote and not leaving and is_inside_tree():
		if pause: pause.close()
		await curtain.close(KIT.MOSS)
		if leaving or not is_inside_tree(): return
		_leave_stage()
		remote = false
		seats = seats.filter(func(s): return s.kind == SEAT.HUMAN)
		for i in seats.size(): seats[i].id = i
		run()
func leave_room():
	if link: link.close()
	_room_lost("")

func _leave_stage():
	for b in get_children(): if b.has_method("_count_up"): b.queue_free()
	hud.wipe()
	hud.visible = false
	_drop(stage)
	stage = null

func follow():
	var l := link
	while is_instance_valid(l) and l == link and not leaving and is_inside_tree():
		await get_tree().process_frame
		if not is_instance_valid(l) or l != link or leaving or not is_inside_tree(): return
		if l.flow.is_empty(): continue
		var m: Array = l.flow.pop_front()
		match m[0]:
			"bye": leave_room(); return
			"wait": notice = "They are in the middle of a game. You are in as soon as it ends."
			"lobby":
				notice = ""
				await curtain.close(KIT.MOSS)
				if not is_instance_valid(l): return
				_leave_stage()
				phase = "lobby"
				snd.music(snd.LOBBY, -6.0)
				seats = humans().filter(func(s): return s.kind == SEAT.HUMAN)
				set_place(preload("res://games/lobby.gd").new())
				await _settle(12)
				curtain.open()
			"place":
				await curtain.close(KIT.MOSS)
				if not is_instance_valid(l): return
				_leave_stage()
				plan = m[2]; told = m[4]
				l.seats_from(m[3])
				phase = m[1]
				snd.music(snd.LOBBY, -6.0)
				set_place(load("res://games/%s.gd" % ("trail" if m[1] == "trail" else "podium")).new())
				await _settle(10)
				curtain.open()
			"game":
				var info := CATALOG.of(str(m[1])).duplicate()
				if info.is_empty(): continue
				info.keep_hints = m.size() > 5 and m[5]
				await curtain.close(Color(info.color))
				if not is_instance_valid(l): return
				_leave_stage()
				game = m[1]; phase = "card"
				l.seats_from(m[3])
				l.snap = []
				set_place(null)
				curtain.card(info, m[4], seats, touch)
				await _settle(2)
				_set_stage(info, m[2])
			"mark": curtain.mark(m[1])
			"open":
				if stage == null: continue
				snd.music(CATALOG.of(game).music)
				hud.visible = true
				phase = "play"
				curtain.open()
			"word": hud.word(m[1], m[2], m[3], m[4])
			"places":
				if stage == null: continue
				stage.score = m[1]; stage.team_score = m[2]; plan = m[3]
				phase = "places"
				_board()
			"clear":
				await curtain.close(KIT.MOSS)
				_leave_stage()

func _run_auto(a: Dictionary):
	var pads := Input.get_connected_joypads()
	for i in int(a.get("humans", 1)): add_seat(SEAT.HUMAN, pads[i] if i < pads.size() else i if "--fakepads" in OS.get_cmdline_user_args() else SEAT.NOBODY)
	var n := seats.size() + int(a.get("cpus", 3))
	if a.has("night"): await evening({"mode": "night", "games": CATALOG.night(int(a.night), rng), "total": n})
	elif a.has("cup"): await evening({"mode": "cup", "games": CATALOG.CUPS.keys(), "total": n})
	else: await evening({"mode": "one", "games": [a.game], "total": n, "level": int(a.get("level", 1))})
	auto = {}
	run()
