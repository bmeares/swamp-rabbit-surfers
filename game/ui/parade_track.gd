extends PanelContainer
# Mary's Christmas parade (q_mary_parade). b39 RHYTHM: no longer a timing track. It is a trick show: ride with Santa down
# Main Street and chain tricks for the crowd. There is nothing to miss: every trick scores. Different tricks back to back
# grow the combo multiplier; repeating one trick three times running earns half points ("Mix it up!"). Tricks fill the
# crowd's cheer meter through four hype levels (each level-up is a cheer burst: confetti, the crowd jumps, the cheer
# swells; at ROARING tricks score x1.5). Now and then the crowd asks for a trick ("Crowd wants: TWIRL!") for bonus points.
# On 3 or 4 tricks, using every trick in one run is a FULL SET bonus. Reach the points goal by the end of the route.
# Trick count follows the story difficulty (DIFF.lanes: 2 / 3 / 4); the goal scales with DIFF.parade_pass_ratio.
# Allocation-free per frame: fixed particle and floater pools, no array building in _process.
const CONCERT := preload("res://ui/concert_track.gd")  # shared lane colours, shapes and input maps
const DIFF_PATH := "res://content/difficulty.gd"
const DURATION := 60.0
const CHAIN_GAP := 2.2          # s after a trick lands before the chain lapses
const REQUEST_SECONDS := 7.0
const TRICK_SETS := {"bike": ["wheelie", "hop", "superman", "tabletop"], "skates": ["twirl", "backwards", "hop", "superman"]}
const NAMES := {"wheelie":"Wheelie", "twirl":"Twirl", "backwards":"Backwards", "hop":"Hop", "superman":"Superman", "tabletop":"Tabletop"}
const SHOUTS := {"wheelie":"WHEELIE!", "twirl":"TWIRL!", "backwards":"BACKWARD SKATE!", "hop":"BUNNY HOP!", "superman":"SUPERMAN!", "tabletop":"TABLETOP!"}
const DUR := {"wheelie":.95, "twirl":.8, "backwards":1.0, "hop":.6, "superman":.85, "tabletop":.8}
const BASE := {"wheelie":100, "twirl":100, "backwards":110, "hop":80, "superman":130, "tabletop":130}
# Points goal per trick count before the difficulty scaler (calibrated by tools/check_b39_rhythm.gd: a relaxed rider
# alternating tricks every ~1.5 s without chasing requests clears it with room to spare; one trick spammed does not).
const GOAL_BASE := {2: 10000, 3: 13000, 4: 16000}
const HYPE_AT := [0.0, 25.0, 50.0, 80.0]
const HYPE_NAMES := ["Warming up", "Clapping", "Cheering", "ROARING"]
const INK := Color("0d1418")
const CREAM := Color("fff4dc")
const GOLD := Color("ffd27a")
const HOLLY := Color("e8505b")
const PINE := Color("53c48d")
const PARTICLES := 160
const FLOATERS := 6

var life: Node
var mode := "bike"
var elapsed := 0.0
var tricks: Array = []
var colors: Array = []
var shapes: Array = []
var pad_labels: Array = []
var key_labels: Array = []
var points := 0
var target := 6000
var chain := 0
var variety := 0
var best_combo := 0
var mult := 1.0
var cheer := 0.0
var hype_level := 0
var last_kind := ""
var prev_kind := ""
var busy_until := 0.0
var queued := ""
var chain_until := 0.0
var set_mask := 0               # which tricks this chain has used since the last FULL SET
var request_kind := ""
var request_until := 0.0
var next_request := 7.0
var requests_met := 0
var tricks_done := 0
var full_sets := 0
var goal_reached := false
var finished := false
var hits := 0                   # tricks landed (lifestyle's result line)
var rng := RandomNumberGenerator.new()
var dp := 1.0
var device_style := ""
# the big centre call-out
var big_text := ""
var big_sub := ""
var big_color := GOLD
var big_born := -10.0
# small rising "+points" floaters (a ring of FLOATERS)
var fl_text: Array = []
var fl_born := PackedFloat32Array()
var fl_color: Array = []
var fl_x := PackedFloat32Array()
var fl_next := 0
# confetti / sparkle particles (a ring of PARTICLES): position, velocity, birth, colour index, spin
var pt_pos := PackedVector2Array()
var pt_vel := PackedVector2Array()
var pt_born := PackedFloat32Array()
var pt_col := PackedInt32Array()
var pt_next := 0
const CONFETTI := [Color("ff6b6b"), Color("ffd166"), Color("6fe3b4"), Color("7cc8ff"), Color("f59ad6"), Color("fff4dc")]
var canvas: Control
var _sb_plate := StyleBoxFlat.new()  # reused every frame (no per-frame allocations)
var _sb_meter := StyleBoxFlat.new()
var _sb_glow := StyleBoxFlat.new()
var _sb_request := StyleBoxFlat.new()
var _sb_chip := StyleBoxFlat.new()
var trick_buttons: Array[Button] = []
var leave: Button
var badges: Control              # drawn over the trick buttons: each trick's shape, and the crowd-request outline

