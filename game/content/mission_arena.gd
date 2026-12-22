extends RefCounted
# In-world mission games (b30). They replace the tabletop layout puzzles:
#   hop     a floating platform climb on foot: jump between stones, collect every item
#   tricks  a ramp park on wheels: launch off kickers, spin (steer in the air), grab
#           (Jump / Sprint in the air), chain combos and grab the R-E-E-D-Y letters
# (b93: the grid "build" round's only user, Tina's play yard, is now content/room_to_grow/.)
# A round lives only while you play it. Leaving the area, fast travel or ending the
# round from Help costs nothing; story steps advance exactly once.
const MENUS = preload("res://ui/menus.gd")
const BRIEFING = preload("res://content/mission_briefing.gd")
const PLAYER = preload("res://player/player.gd")
const KINDS := ["hop", "tricks"]
const TRICK_MODES := ["bike", "ebike", "cargo_bike", "scooter", "skates"]
const AIR_GRACE := 0.08
const COMBO_WINDOW := 2.2
var wm: Node
var run: Dictionary = {}
var scene: Node3D
var hud: CanvasLayer
var banner: PanelContainer
var banner_title: Label
var banner_line: Label
var banner_goal: Label
var popup: Label
var popup_time := 0.0
var _items: Array = []          # hop collectibles / trick letters: {node, at, label, taken}
var _ramps: Array = []          # {origin, forward, side, length, width, height}
var _bobbers: Array = []        # {body, base, phase}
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
	main().msg = spec.get("start_note", "Round started. " + _controls_line())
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
	_bobbers.clear()
	run = {}

func cancel(message := "Round ended. Use the mission marker to start again; retries are free."):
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
		main().content.commit(summary + " Use the marker to try again; retries are free.")
		return
	if practice:
		main().content.commit(summary + " Practice never repeats story rewards.")
		return
	var s: Dictionary = wm.state()
	if s.quests.has(id) and int(s.quests[id].step) == index:
		main().content.advance(id)
		main().msg = summary + " Next: " + BRIEFING.instruction(main(), id) if s.quests.has(id) else summary + " " + main().msg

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
		cancel("Round ended when you left the area. Use the mission marker to play again; retries are free.")
		return
	for b in _bobbers:
		if is_instance_valid(b.body):
			b.phase += dt
			b.body.global_position = b.base + Vector3.UP * sin(b.phase * TAU / 3.2) * 0.45
	for item in _items:
		if is_instance_valid(item.node) and not item.taken: item.node.rotation.y += dt * 2.2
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
		"hop": return "%s to jump. Collect all the %s." % [BRIEFING.action("jump"), run.spec.get("item_name", "items")]
		"tricks": return "Ride off the ramps. In the air: steer to spin, %s or %s to grab." % [BRIEFING.action("jump"), BRIEFING.action("sprint")]
	return ""

# ---------------------------------------------------------------- shared helpers

func _local(x: float, z: float) -> Vector2:
	var yaw: float = run.yaw
	var c: Vector3 = run.center
	return Vector2(c.x + x * cos(yaw) + z * sin(yaw), c.z - x * sin(yaw) + z * cos(yaw))

func _dir(yaw_deg: float) -> Vector3:
	var a: float = run.yaw + deg_to_rad(yaw_deg)
	return Vector3(-sin(a), 0.0, -cos(a))

func _mat(color: Color, unshaded := false) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = 0.85
	if unshaded: m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	if color.a < 1.0: m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	return m

func _box(parent: Node3D, size: Vector3, at: Vector3, color: Color, unshaded := false) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = _mat(color, unshaded)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if unshaded else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	parent.add_child(mi)
	mi.position = at
	return mi

func _cyl(parent: Node3D, radius: float, height: float, at: Vector3, color: Color) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = radius
	cm.bottom_radius = radius
	cm.height = height
	cm.radial_segments = 8
	cm.rings = 1
	mi.mesh = cm
	mi.material_override = _mat(color)
	parent.add_child(mi)
	mi.position = at
	return mi

func _ball(parent: Node3D, radius: float, at: Vector3, color: Color) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = radius
	sm.height = radius * 2.0
	sm.radial_segments = 10
	sm.rings = 5
	mi.mesh = sm
	mi.material_override = _mat(color)
	parent.add_child(mi)
	mi.position = at
	return mi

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
	var sb := MENUS._box(Color(MENUS.INK, 0.78), Color(MENUS.ACCENT, 0.45), 1, 16, 18, 8)
	banner.add_theme_stylebox_override("panel", sb)
	banner.set_anchors_preset(Control.PRESET_CENTER_TOP)
	banner.grow_horizontal = Control.GROW_DIRECTION_BOTH
	banner.position.y = 64
	root.add_child(banner)
	var col := VBoxContainer.new()
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_theme_constant_override("separation", 1)
	banner.add_child(col)
	banner_title = _hud_label(col, 15, MENUS.ACCENT)
	banner_title.theme_type_variation = "SmallCaps"
	banner_line = _hud_label(col, 24, MENUS.TEXT)
	banner_goal = _hud_label(col, 15, Color(MENUS.TEXT, 0.85))
	popup = Label.new()
	popup.set_anchors_preset(Control.PRESET_CENTER)
	popup.grow_horizontal = Control.GROW_DIRECTION_BOTH
	popup.grow_vertical = Control.GROW_DIRECTION_BOTH
	popup.position.y = -150
	popup.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	popup.add_theme_font_size_override("font_size", 38)
	popup.add_theme_color_override("font_color", MENUS.GOLD)
	popup.add_theme_color_override("font_outline_color", MENUS.INK)
	popup.add_theme_constant_override("outline_size", 10)
	popup.mouse_filter = Control.MOUSE_FILTER_IGNORE
	popup.modulate.a = 0.0
	root.add_child(popup)
	banner_title.text = run.spec.label

