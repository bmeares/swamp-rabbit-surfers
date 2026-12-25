extends RefCounted
# Two games to come back to once their mission is over, each only while she plays it:
#   hop     Canopy Dash: five acorns up in the old oak (stops/oak.gd), against her own best time
#   tricks  Riverfront Trick Jam: four ramps, spins and grabs in the air, and five balloons with the letters of REEDY
# Riding or walking away, fast travel or Help end a round; nothing is ever lost by it.
const MENUS = preload("res://ui/menus.gd")
const BRIEFING = preload("res://content/mission_briefing.gd")
const PLAYER = preload("res://player/player.gd")
const ART := "res://content/stops/art/"
const BALLOONS := ["balloon_red", "balloon_sun", "balloon_sky", "balloon_leaf", "balloon"]
const ACORN := 1.3
const LETTER := .44          # m from a balloon's middle to its letter
const UP := 1.75             # m from the end of a balloon's string to its middle
const KINDS := ["hop", "tricks"]
const TRICK_MODES := ["bike", "ebike", "cargo_bike", "scooter", "skates"]
const AIR_GRACE := 0.08
const COMBO_WINDOW := 2.2
var wm: Node
var run: Dictionary = {}
var scene: Node3D
var hud: CanvasLayer
var banner: PanelContainer
var banner_line: Label
var popup: Label
var popup_time := 0.0
var _items: Array = []          # hop collectibles / trick letters: {node, at, label, taken}
var _ramps: Array = []          # {origin, forward, side, length, width, height}
var _last_pos := Vector3.INF

func _init(owner_node: Node): wm = owner_node

static func is_kind(activity: String) -> bool:
	return activity in KINDS

func active() -> bool:
	return not run.is_empty()

func main() -> Node:
	return wm.main

# ---------------------------------------------------------------- start / end

func start(id: String, index: int, practice: bool, spec: Dictionary, bonus := false) -> bool:
	clear()
	var p = main().me()
	if not p: return false
	var anchor: Vector3 = wm._place(spec.place)
	if not anchor.is_finite(): return false
	var off: Array = spec.get("offset", [0.0, 0.0])
	var yaw := deg_to_rad(float(spec.get("yaw_deg", 0.0)))
	var center: Vector3 = main().ground(Vector2(anchor.x + float(off[0]), anchor.z + float(off[1])))
	run = {"quest": id, "step": index, "practice": practice, "bonus": bonus, "spec": spec, "kind": spec.activity,
		"center": center, "yaw": yaw, "elapsed": 0.0, "score": 0, "done": false, "finish_in": -1.0}
	scene = Node3D.new()
	scene.name = "MissionArena"
	main().add_child(scene)
	_build_hud()
	match spec.activity:
		"hop": _start_hop(p)
		"tricks": _start_tricks(p)
	_last_pos = p.global_position
	main().msg = spec.get("start_note", _controls_line())
	return true

func clear():
	var p = main().me() if wm and wm.main else null
	if not run.is_empty() and p:
		p.speed_mult = float(run.get("old_speed_mult", p.speed_mult))
		if run.kind == "tricks":
			p.air_tricks = false
			p.air_spin = 0.0
			p.stop_trick()
			if run.get("loaner", false):
				p.allowed = run.old_allowed
				if p.mode == "bike" and p.mode not in run.old_allowed: p.mode = run.old_mode if run.old_mode in run.old_allowed else "walk"
	if is_instance_valid(scene): scene.queue_free()
	if is_instance_valid(hud): hud.queue_free()
	scene = null
	hud = null
	banner = null; popup = null  # b93: they were freed with the HUD (ui_layout probed the stale banner every frame)
	_items.clear()
	_ramps.clear()
	run = {}

func cancel(message := "Round over."):
	if run.is_empty(): return
	clear()
	main().msg = message

func _finish(passed: bool, summary: String):
	if run.is_empty(): return
	var id: String = run.quest
	var index := int(run.step)
	var practice: bool = run.practice
	var record_key := "%s:%d:%s" % [id, index, run.kind] if not run.bonus else "%s:bonus:%s" % [id, run.spec.label]
	var records: Dictionary = wm.state().get_or_add("world_mission_arena", {})
	var previous: Dictionary = records.get(record_key, {})
	var record := previous.duplicate()
	record.attempts = int(previous.get("attempts", 0)) + 1
	if run.kind == "tricks": record.best_score = maxi(int(previous.get("best_score", 0)), int(run.score))
	elif passed:
		var best := float(previous.get("best_seconds", 0.0))
		record.best_seconds = snappedf(float(run.elapsed), 0.1) if best <= 0.0 else minf(best, snappedf(float(run.elapsed), 0.1))
	records[record_key] = record
	clear()
	if not passed:
		main().content.commit(summary)
		return
	if practice:
		main().content.commit(summary)
		return
	var s: Dictionary = wm.state()
	if s.quests.has(id) and int(s.quests[id].step) == index:
		main().content.advance(id)
		main().msg = summary