static func trick_count(main) -> int:
	return CONCERT.lane_count(main)

static func goal_for(main, count: int) -> int:
	var ratio := .55
	if main != null and ResourceLoader.exists(DIFF_PATH): ratio = float(load(DIFF_PATH).parade_pass_ratio(main))
	return int(round(float(GOAL_BASE[clampi(count, 2, 4)]) * ratio / .55 / 50.0)) * 50

static func tricks_for(ride: String, count: int) -> Array:
	var all: Array = TRICK_SETS["skates" if ride == "skates" else "bike"]
	if ride == "skates" and count == 2: return ["twirl", "backwards"]
	return all.slice(0, clampi(count, 2, 4))

func _ready():
	name = "ParadeTrack"
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	rng.seed = 1225
	var count := trick_count(life.main if life else null)
	setup(count, goal_for(life.main if life else null, count))
	for i in FLOATERS:
		fl_text.append(""); fl_color.append(CREAM)
	fl_born.resize(FLOATERS); fl_born.fill(-10.0); fl_x.resize(FLOATERS)
	_sb_chip.set_corner_radius_all(int(12 * dp)); _sb_chip.set_border_width_all(1)
	pt_pos.resize(PARTICLES); pt_vel.resize(PARTICLES); pt_born.resize(PARTICLES); pt_born.fill(-10.0); pt_col.resize(PARTICLES)
	canvas = Control.new(); canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE; add_child(canvas)
	leave = Button.new(); leave.name = "Leave"; leave.focus_mode = Control.FOCUS_NONE
	leave.pressed.connect(func(): life.end_story_concert(); life.close_panel())
	canvas.add_child(leave)
	badges = Control.new(); badges.mouse_filter = Control.MOUSE_FILTER_IGNORE; badges.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	badges.draw.connect(_draw_badges)
	_build_buttons()
	_say("Ride with Santa!", "Chain different tricks · make the crowd cheer", GOLD)
	get_viewport().size_changed.connect(layout)
	layout()

# Trick set, colours and goal (also called by tools/check_b39_rhythm.gd).
func setup(count: int, goal: int):
	tricks = tricks_for(mode, count)
	var n := tricks.size()
	if n == 2:
		colors = CONCERT.COLORS; shapes = ["circle", "diamond"]; pad_labels = CONCERT.PAD_LABELS; key_labels = CONCERT.KEY_LABELS
	else:
		var ls: Dictionary = CONCERT.LANE_SETS[n]
		colors = ls.colors; shapes = ls.shapes; pad_labels = ls.pad; key_labels = ls.keys
	colors = preload("res://ui/a11y_prefs.gd").lane_colors(colors)  # b40 UX: the colour-blind-safe set when chosen
	target = goal
	if canvas: _build_buttons()

func _build_buttons():
	for b in trick_buttons: b.queue_free()
	trick_buttons.clear()
	for i in tricks.size():
		var b := Button.new()
		b.focus_mode = Control.FOCUS_NONE
		b.button_down.connect(trick.bind(i))
		var c: Color = colors[i]
		for state in ["normal", "hover", "pressed", "focus", "disabled"]:
			var st := StyleBoxFlat.new()
			st.bg_color = Color(INK.lerp(c, .18), .82 if state != "pressed" else .95)
			st.border_color = Color(c, .95 if state == "pressed" else .7)
			st.set_border_width_all(2)
			st.set_corner_radius_all(18)
			st.shadow_color = Color(c, .4 if state == "pressed" else .15)
			st.shadow_size = 12 if state == "pressed" else 5
			b.add_theme_stylebox_override(state, st)
		for state in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
			b.add_theme_color_override(state, c.lightened(.3))
		canvas.add_child(b)
		trick_buttons.append(b)
	if badges:
		if badges.get_parent() == null: canvas.add_child(badges)
		canvas.move_child(badges, -1)