func _hud_label(parent: Control, size: int, color: Color) -> Label:
	var l := Label.new()
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(l)
	return l

func _update_banner():
	if not is_instance_valid(banner): return
	var line := ""
	var goal := ""
	match run.kind:
		"hop":
			var got: int = _items.filter(func(i): return i.taken).size()
			line = "%s %d/%d  ·  %.1f s" % [run.spec.get("item_name", "Items").capitalize(), got, _items.size(), float(run.elapsed)]
			goal = "%s to jump · steer in the air · fall off and just climb back up" % BRIEFING.action("jump") if got < _items.size() else "Done!"
		"tricks":
			var left := maxf(0.0, float(run.time_left))
			line = "%d pts · No time limit" % int(run.score) if is_inf(left) else "%d pts  ·  %d:%02d" % [int(run.score), int(left) / 60, int(left) % 60]
			if int(run.combo_points) > 0: line += "  ·  combo %d × %d" % [int(run.combo_points), int(run.combo_mult)]
			var word: String = run.spec.get("word", "REEDY")
			var letters := ""
			for i in _items.size(): letters += word[i] if _items[i].taken else "_"
			goal = "Goal %d  ·  Letters %s  ·  Steer in the air to spin; %s / %s to grab" % [int(run.spec.target), letters, BRIEFING.action("jump"), BRIEFING.action("sprint")]
	banner_line.text = line
	banner_goal.text = goal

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
	var palette: Array = [Color(spec.get("color_a", "d9b98a")), Color(spec.get("color_b", "a8c6a0"))]
	var style: String = spec.get("style", "stone")
	var spread := float(spec.get("spread", 1.0))  # b47: horizontal scale of the course and its items (wider gaps)
	p.speed_mult = minf(p.speed_mult, _hop_pace(p, spec.course, spread))
	for i in spec.course.size():
		var c: Array = spec.course[i]
		var xz := _local(float(c[0]) * spread, float(c[2]) * spread)
		var ground: float = main().ground(xz).y
		var top := maxf(base_y + float(c[1]), ground + 0.25)
		var size := Vector3(float(c[3]), 0.36, float(c[4]))
		var body: StaticBody3D = AnimatableBody3D.new() if c.size() > 5 and str(c[5]) == "bob" else StaticBody3D.new()
		var shape := CollisionShape3D.new()
		var bs := BoxShape3D.new()
		bs.size = size
		shape.shape = bs
		body.add_child(shape)
		# Placed before it enters the tree: a bobbing platform follows the physics and jumps back to where it came in.
		body.position = Vector3(xz.x, top - size.y * 0.5, xz.y)
		body.rotation.y = run.yaw + deg_to_rad(float(i) * 23.0)
		scene.add_child(body)
		var color: Color = palette[i % 2]
		if i == spec.course.size() - 1: color = Color(spec.get("color_top", "efc77d"))
		_box(body, size, Vector3.ZERO, color)
		_box(body, Vector3(size.x * 0.82, 0.04, size.z * 0.82), Vector3(0, size.y * 0.5 + 0.005, 0), color.lightened(0.25))
		var drop := top - ground
		if style == "wood" and drop > 0.6 and drop < 14.0:
			for corner in [Vector3(-1, 0, -1), Vector3(1, 0, 1)]:
				_cyl(body, 0.09, drop, Vector3(corner.x * size.x * 0.38, -drop * 0.5, corner.z * size.z * 0.38), Color("6d4c33"))
		elif style == "balloon":
			_cyl(body, 0.012, 1.6, Vector3(0, 0.95, 0), Color("f4eadb"))
			_ball(body, 0.42, Vector3(0, 2.0, 0), [Color("e8724f"), Color("6cb6d9"), Color("f2c14e"), Color("8bc97b")][i % 4])
		if c.size() > 5 and str(c[5]) == "bob":
			body.set("sync_to_physics", true)
			_bobbers.append({"body": body, "base": body.global_position, "phase": float(i)})
	for entry in spec.collect:
		var xz := _local(float(entry[0]) * spread, float(entry[2]) * spread)
		var top := maxf(base_y + float(entry[1]), main().ground(xz).y + 0.25)
		var at := Vector3(xz.x, top + 0.9, xz.y)
		var node := Node3D.new()
		scene.add_child(node)
		node.global_position = at
		var label: String = str(entry[3]) if entry.size() > 3 else spec.get("item_name", "item")
		_hop_item(node, spec.get("item", "pennant"), label)
		_items.append({"node": node, "at": at, "label": label, "taken": false})
	var first: Array = spec.course[0]
	var fxz := _local(float(first[0]) * spread, float(first[2]) * spread)
	_text(scene, "START", Vector3(fxz.x, maxf(base_y + float(first[1]), main().ground(fxz).y + 0.25) + 1.6, fxz.y), 56, Color("efc77d"))