# ---------------------------------------------------------------- per frame

func sync(dt: float):
	if run.is_empty(): return
	var p = main().me()
	if not p or not is_instance_valid(scene):
		clear()
		return
	if is_instance_valid(popup) and popup_time > 0.0:
		popup_time -= dt
		popup.modulate.a = clampf(popup_time / 0.4, 0.0, 1.0)
	var paused: bool = main().menus.title_ui != null or wm.get_tree().paused or ControllerUI.blocks_gameplay() or main().lifestyle.inside
	var here: Vector3 = p.global_position
	var jumped := here.distance_to(_last_pos) > maxf(25.0, dt * 60.0)
	_last_pos = here
	var center: Vector3 = run.center
	if jumped or Vector2(here.x - center.x, here.z - center.z).length() > float(run.spec.get("radius", 40.0)) + 30.0:
		cancel("Round over.")
		return
	for item in _items:
		if is_instance_valid(item.node) and not item.taken: item.node.rotation.y += dt * 2.2
		if is_instance_valid(item.get("letter")) and p.cam:      # on the skin of the balloon, on the side she sees
			var middle: Vector3 = item.at + Vector3.UP * .05
			item.letter.global_position = middle + (p.cam.global_position - middle).limit_length(LETTER)
	if paused or dt <= 0.0 or dt > 0.5:
		_update_banner()
		return
	if float(run.finish_in) >= 0.0:
		run.finish_in = float(run.finish_in) - dt
		if float(run.finish_in) < 0.0: _complete()
		return
	match run.kind:
		"hop": _tick_hop(p, dt)
		"tricks": _tick_tricks(p, dt)
	_update_banner()

func _complete():
	match run.kind:
		"hop":
			var spec: Dictionary = run.spec
			var t := float(run.elapsed)
			var medal := ""
			if spec.has("gold_seconds"): medal = " · Gold" if t <= float(spec.gold_seconds) else " · Silver" if t <= float(spec.silver_seconds) else " · Bronze"
			_finish(true, "%s · %.1f s%s." % [spec.get("done_note", "Course complete!"), t, medal])
		"tricks":
			var spec: Dictionary = run.spec
			var score := int(run.score)
			var passed := score >= int(spec.target)
			var medal := "Gold" if score >= int(spec.gold) else "Silver" if score >= int(spec.silver) else "Bronze"
			var letters: int = _items.filter(func(i): return i.taken).size()
			var word: String = spec.get("word", "REEDY")
			var extra := " All %s letters!" % word if letters == word.length() else ""
			if passed: _finish(true, "%s · %d points · %s.%s" % [spec.get("done_note", "Session landed!"), score, medal, extra])
			else: _finish(false, "Time! %d of %d points." % [score, int(spec.target)])

# Use and the prompt line belonged to the retired build round; hop and tricks leave Use alone.
func use(_p: Node) -> bool:
	return false

func prompt() -> String:
	return ""

func mark() -> Array:
	if run.is_empty(): return []
	var at: Vector3 = run.center
	var label: String = run.spec.label
	for item in _items:
		if not item.taken:
			at = item.at
			label = item.label
			break
	return [{"xz": Vector2(at.x, at.z), "position": at, "label": label, "near_action": label}]

func _controls_line() -> String:
	match run.kind:
		"hop": return "%s to jump. Find all five acorns!" % BRIEFING.action("jump")
		"tricks": return "Ride up a ramp. In the air, steer to spin. %s or %s for a trick." % [BRIEFING.action("jump").trim_prefix("Press "), BRIEFING.action("sprint").trim_prefix("Press ")]
	return ""

# ---------------------------------------------------------------- shared helpers

func _local(x: float, z: float) -> Vector2:
	var yaw: float = run.yaw
	var c: Vector3 = run.center
	return Vector2(c.x + x * cos(yaw) + z * sin(yaw), c.z - x * sin(yaw) + z * cos(yaw))

func _dir(yaw_deg: float) -> Vector3:
	var a: float = run.yaw + deg_to_rad(yaw_deg)
	return Vector3(-sin(a), 0.0, -cos(a))

func _piece(what: String, at := Vector3.ZERO, on: Node3D = null) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	m.mesh = load(ART + what + ".res")
	(on if on else scene).add_child(m)
	m.position = at
	return m