func input_style() -> String:
	return "touch" if preload("res://ui/touch_controls.gd").wanted() else "pad" if preload("res://ui/input_prompts.gd").pad() else "keys"

func layout():
	if not is_inside_tree(): return
	device_style = input_style()
	var view := get_viewport_rect().size
	var touch := device_style == "touch"
	dp = preload("res://ui/touch_scroll.gd").dp(get_viewport()) if touch else 1.0
	theme = life.main.menus.touch_theme(dp)
	leave.text = "Leave" if touch else "Leave · Start" if device_style == "pad" else "Leave · Esc"
	leave.size = Vector2(maxf(140 * dp, leave.get_combined_minimum_size().x), 44 * dp)
	leave.position = Vector2(view.x - leave.size.x - 14 * dp, 12 * dp)
	var n := trick_buttons.size()
	var gap := 10.0 * dp
	var width := minf((view.x - 32 * dp - gap * (n - 1)) / n, 300 * dp)
	var x0 := (view.x - (width * n + gap * (n - 1))) * .5
	for i in n:
		var b := trick_buttons[i]
		b.position = Vector2(x0 + i * (width + gap), view.y - 70 * dp)
		b.size = Vector2(width, 58 * dp)
		var hint: String = "" if touch else (pad_labels[i] if device_style == "pad" else key_labels[i]) + " · "
		b.text = hint + NAMES[tricks[i]]
		b.add_theme_font_size_override("font_size", int((20 if n < 4 else 18) * dp))

# ---- input -------------------------------------------------------------------------------------------------------
# Keys D F (J K) like the concert, Space = first trick; pad face buttons / D-pad as in the concert (2: A X, B Y also
# work; 3: X A B; 4: X A B Y); touch buttons. Only presses matter: there is nothing to hold.
func _input(e: InputEvent):
	preload("res://ui/input_prompts.gd").note_event(e)  # labels follow the device last used, not a plugged-in pad
	var index := -1
	if e is InputEventKey and not e.echo:
		index = CONCERT.key_slot_for(tricks.size(), e)
		if index < 0 and e.physical_keycode == KEY_SPACE: index = 0
		if index < 0 and tricks.size() == 2 and e.physical_keycode == KEY_L: index = 1  # the 2.17 parade's third key
	elif e is InputEventJoypadButton:
		ControllerUI.pad_active = true
		index = CONCERT.pad_slot_for(tricks.size(), e.button_index)
	if index >= 0 and index < tricks.size():
		if e.pressed: trick(index)
		get_viewport().set_input_as_handled()

func trick(index: int):
	if finished or index < 0 or index >= tricks.size(): return
	var kind: String = tricks[index]
	if elapsed < busy_until - .12:  # mid-trick: remember the press and chain it the moment this one lands
		queued = kind
		return
	_do_trick(kind, index)