# b47 (Bennett: "Green pennant" was pink): a flag takes the colour its label names; otherwise the coral tour colour.
const FLAG_COLORS := {"green": "4f9d55", "blue": "3a78c9", "red": "c8483c", "yellow": "f2c14e", "orange": "e8873a", "purple": "8a5cc2", "white": "f4eadb"}
static func flag_color(label: String) -> Color:
	var l := label.to_lower()
	for k in FLAG_COLORS:
		if l.contains(k): return Color(FLAG_COLORS[k])
	return Color("e8724f")

func _hop_item(node: Node3D, kind: String, label := ""):
	match kind:
		"print":
			_box(node, Vector3(0.9, 0.7, 0.06), Vector3.ZERO, Color("6d4c33"))
			_box(node, Vector3(0.76, 0.56, 0.08), Vector3.ZERO, Color("cfe3c4"), true)
			_ball(node, 0.12, Vector3(0.1, 0.05, 0.05), Color("d9773b"))
		"acorn":
			_ball(node, 0.26, Vector3.ZERO, Color("b07a3c"))
			_ball(node, 0.2, Vector3(0, 0.2, 0), Color("6b4a2a"))
		_:
			_cyl(node, 0.03, 1.1, Vector3(0, 0, 0), Color("f4eadb"))
			var flag := _box(node, Vector3(0.62, 0.38, 0.03), Vector3(0.32, 0.32, 0), flag_color(label), true)
			flag.rotation.z = -0.08
	var glow := _ball(node, 0.55, Vector3.ZERO, Color(1.0, 0.87, 0.5, 0.18))
	glow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

func _tick_hop(p: Node, dt: float):
	if p.mode != "walk":
		main().msg = "The hop course is on foot. Switch back to walking to keep going."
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
		var node := Node3D.new()
		scene.add_child(node)
		node.global_position = at
		var l := _text(node, word[i], Vector3.ZERO, 150, Color("ffd36b"))
		l.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
		_items.append({"node": node, "at": at, "label": word[i] + "!", "taken": false})
	# A low painted pad marks the park so it reads as a place, not loose ramps.
	_drape_pad(float(spec.get("pad", [26, 26])[0]), float(spec.get("pad", [26, 26])[1]))

func _drape_pad(sx: float, sz: float):
	# A concrete pad laid over the terrain in 2 m cells, so slopes never swallow half of it.
	var nx := maxi(1, int(ceil(sx / 2.0)))
	var nz := maxi(1, int(ceil(sz / 2.0)))
	var pts := []
	for j in nz + 1:
		var row := []
		for i in nx + 1:
			var lx := -sx * 0.5 + sx * float(i) / float(nx)
			var lz := -sz * 0.5 + sz * float(j) / float(nz)
			var xz := _local(lx, lz)
			row.append(main().ground(xz) + Vector3.UP * 0.06)
		pts.append(row)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for j in nz:
		for i in nx:
			for k in [[0, 0], [1, 0], [1, 1], [0, 0], [1, 1], [0, 1]]:
				st.add_vertex(pts[j + k[1]][i + k[0]])
	st.generate_normals()
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	var concrete := _mat(Color(0.66, 0.64, 0.6))
	concrete.cull_mode = BaseMaterial3D.CULL_DISABLED
	mi.material_override = concrete
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	scene.add_child(mi)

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
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for quad in [[0, 1, 2, 3], [1, 5, 6, 2], [4, 0, 3, 7], [3, 2, 6, 7], [5, 4, 7, 6]]:
		for t in [[quad[0], quad[1], quad[2]], [quad[0], quad[2], quad[3]]]:
			for k in t: st.add_vertex(pts[k])
	st.generate_normals()
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	var ply := _mat(Color("c9a46c"))
	ply.cull_mode = BaseMaterial3D.CULL_DISABLED
	mi.material_override = ply
	body.add_child(mi)
	_box(body, Vector3(width + 0.04, 0.06, 0.18), Vector3(0, lift + 0.01, -length + 0.09), Color("e8724f"))
	for s in [-1.0, 1.0]:
		var edge := _box(body, Vector3(0.05, 0.05, length * 1.02), Vector3(s * (w + 0.01), lift * 0.5 + 0.02, -length * 0.5), Color("3f3a35"))
		edge.rotation.x = atan2(lift, length)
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
			_pop("%s  +250" % item.label)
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
		_pop("Bail! Combo lost", 1.2)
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