func _text(parent: Node3D, text: String, at: Vector3, size := 48, color := Color("fff1d6")) -> Label3D:
	var l := Label3D.new()
	l.text = text
	l.font_size = size
	l.pixel_size = 0.01
	l.outline_size = maxi(8, size / 5)
	l.outline_modulate = Color(0.07, 0.045, 0.03, 0.9)
	l.modulate = color
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.no_depth_test = false
	l.fixed_size = false
	parent.add_child(l)
	l.position = at
	return l

func _pop(text: String, seconds := 1.4):
	if not is_instance_valid(popup): return
	popup.text = text
	popup_time = seconds
	popup.modulate.a = 1.0

func _chime(freq: float):
	if wm.has_method("_play_tone"): wm._play_tone(freq)

func _build_hud():
	hud = CanvasLayer.new()
	hud.layer = 6
	hud.name = "MissionArenaHud"
	main().add_child(hud)
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud.add_child(root)
	banner = PanelContainer.new()
	banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	banner.add_theme_stylebox_override("panel", MENUS._box(Color("fff4dc"), Color(0, 0, 0, 0), 0, 20, 22, 8))
	banner.set_anchors_preset(Control.PRESET_CENTER_TOP)
	banner.grow_horizontal = Control.GROW_DIRECTION_BOTH
	banner.position.y = 26
	root.add_child(banner)
	banner_line = _hud_label(banner, 26, MENUS.INK)
	popup = Label.new()
	popup.set_anchors_preset(Control.PRESET_CENTER)
	popup.grow_horizontal = Control.GROW_DIRECTION_BOTH
	popup.grow_vertical = Control.GROW_DIRECTION_BOTH
	popup.position.y = -190
	popup.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	popup.add_theme_font_size_override("font_size", 32)
	popup.add_theme_color_override("font_color", Color("fff4dc"))
	popup.add_theme_color_override("font_outline_color", MENUS.INK)
	popup.add_theme_constant_override("outline_size", 8)
	popup.mouse_filter = Control.MOUSE_FILTER_IGNORE
	popup.modulate.a = 0.0
	root.add_child(popup)

func _hud_label(parent: Control, size: int, color: Color) -> Label:
	var l := Label.new()
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(l)
	return l

func _clock(t: float) -> String:
	return "%d:%02d" % [int(t) / 60, int(t) % 60]

func _update_banner():
	if not is_instance_valid(banner): return
	match run.kind:
		"hop": banner_line.text = "%d of %d  ·  %s" % [_items.filter(func(i): return i.taken).size(), _items.size(), _clock(float(run.elapsed))]
		"tricks":
			var points: int = int(run.score) + int(run.combo_points) * maxi(1, int(run.combo_mult))
			banner_line.text = "%d points" % points if is_inf(float(run.time_left)) else "%d points  ·  %s" % [points, _clock(maxf(0.0, float(run.time_left)))]

# ---------------------------------------------------------------- hop

# At her full walking pace a jump carries her up to twice as far as the next platform is away. Like this a full stick brings her
# from the middle of one platform to the middle of the next, and from its edge she still lands on it.
func _hop_pace(p: Node, course: Array, spread: float) -> float:
	var apart := 0.0
	for i in range(1, course.size()):
		apart += Vector2(float(course[i][0]) - float(course[i - 1][0]), float(course[i][2]) - float(course[i - 1][2])).length() * spread
	apart /= maxf(1.0, course.size() - 1)
	var air := sqrt(2.0 * PLAYER.JUMP_H * p.gear_jump / PLAYER.GRAVITY) * 1.85  # s; she lands higher up than she jumped
	return clampf((apart - .2) / (air * float(PLAYER.MODES.walk.speed) * p.gear_speed), .4, 1.0)

func _start_hop(p: Node):
	if p.mode != "walk": p.mode = "walk"
	run.old_speed_mult = p.speed_mult
	var spec: Dictionary = run.spec
	var base_y: float = run.center.y
	p.speed_mult = minf(p.speed_mult, _hop_pace(p, spec.course, 1.0))
	var oak: Node3D = load("res://content/stops/oak.gd").new()      # stops.gd puts its own away during a round
	oak.stops = wm.stops
	oak.quest = run.quest
	if wm.completed(run.quest): oak.got = [0, 1, 2]
	scene.add_child(oak)
	oak.global_position = run.center
	oak.rotation.y = run.yaw
	oak.build()
	for entry in spec.collect:
		var xz := _local(float(entry[0]), float(entry[2]))
		var y := maxf(base_y + float(entry[1]), main().ground(xz).y + .25)
		var at := Vector3(xz.x, y + .9, xz.y)
		var node := _piece("acorn", at)
		node.scale = Vector3.ONE * ACORN
		_items.append({"node": node, "at": at, "label": str(entry[3]) if entry.size() > 3 else "", "taken": false})