func _do_trick(kind: String, index: int):
	queued = ""
	if chain > 0 and elapsed > chain_until: _end_chain()
	var fresh := kind != last_kind
	var stale := kind == last_kind and kind == prev_kind
	chain += 1
	if fresh: variety += 1
	var cap := 3.0 + .5 * tricks.size()  # x4 / x4.5 / x5
	mult = minf(cap, 1.0 + .25 * variety)
	best_combo = maxi(best_combo, chain)
	var boost := 1.5 if hype_level == 3 else 1.0
	var gain := int(round(float(BASE[kind]) * mult * boost * (.5 if stale else 1.0) / 5.0)) * 5
	var sub := "+%d" % gain
	var col: Color = colors[index]
	var shout: String = SHOUTS[kind]
	var big := false
	if stale: sub += " · Mix it up!"
	elif chain >= 3 and fresh: sub += " · Combo x%s" % _mult_text()
	if kind == request_kind:
		var bonus := int(round(400.0 * mult / 10.0)) * 10
		gain += bonus
		requests_met += 1
		request_kind = ""
		next_request = elapsed + rng.randf_range(4.0, 7.0)
		cheer += 15.0
		sub = "+%d · The crowd asked for it!" % gain
		shout = "REQUEST! " + SHOUTS[kind]
		big = true
		_audio("coin_pickup", -4.0, 1.15)
	set_mask |= 1 << index
	if tricks.size() >= 3 and set_mask == (1 << tricks.size()) - 1:
		var full := 150 * tricks.size()
		gain += full
		full_sets += 1
		set_mask = 0
		_floater("FULL SET +%d" % full, PINE)
		big = true
	points += gain
	tricks_done += 1
	hits = tricks_done
	cheer = minf(100.0, cheer + (1.0 if stale else 3.0 + 1.5 * mult))
	prev_kind = last_kind
	last_kind = kind
	var dur: float = DUR[kind]
	busy_until = elapsed + dur
	chain_until = busy_until + CHAIN_GAP
	_say(shout, sub, col)
	_sparkle(Vector2(size.x * .5, _callout_y() - 14 * dp), 12 if not big else 26, index)
	if big: _confetti(16)
	if life:
		if is_instance_valid(life.outdoor_stage) and life.outdoor_stage.has_method("perform"): life.outdoor_stage.perform(kind, dur)
		elif life.main.me():
			life.main.me().stop_trick()
			life.main.me().start_trick(kind, dur)
		if is_instance_valid(life.outdoor_stage) and life.outdoor_stage.has_method("trick_landed"): life.outdoor_stage.trick_landed(big)
	if not goal_reached and points >= target:
		goal_reached = true
		_floater("Goal reached!", GOLD)
		_audio("quest_complete", -8.0)
		_confetti(30)
	_update_hype()

func _end_chain():
	if chain >= 4:
		var bonus := chain * 25
		points += bonus
		_floater("Chain of %d · +%d" % [chain, bonus], GOLD)
	chain = 0
	variety = 0
	mult = 1.0
	set_mask = 0
	last_kind = ""
	prev_kind = ""

func _update_hype():
	var level := hype_level
	while level < 3 and cheer >= HYPE_AT[level + 1]: level += 1
	while level > 0 and cheer < HYPE_AT[level] - 6.0: level -= 1
	if level > hype_level:
		_say("The crowd is %s!" % HYPE_NAMES[level].to_upper(), "", HOLLY if level == 3 else GOLD)
		if level == 3: _floater("ROARING · tricks x1.5", HOLLY)
		_confetti(14 + 8 * level)
		if life and is_instance_valid(life.outdoor_stage) and life.outdoor_stage.has_method("cheer_burst"): life.outdoor_stage.cheer_burst(level)
	if level != hype_level and life and is_instance_valid(life.outdoor_stage) and "hype_level" in life.outdoor_stage: life.outdoor_stage.hype_level = level
	hype_level = level

func _audio(id: String, db := 0.0, pitch := 1.0):
	var a := get_node_or_null("/root/Audio")
	if a: a.play_event(id, null, db, pitch)

func _mult_text() -> String:
	return ("%.2f" % mult).trim_suffix("0").trim_suffix("0").trim_suffix(".")

# ---- per frame ----------------------------------------------------------------------------------------------------
func _process(dt):
	step(dt)
	if input_style() != device_style: layout()
	queue_redraw()

func step(dt: float):  # the simulation, separate from drawing so tools/check_b39_rhythm.gd can drive it
	if finished: return
	elapsed += dt
	if queued != "" and elapsed >= busy_until - .12: _do_trick(queued, tricks.find(queued))
	if chain > 0 and elapsed > chain_until: _end_chain()
	if elapsed > busy_until + 1.0: cheer = maxf(0.0, cheer - 4.0 * dt)
	if request_kind != "" and elapsed > request_until:
		request_kind = ""
		next_request = elapsed + rng.randf_range(3.0, 5.0)
	elif request_kind == "" and elapsed >= next_request and elapsed < DURATION - REQUEST_SECONDS:
		var pick: String = tricks[rng.randi_range(0, tricks.size() - 1)]
		if pick == last_kind: pick = tricks[(tricks.find(pick) + 1) % tricks.size()]
		request_kind = pick
		request_until = elapsed + REQUEST_SECONDS
	_update_hype()
	if life and is_instance_valid(life.outdoor_stage) and "hype" in life.outdoor_stage: life.outdoor_stage.hype = cheer / 100.0
	if elapsed >= DURATION:
		finished = true
		if life: life.finish_story_parade(10 if points >= target else mini(9, int(10.0 * points / maxf(1.0, target))))

# ---- effects -------------------------------------------------------------------------------------------------------
func _say(text: String, sub: String, c: Color):
	big_text = text; big_sub = sub; big_color = c; big_born = elapsed

func _floater(text: String, c: Color):
	fl_text[fl_next] = text; fl_color[fl_next] = c; fl_born[fl_next] = elapsed; fl_x[fl_next] = rng.randf_range(-.08, .08)
	fl_next = (fl_next + 1) % FLOATERS

func _sparkle(at: Vector2, count: int, index: int):
	for i in count:
		var ang := TAU * i / count + rng.randf() * .4
		_particle(at, Vector2(cos(ang), sin(ang) * .7) * rng.randf_range(140.0, 260.0) * dp, -1 - index)

func _confetti(count: int):
	for i in count:  # from both lower corners, arcing up over the street
		var left := i % 2 == 0
		var at := Vector2((0.04 if left else 0.96) * size.x, size.y * .78)
		_particle(at, Vector2((1 if left else -1) * rng.randf_range(120.0, 340.0), -rng.randf_range(380.0, 620.0)) * dp, rng.randi_range(0, CONFETTI.size() - 1))

func _particle(at: Vector2, vel: Vector2, col: int):
	pt_pos[pt_next] = at; pt_vel[pt_next] = vel; pt_born[pt_next] = elapsed; pt_col[pt_next] = col
	pt_next = (pt_next + 1) % PARTICLES