func _tick_hop(p: Node, dt: float):
	if p.mode != "walk":
		return
	run.elapsed = float(run.elapsed) + dt
	var here: Vector3 = p.global_position + Vector3.UP * 0.9
	var remaining := 0
	for item in _items:
		if item.taken: continue
		if Vector2(here.x - item.at.x, here.z - item.at.z).length() < 1.25 and absf(here.y - item.at.y) < 1.4:
			item.taken = true
			var tween = wm.create_tween()
			tween.tween_property(item.node, "scale", Vector3.ONE * 0.01, 0.3)
			tween.tween_callback(item.node.hide)
			_chime(660.0 + 110.0 * _items.filter(func(i): return i.taken).size())
			_pop(str(item.label))
		else: remaining += 1
	if remaining == 0:
		_pop(run.spec.get("done_pop", "All collected!"), 1.6)
		run.finish_in = 0.9

# ---------------------------------------------------------------- tricks

func _start_tricks(p: Node):
	var spec: Dictionary = run.spec
	run.time_left = float(spec.get("time_limit", 90.0))
	run.combo_points = 0
	run.combo_mult = 0
	run.combo_timer = 0.0
	run.air = {}
	run.air_off = 0.0
	run.cooldown = 0.0
	if p.mode not in TRICK_MODES:
		run.loaner = true
		run.old_allowed = p.allowed.duplicate()
		run.old_mode = p.mode
		if "bike" not in p.allowed: p.allowed = p.allowed + ["bike"]
		p.mode = "bike"
	run.old_speed_mult = p.speed_mult
	p.speed_mult = minf(p.speed_mult, float(spec.get("speed_cap", 0.72)))
	p.air_tricks = true
	p.air_spin = 0.0
	for r in spec.ramps:
		_make_ramp(float(r[0]), float(r[1]), float(r[2]), float(r[3]), float(r[4]), float(r[5]))
	var word: String = spec.get("word", "REEDY")
	for i in mini(word.length(), spec.letters.size()):
		var e: Array = spec.letters[i]
		var xz := _local(float(e[0]), float(e[2]))
		var at := Vector3(xz.x, main().ground(xz).y + float(e[1]), xz.y)
		var node := _piece(BALLOONS[i % BALLOONS.size()], at + Vector3.DOWN * UP)
		var letter := _text(node, word[i], Vector3.UP * (UP + .05), 70, Color("fff4dc"))
		_items.append({"node": node, "at": at, "label": word[i] + "!", "taken": false, "letter": letter})

func _make_ramp(x: float, z: float, yaw_deg: float, length: float, height: float, width: float):
	var xz := _local(x, z)
	var forward := _dir(yaw_deg)
	var side := Vector3(-forward.z, 0, forward.x)
	var y0: float = main().ground(xz, false, false).y
	var y1: float = main().ground(Vector2(xz.x + forward.x * length, xz.y + forward.z * length), false, false).y
	var base := minf(y0, y1)
	var origin := Vector3(xz.x, y0, xz.y)
	var w := width * 0.5
	var bury := -0.45 - (y0 - base)
	var lift := height + maxf(0.0, y1 - y0) * 0.5
	# Body-local: -Z runs up the ramp; the low edge meets the ground at the origin.
	var pts := PackedVector3Array([Vector3(-w, 0.02, 0), Vector3(w, 0.02, 0), Vector3(w, lift, -length), Vector3(-w, lift, -length),
		Vector3(-w, bury, 0), Vector3(w, bury, 0), Vector3(w, bury, -length), Vector3(-w, bury, -length)])
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var convex := ConvexPolygonShape3D.new()
	convex.points = pts
	shape.shape = convex
	body.add_child(shape)
	scene.add_child(body)
	body.global_position = origin
	body.look_at(origin + forward, Vector3.UP)
	_piece("ramp", Vector3.ZERO, body).scale = Vector3(width / 2.8, lift, length / 3.2)
	_ramps.append({"origin": origin, "forward": forward, "side": side, "length": length, "width": width, "height": lift})