# ---- drawing --------------------------------------------------------------------------------------------------------
func _draw():
	if not life: return
	var view := size
	var heading := get_theme_font("font", "Heading")
	var t := elapsed
	# soft vignette top and bottom so the HUD reads over the bright street
	draw_polygon(PackedVector2Array([Vector2(0, 0), Vector2(view.x, 0), Vector2(view.x, 150 * dp), Vector2(0, 150 * dp)]), PackedColorArray([Color(INK, .55), Color(INK, .55), Color(INK, 0), Color(INK, 0)]))
	draw_polygon(PackedVector2Array([Vector2(0, view.y - 150 * dp), Vector2(view.x, view.y - 150 * dp), Vector2(view.x, view.y), Vector2(0, view.y)]), PackedColorArray([Color(INK, 0), Color(INK, 0), Color(INK, .6), Color(INK, .6)]))
	if hype_level == 3:  # a warm festive glow at the edges while the crowd roars
		var a := .07 + .04 * sin(t * 6.0)
		draw_rect(Rect2(0, 0, 18 * dp, view.y), Color(HOLLY, a)); draw_rect(Rect2(view.x - 18 * dp, 0, 18 * dp, view.y), Color(HOLLY, a))
	_draw_plate(heading, t)
	_draw_meter(heading, t)
	_draw_request(heading, t)
	# particles
	for i in PARTICLES:
		var age := t - pt_born[i]
		var c: int = pt_col[i]
		var life_s := 2.2 if c >= 0 else .9
		if age < 0.0 or age > life_s: continue
		var fade := clampf((life_s - age) / .6, 0.0, 1.0)
		if c < 0:  # trick sparkle in the trick's colour
			var p := pt_pos[i] + pt_vel[i] * age * (1.0 - age * .5)
			var col: Color = colors[-c - 1]
			draw_circle(p, (4.5 - 3.0 * age) * dp, Color(col.lightened(.4), fade))
		else:  # a sheet of paper: shoots up, then flutters down swaying, turning and flipping
			var up := minf(age, .45)
			var p := pt_pos[i] + pt_vel[i] * up + Vector2(sin(age * 3.0 + i) * 26.0 * dp, maxf(0.0, age - .45) * 120.0 * dp)
			var flip := absf(cos(age * 5.0 + i * .7))
			draw_set_transform(p, age * 2.5 + i, Vector2(1.0, maxf(flip, .15)))
			draw_rect(Rect2(Vector2(-12, -7) * dp, Vector2(24, 14) * dp), Color(CONFETTI[c], fade))
			draw_rect(Rect2(Vector2(-12, -7) * dp, Vector2(24, 4) * dp), Color(1, 1, 1, .25 * fade))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	# the big call-out
	var age_b := t - big_born
	if age_b < 1.5 and big_text != "":
		var pop := 1.0 + .35 * maxf(0.0, 1.0 - age_b / .18)  # pops in, settles
		var alpha := clampf((1.5 - age_b) / .45, 0.0, 1.0)
		var fs := int(40 * dp * pop)
		var y := _callout_y() - 8.0 * dp * age_b
		draw_string_outline(heading, Vector2(0, y), big_text, HORIZONTAL_ALIGNMENT_CENTER, view.x, fs, int(10 * dp), Color(INK, .85 * alpha))
		draw_string(heading, Vector2(0, y), big_text, HORIZONTAL_ALIGNMENT_CENTER, view.x, fs, Color(big_color.lightened(.15), alpha))
		if big_sub != "":
			draw_string_outline(heading, Vector2(0, y + 34 * dp), big_sub, HORIZONTAL_ALIGNMENT_CENTER, view.x, int(20 * dp), int(6 * dp), Color(INK, .8 * alpha))
			draw_string(heading, Vector2(0, y + 34 * dp), big_sub, HORIZONTAL_ALIGNMENT_CENTER, view.x, int(20 * dp), Color(CREAM, alpha))
	for n in FLOATERS:  # bonus chips under the score plate, newest on top
		var i := posmod(fl_next - 1 - n, FLOATERS)
		var age := t - fl_born[i]
		if age < 0.0 or age > 2.4 or fl_text[i] == "": continue
		var a := clampf((2.4 - age) / .5, 0.0, 1.0) * clampf(age / .12, 0.0, 1.0)
		var fs := int(15 * dp)
		var w := heading.get_string_size(fl_text[i], HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x + 24 * dp
		var top := _plate_rect().end.y + (8.0 + 30.0 * n) * dp
		var r := Rect2(Vector2(14 * dp - (1.0 - minf(1.0, age / .15)) * 30 * dp, top), Vector2(w, 24 * dp))
		_sb_chip.bg_color = Color(INK, .8 * a); _sb_chip.border_color = Color(fl_color[i], .9 * a)
		draw_style_box(_sb_chip, r)
		draw_string(heading, r.position + Vector2(12 * dp, 17 * dp), fl_text[i], HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(fl_color[i].lightened(.2), a))
	if badges: badges.queue_redraw()

func _draw_badges():  # trick shape badges on the buttons (shape + colour, readable without colour)
	var t := elapsed
	for i in trick_buttons.size():
		var b := trick_buttons[i]
		var flash := clampf(1.0 - (t - big_born) / .3, 0.0, 1.0) if last_kind == tricks[i] else 0.0
		var cp := b.position + Vector2(22 * dp, b.size.y * .5)
		_shape(cp, 9.0 * dp * (1.0 + .3 * flash), colors[i], shapes[i], badges)
		if tricks[i] == request_kind: badges.draw_rect(Rect2(b.position - Vector2(4, 4) * dp, b.size + Vector2(8, 8) * dp), Color(GOLD, .5 + .4 * sin(t * 8.0)), false, 3.0 * dp)

# HUD rows: wide screens put the score plate left and the cheer meter centred on one row; narrower screens (phone
# landscape) drop the meter under the plate; portrait phones stack plate (full width, under Leave), meter, request.
func _narrow() -> bool:
	return size.x < 700 * dp

func _meter_top() -> float:
	if size.x >= 900 * dp: return 14 * dp
	return (162 if _narrow() else 112) * dp

func _callout_y() -> float:  # the big trick call-out sits under the request bubble
	return maxf(size.y * .36, _meter_top() + 54 * dp + 40 * dp + 56 * dp)

func _plate_rect() -> Rect2:
	return Rect2(Vector2(14 * dp, (62 if _narrow() else 10) * dp), Vector2(size.x - 28 * dp if _narrow() else minf(size.x * .4, 300 * dp), 92 * dp))

func _draw_plate(heading: Font, t: float):
	var plate := _plate_rect()
	var sb := _sb_plate
	sb.bg_color = Color(INK, .74)
	sb.border_color = Color(GOLD, .8)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(int(16 * dp))
	sb.shadow_color = Color(HOLLY, .2)
	sb.shadow_size = int(10 * dp)
	draw_style_box(sb, plate)
	var x := plate.position.x + 14 * dp
	draw_string(heading, Vector2(x, plate.position.y + 22 * dp), "SANTA'S TRICK PARADE", HORIZONTAL_ALIGNMENT_LEFT, plate.size.x - 28 * dp, int(13 * dp), Color(GOLD, .95))
	draw_string(heading, Vector2(x, plate.position.y + 52 * dp), _thousands(points), HORIZONTAL_ALIGNMENT_LEFT, plate.size.x * .6, int(30 * dp), CREAM)
	# multiplier badge on the plate's right
	var bc := Vector2(plate.end.x - 34 * dp, plate.position.y + 40 * dp)
	var heat := clampf((mult - 1.0) / 3.0, 0.0, 1.0)
	draw_circle(bc, 25 * dp * (1.0 + .06 * sin(t * 7.0) * heat), Color(HOLLY.lerp(GOLD, 1.0 - heat), .25 + .55 * heat))
	draw_arc(bc, 25 * dp, 0, TAU, 32, Color(GOLD, .9), 2.0 * dp, true)
	draw_string(heading, bc + Vector2(-40 * dp, 7 * dp), "x" + _mult_text(), HORIZONTAL_ALIGNMENT_CENTER, 80 * dp, int((19 if mult * 4.0 == floorf(mult * 2.0) * 2.0 else 16) * dp), CREAM)
	if chain >= 2: draw_string(heading, bc + Vector2(-60 * dp, 40 * dp), "chain %d" % chain, HORIZONTAL_ALIGNMENT_CENTER, 120 * dp, int(12 * dp), Color(CREAM, .85))
	# goal bar
	var bar := Rect2(Vector2(x, plate.position.y + 64 * dp), Vector2(plate.size.x - 92 * dp, 8 * dp))
	draw_rect(bar, Color(1, 1, 1, .12))
	var k := clampf(float(points) / maxf(1.0, target), 0.0, 1.0)
	draw_rect(Rect2(bar.position, Vector2(bar.size.x * k, bar.size.y)), PINE if goal_reached else GOLD)
	draw_string(heading, Vector2(x, plate.position.y + 86 * dp), ("Goal reached! Keep the show going" if goal_reached else "Goal " + _thousands(target)), HORIZONTAL_ALIGNMENT_LEFT, plate.size.x - 28 * dp, int(12 * dp), Color(CREAM, .8))

func _draw_meter(heading: Font, t: float):
	var w := minf(size.x * .34, 380 * dp)
	if size.x < 900 * dp: w = minf(size.x - 40 * dp, 380 * dp)
	var top := _meter_top()
	var r := Rect2(Vector2((size.x - w) * .5, top + 22 * dp), Vector2(w, 16 * dp))
	var label: String = "Crowd · " + HYPE_NAMES[hype_level]
	var lc := HOLLY.lightened(.3) if hype_level == 3 else CREAM
	draw_string_outline(heading, Vector2(r.position.x, top + 15 * dp), label, HORIZONTAL_ALIGNMENT_CENTER, w, int(16 * dp), int(5 * dp), Color(INK, .8))
	draw_string(heading, Vector2(r.position.x, top + 15 * dp), label, HORIZONTAL_ALIGNMENT_CENTER, w, int(16 * dp), lc)
	var sb := _sb_meter
	sb.bg_color = Color(INK, .7); sb.set_corner_radius_all(int(8 * dp)); sb.border_color = Color(GOLD, .6); sb.set_border_width_all(1)
	draw_style_box(sb, r.grow(3 * dp))
	var k := cheer / 100.0
	var fill := Rect2(r.position, Vector2(r.size.x * k, r.size.y))
	draw_polygon(PackedVector2Array([fill.position, Vector2(fill.end.x, fill.position.y), fill.end, Vector2(fill.position.x, fill.end.y)]),
		PackedColorArray([PINE, PINE.lerp(HOLLY, k), PINE.lerp(HOLLY, k), PINE]))
	draw_rect(Rect2(fill.position, Vector2(fill.size.x, fill.size.y * .4)), Color(1, 1, 1, .18))
	for i in range(1, 4):  # hype-level notches
		var nx: float = r.position.x + r.size.x * HYPE_AT[i] / 100.0
		draw_line(Vector2(nx, r.position.y - 2 * dp), Vector2(nx, r.end.y + 2 * dp), Color(CREAM, .7 if hype_level >= i else .3), 2.0 * dp)
	if hype_level == 3: draw_style_box(_glow_box(t), r.grow(4 * dp))
	# Santa's progress down Main Street, a thin line under the meter
	var py := r.end.y + 12 * dp
	draw_line(Vector2(r.position.x, py), Vector2(r.end.x, py), Color(CREAM, .25), 2.0 * dp)
	var sx := r.position.x + r.size.x * clampf(elapsed / DURATION, 0.0, 1.0)
	draw_circle(Vector2(sx, py), 5 * dp, HOLLY)
	draw_circle(Vector2(sx, py - 1.5 * dp), 2 * dp, CREAM)

func _glow_box(t: float) -> StyleBoxFlat:
	var g := _sb_glow
	g.draw_center = false; g.set_corner_radius_all(int(10 * dp)); g.set_border_width_all(int(2 * dp))
	g.border_color = Color(GOLD, .5 + .4 * sin(t * 7.0)); g.shadow_color = Color(HOLLY, .35); g.shadow_size = int(10 * dp)
	return g

func _draw_request(heading: Font, t: float):
	if request_kind == "": return
	var i := tricks.find(request_kind)
	var left := request_until - elapsed
	var top := _meter_top() + 54 * dp
	var text: String = "Crowd wants: " + SHOUTS[request_kind]
	var hint: String = "" if device_style == "touch" else "  (" + (pad_labels[i] if device_style == "pad" else key_labels[i]) + ")"
	var fs := int(20 * dp)
	var w := heading.get_string_size(text + hint, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x + 60 * dp
	var pop := 1.0 + .12 * maxf(0.0, 1.0 - (REQUEST_SECONDS - left) / .25)
	var r := Rect2(Vector2((size.x - w * pop) * .5, top), Vector2(w * pop, 40 * dp))
	var sb := _sb_request
	sb.bg_color = Color(CREAM, .94); sb.set_corner_radius_all(int(20 * dp)); sb.border_color = colors[i]; sb.set_border_width_all(int(3 * dp))
	sb.shadow_color = Color(colors[i], .35); sb.shadow_size = int(8 * dp)
	draw_style_box(sb, r)
	draw_colored_polygon(PackedVector2Array([Vector2(r.position.x + r.size.x * .5 - 9 * dp, r.end.y), Vector2(r.position.x + r.size.x * .5 + 9 * dp, r.end.y), Vector2(r.position.x + r.size.x * .5, r.end.y + 10 * dp)]), Color(CREAM, .94))
	_shape(r.position + Vector2(24 * dp, 20 * dp), 8 * dp, colors[i], shapes[i])
	draw_string(heading, r.position + Vector2(40 * dp, 27 * dp), text + hint, HORIZONTAL_ALIGNMENT_LEFT, r.size.x - 48 * dp, fs, INK)
	var k := clampf(left / REQUEST_SECONDS, 0.0, 1.0)  # the request fades as its time runs out
	draw_rect(Rect2(Vector2(r.position.x + 20 * dp, r.end.y - 6 * dp), Vector2((r.size.x - 40 * dp) * k, 3 * dp)), Color(colors[i].darkened(.2), .9))

func _shape(p: Vector2, r: float, c: Color, shape: String, ci: CanvasItem = self):
	match shape:
		"circle": ci.draw_circle(p, r, c)
		"square": ci.draw_rect(Rect2(p - Vector2(r, r) * .85, Vector2(r, r) * 1.7), c)
		"triangle": ci.draw_colored_polygon(PackedVector2Array([p + Vector2(0, -r * 1.1), p + Vector2(r * 1.05, r * .75), p + Vector2(-r * 1.05, r * .75)]), c)
		_: ci.draw_colored_polygon(PackedVector2Array([p + Vector2(0, -r * 1.15), p + Vector2(r * 1.15, 0), p + Vector2(0, r * 1.15), p + Vector2(-r * 1.15, 0)]), c)

static func _thousands(v: int) -> String:
	var s := str(v)
	var out := ""
	while s.length() > 3:
		out = "," + s.substr(s.length() - 3) + out
		s = s.substr(0, s.length() - 3)
	return s + out