func _tick_tricks(p: Node, dt: float):
	var spec: Dictionary = run.spec
	run.time_left = float(run.time_left) - dt
	run.elapsed = float(run.elapsed) + dt
	run.cooldown = maxf(0.0, float(run.cooldown) - dt)
	if p.mode not in TRICK_MODES:
		p.mode = "bike" if "bike" in p.allowed else p.mode
	var floor: bool = p.is_on_floor()
	var here: Vector3 = p.global_position
	var heading: Vector3 = -p.global_basis.z
	# Kickers: riding up the last part of a ramp throws you into the air.
	if floor and float(run.cooldown) <= 0.0 and float(p.speed) > 3.0:
		for r in _ramps:
			var rel: Vector3 = here - r.origin
			var u: float = rel.dot(r.forward)
			var v: float = rel.dot(r.side)
			if u > r.length * 0.55 and u < r.length + 0.35 and absf(v) < r.width * 0.5 + 0.25 and heading.dot(r.forward) > 0.55:
				p.velocity.y = clampf(3.6 + float(p.speed) * 0.32, 5.6, 8.4)
				run.cooldown = 0.7
				run.kicked = true
				break
	var air: Dictionary = run.air
	if not floor:
		run.air_off = float(run.air_off) + dt
		if air.is_empty() and float(run.air_off) > AIR_GRACE:
			air = {"t": float(run.air_off), "tricks": [], "kicker": run.get("kicked", false)}
			run.air = air
			run.kicked = false
			p.air_spin = 0.0
		if not air.is_empty():
			air.t = float(air.t) + dt
			if float(air.t) > 0.15 and p.trick_kind == "":
				if Input.is_action_just_pressed("jump") and p.start_trick("superman", 0.55): air.tricks.append("Superman")
				elif Input.is_action_just_pressed("sprint") and p.start_trick("tabletop", 0.55): air.tricks.append("Tabletop")
	else:
		run.air_off = 0.0
		if not air.is_empty():
			_land(p, air)
			p.air_spin = wrapf(p.air_spin, -PI, PI)  # unwind whole turns; the rest settles below
		run.air = {}
		if absf(p.air_spin) > 0.001: p.air_spin = lerp_angle(p.air_spin, 0.0, clampf(dt * 14.0, 0.0, 1.0))
		if absf(p.air_spin) < 0.02: p.air_spin = 0.0
		if int(run.combo_points) > 0:
			run.combo_timer = float(run.combo_timer) - dt
			if float(run.combo_timer) <= 0.0: _bank_combo()
	var here_up := here + Vector3.UP * 0.9
	for item in _items:
		if not item.taken and here_up.distance_to(item.at) < 1.9:
			item.taken = true
			item.node.hide()
			run.score = int(run.score) + 250
			_chime(880.0)
			_pop(item.label)
	if is_inf(float(run.time_left)) and int(run.score) >= int(run.spec.target) and run.air.is_empty():
		run.finish_in = 0.4
	if float(run.time_left) <= 0.0:
		if int(run.score) + int(run.combo_points) * maxi(1, int(run.combo_mult)) < int(run.spec.target) and not run.practice:
			main().content._retry_missions([run.quest], "Time's up")
			return
		if not run.air.is_empty(): _land(p, run.air)
		_bank_combo()
		run.time_left = 0.0
		run.finish_in = 0.4
		_pop("Time!", 1.0)

func _land(p: Node, air: Dictionary):
	var t := float(air.t)
	var spin := rad_to_deg(absf(p.air_spin))
	var halves := int(round(spin / 180.0))
	var residue := absf(spin - halves * 180.0)
	if t < 0.32 and halves == 0 and air.tricks.is_empty(): return
	if residue > 70.0:
		run.combo_points = 0
		run.combo_mult = 0
		_pop("Oops!", 1.2)
		_chime(220.0)
		return
	var names: Array[String] = []
	var points := int(t * 120.0)
	if air.get("kicker", false): points += 60
	if halves > 0:
		names.append(str(halves * 180))
		points += halves * 180
	for trick in air.tricks:
		names.append(trick)
		points += 280
	if names.is_empty(): names.append("Big air" if t > 0.9 else "Hop")
	run.combo_points = int(run.combo_points) + points
	run.combo_mult = int(run.combo_mult) + maxi(1, names.size())
	run.combo_timer = COMBO_WINDOW
	_pop("%s  +%d" % [" + ".join(names), points], 1.3)
	_chime(520.0 + 60.0 * mini(int(run.combo_mult), 8))

func _bank_combo():
	if int(run.combo_points) <= 0: return
	var total := int(run.combo_points) * maxi(1, int(run.combo_mult))
	run.score = int(run.score) + total
	if int(run.combo_mult) > 1: _pop("Combo banked  +%d" % total, 1.4)
	run.combo_points = 0
	run.combo_mult = 0
