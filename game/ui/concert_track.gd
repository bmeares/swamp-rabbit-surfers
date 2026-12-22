extends PanelContainer
# Steve's concert: a warm stage-light highway in perspective over the live TD Stage view: soft glowing notes, hit
# sparkles, a combo glow, crowd silhouettes, string lights and the stage's canopy ribs. A song-synchronised chart, one note
# at a time. b39 RHYTHM: the lane count follows the story difficulty (DIFF.lanes: Easy 2 = the 2.17 chart unchanged,
# Medium 3, Hard 4). Every lane has its own colour AND note shape (circle, square, triangle, diamond) so it reads without
# colour, and its own key / face button / D-pad direction / touch button.
var life: Node
var dp := 1.0
var row: HBoxContainer
var back: Button
var notes: Array = []
var judged := {}
var combo := 0
var best_combo := 0
var points := 0
var feedback := ""
var feedback_until := 0.0
var next_miss := 0
var held := {}
var energy := 0
var encore_until := 0.0
var phrase := 0
var phrase_hits := 0
var encore: Button
var lane_buttons: Array[Button] = []
var sparks: Array = []
var lane_flash: Array = [0.0, 0.0]
var lanes := 2
var colors: Array = COLORS
var color_names: Array = COLOR_NAMES
var pad_labels: Array = PAD_LABELS
var key_labels: Array = KEY_LABELS
var shapes: Array = ["circle", "diamond"]
var pass_ratio := PASS_RATIO
var crowd: Array = []
var prelude: RefCounted               # every button once, and Steve's "1, 2, 3, 4" (ui/concert_prelude.gd)
var song := "res://assets/v3/audio/greenville.ogg"
var song_s := 214.601
var over: Array = []                  # the title and the notes she hit, once the song has ended and the lawn claps
const HINT_NOTES := 5                 # how it is played stays on the picture until so many notes are hit
const COLORS = [Color("ffb347"),Color("7cc8ff")]  # amber and sky: warm and cool stage gels, also told apart by note shape
const COLOR_NAMES = ["Amber","Sky"]
const PAD_LABELS = ["A","X"]
const PAD_BUTTONS = [JOY_BUTTON_A,JOY_BUTTON_X]
const PAD_ALIASES = [JOY_BUTTON_B,JOY_BUTTON_Y]  # B / Y score too (never exit)
const KEY_LABELS = ["D","J"]
# b39: lane sets per lane count (2 is the 2.17 set above). Left to right; pads read around the face-button diamond
# (X left, A bottom, B right, Y top) and the D-pad mirrors it, keys sit under the home-row fingers. Colours are
# luminance-separated warm/cool gels and every lane also has its own note shape.
const MINT := Color("6fe3b4")
const ROSE := Color("f59ad6")
const LANE_SETS := {
	3: {"colors": [Color("ffb347"), MINT, Color("7cc8ff")], "names": ["Amber", "Mint", "Sky"], "shapes": ["circle", "square", "diamond"],
		"pad": ["X", "A", "B"], "buttons": [JOY_BUTTON_X, JOY_BUTTON_A, JOY_BUTTON_B], "aliases": [-1, JOY_BUTTON_Y, -1],
		"dpad": [JOY_BUTTON_DPAD_LEFT, JOY_BUTTON_DPAD_DOWN, JOY_BUTTON_DPAD_RIGHT], "keys": ["D", "F", "J"]},
	4: {"colors": [Color("ffb347"), MINT, ROSE, Color("7cc8ff")], "names": ["Amber", "Mint", "Rose", "Sky"], "shapes": ["circle", "square", "triangle", "diamond"],
		"pad": ["X", "A", "B", "Y"], "buttons": [JOY_BUTTON_X, JOY_BUTTON_A, JOY_BUTTON_B, JOY_BUTTON_Y], "aliases": [-1, -1, -1, -1],
		"dpad": [JOY_BUTTON_DPAD_LEFT, JOY_BUTTON_DPAD_DOWN, JOY_BUTTON_DPAD_UP, JOY_BUTTON_DPAD_RIGHT], "keys": ["D", "F", "J", "K"]},
}
# Melodic contours for the 3- and 4-lane charts: one 8-note figure per 16-beat phrase of the song, cycling, so each
# phrase has its own shape (runs, mirrored runs, call-and-answer pairs) instead of a random scatter.
const CONTOURS := {
	3: [[0,1,2,1, 0,2,1,2], [2,1,0,1, 2,0,1,0], [0,0,2,2, 1,1,0,2], [1,0,1,2, 1,2,1,0]],
	4: [[0,1,2,3, 2,1,0,1], [3,2,1,0, 1,2,3,2], [0,2,1,3, 0,2,1,3], [1,1,2,2, 0,3,1,2], [3,3,0,0, 2,1,2,1]],
}
const APPROACH_SECONDS := 5.0
var approach_seconds := APPROACH_SECONDS
const HIT_WINDOW := .34
const PERFECT_WINDOW := .14
const HOLD_GRACE := .22
const MIN_NOTE_GAP := 1.2
const PASS_RATIO := .4  # Easy; the live goal is pass_ratio (DIFF.concert_pass_ratio: .40 / .42 / .45)
const DIFF_PATH := "res://content/difficulty.gd"
const BEAT := 60.0 / 89.1             # the charts are laid out with this one
const SONG_BEAT := 60.0 / 90.0        # what the recording really plays, and its first beat (s): the lines on the road
const FIRST_BEAT := .39
const PERSPECTIVE := 2.4
const INK := Color("120a05")
const CREAM := Color("fff1d2")
const GLOW := Color("ffc872")
var device_style := ""

# A source-chart lane lands on the left (0, 1) or right (2, 3) of the two-lane highway.
static func slot_of(lane: int) -> int:
	return 0 if lane < 2 else 1

# The lane a chart note is drawn in: b39 charts carry "slot"; the Easy (2.17) chart keeps its source lanes.
static func slot_for(note: Dictionary) -> int:
	return int(note["slot"]) if note.has("slot") else slot_of(int(note.lane))

static func lane_count(main) -> int:
	if main == null or not ResourceLoader.exists(DIFF_PATH): return 3
	return clampi(int(load(DIFF_PATH).lanes(main)), 2, 4)

static func goal_ratio(main) -> float:
	if main == null or not ResourceLoader.exists(DIFF_PATH): return PASS_RATIO
	return float(load(DIFF_PATH).concert_pass_ratio(main))

# b39: the chart for 2, 3 or 4 lanes. 2 is exactly gentle_chart (2.17). 3 keeps the same song-synced notes (one every
# two beats) spread over three lanes; 4 adds a passing note between them in the second half of every 16-beat phrase
# (the song's busier bars), still from the authored timestamps and never closer than ~0.6 s. Lanes follow CONTOURS.
static func chart_for(source: Array, count: int, hard := false) -> Array:
	var base := gentle_chart(source)
	if count <= 2: return base
	var times: Array = []
	for n in base: times.append(float(n.t))
	if count >= 4 and not hard:
		var phrase_len := BEAT * 16.0
		var t0 := float(base[0].t)
		var extra: Array = []
		for i in base.size() - 1:
			var a := float(base[i].t)
			var b := float(base[i + 1].t)
			if base[i].has("hold") or fmod(a - t0, phrase_len) < phrase_len * .5: continue
			var best := -1.0
			for s in source:  # the authored note closest to the middle of the gap
				var st := float(s.t)
				if st <= a + .6 or st >= b - .6: continue
				if best < 0 or absf(st - (a + b) * .5) < absf(best - (a + b) * .5): best = st
			if best > 0: extra.append(best)
		times.append_array(extra)
		times.sort()
	if hard:
		# Use every authored musical onset at least half a beat apart; never speed up the recording.
		times.clear()
		for onset in source:
			var t := float(onset.t)
			if times.is_empty() or t - float(times.back()) >= BEAT * .47: times.append(t)
	var chart: Array = []
	var phrase := -1
	var j := 0
	var t_start := float(times[0])
	for t in times:
		var p := int((float(t) - t_start) / (BEAT * 16.0))
		if p != phrase:
			phrase = p
			j = 0
		var figure: Array = CONTOURS[count][p % CONTOURS[count].size()]
		var slot := int(figure[j % figure.size()])
		j += 1
		chart.append({"t": float(t), "lane": slot, "slot": slot})
	for i in range(7, chart.size() - 1, 8):
		var room := float(chart[i + 1].t) - float(chart[i].t) - .4
		if room >= .5: chart[i]["hold"] = minf(1.0, room)
	return chart

# Easy plays one verse and two choruses to the song's real ending (tools/audio/build_concert_sounds.py makes the cut): the
# notes of what is left out go, the later ones move up.
static func short_notes(source: Array, cut: Dictionary) -> Array:
	var kept: Array = []
	for note in source:
		var t := float(note.t)
		if t >= float(cut.out) and t < float(cut["in"]): continue
		var one: Dictionary = note.duplicate()
		if t >= float(cut["in"]): one.t = t - float(cut["in"]) + float(cut.out)
		kept.append(one)
	return kept

static func gentle_chart(source: Array) -> Array:
	var chart: Array = []
	for source_note in source:
		if not chart.is_empty() and float(source_note.t)-float(chart.back().t)<MIN_NOTE_GAP: continue
		chart.append({"t":float(source_note.t),"lane":int(source_note.lane)})
	# Occasional short holds retain variety, with time to release before any next note.
	for i in range(7,chart.size()-1,8):
		chart[i]["hold"] = minf(1.0,float(chart[i+1].t)-float(chart[i].t)-.4)
	return chart

func input_style() -> String:
	return "touch" if preload("res://ui/touch_controls.gd").wanted() else "pad" if preload("res://ui/input_prompts.gd").pad() else "keys"

# b36: LB is also "map" (and yaw_left / photo_zoom_out); main.gd polls those actions, so a pad's LB here (the encore)
# would open the map over the song. main.gd skips its map toggle while any "shoulder_capture" node says so.
func is_capturing_shoulder_input() -> bool:
	return is_inside_tree() and visible

static func shoulder_label() -> String:  # the game's pad prompts are Xbox-style everywhere (input_prompts.gd): LB on the Deck too
	return "LB"

func _ready():
	name = "ConcertTrack"
	add_to_group("shoulder_capture")
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var empty := StyleBoxEmpty.new()
	add_theme_stylebox_override("panel",empty)
	set_lanes(lane_count(life.main if life else null))
	pass_ratio = goal_ratio(life.main if life else null)
	approach_seconds = 3.2 if life != null and load(DIFF_PATH).level(life.main) == 2 else APPROACH_SECONDS
	var rng := RandomNumberGenerator.new()
	rng.seed = 1964
	for i in 34:  # a small, seeded crowd: x across the width, size, bob phase, raised arms
		crowd.append({"x": (i + rng.randf_range(.1, .9)) / 34.0, "s": rng.randf_range(.8, 1.25), "p": rng.randf() * TAU, "arms": rng.randf() < .28, "row": i % 2})
	var canvas := Control.new()
	canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(canvas)
	row = HBoxContainer.new()
	row.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	row.offset_left = 16
	row.offset_right = -16
	row.offset_top = -60
	row.offset_bottom = -8
	row.add_theme_constant_override("separation", 14)
	canvas.add_child(row)
	_build_lane_buttons()
	back = Button.new()
	back.text = "Exit · Start / Esc"
	back.focus_mode = Control.FOCUS_NONE
	back.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	back.position = Vector2(-176,12)
	back.size = Vector2(160,44)
	back.pressed.connect(func(): life.end_story_concert(); life.close_panel())
	canvas.add_child(back)
	encore = Button.new()
	encore.text="Encore · Space / "+shoulder_label()
	encore.focus_mode=Control.FOCUS_NONE
	encore.pressed.connect(boost)
	canvas.add_child(encore)
	get_viewport().size_changed.connect(layout)
	layout()
	prelude = preload("res://ui/concert_prelude.gd").new(self)

# b39: picks the lane set and builds the chart for 2, 3 or 4 lanes (also used by tools/check_b39_rhythm.gd).
func set_lanes(count: int):
	lanes = clampi(count, 2, 4)
	if lanes == 2:
		colors = COLORS; color_names = COLOR_NAMES; pad_labels = PAD_LABELS; key_labels = KEY_LABELS; shapes = ["circle", "diamond"]
	else:
		var ls: Dictionary = LANE_SETS[lanes]
		colors = ls.colors; color_names = ls.names; pad_labels = ls.pad; key_labels = ls.keys; shapes = ls.shapes
	colors = preload("res://ui/a11y_prefs.gd").lane_colors(colors)  # b40 UX: the colour-blind-safe set when chosen
	lane_flash.resize(lanes)
	lane_flash.fill(0.0)
	var chart: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/concert_chart.json"))
	var level: int = load(DIFF_PATH).level(life.main) if life != null else 1
	var source: Array = chart.notes
	if level == 0:
		source = short_notes(source, chart.short)
		song = chart.short.audio
		song_s = float(chart.short.duration)
	notes = chart_for(source, lanes, level == 2)
	judged.clear(); held.clear(); next_miss = 0
	if row: _build_lane_buttons()

func _build_lane_buttons():
	for b in lane_buttons: b.queue_free()
	lane_buttons.clear()
	for slot in lanes:
		var b := Button.new()
		b.text = pad_labels[slot]+" · "+color_names[slot]
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.focus_mode = Control.FOCUS_NONE
		b.button_down.connect(strike.bind(slot))
		b.button_up.connect(release_lane.bind(slot))
		_style_lane_button(b, slot)
		row.add_child(b)
		lane_buttons.append(b)

# Keyboard: D/F | J/K and the arrows on two lanes (2.17); D F J (K = J) on three; D F J K on four. Arrows run
# Left, Down, (Up,) Right across the lanes.
func key_slot(e: InputEventKey) -> int:
	return key_slot_for(lanes, e)

static func key_slot_for(lanes: int, e: InputEventKey) -> int:
	var pk: int = e.physical_keycode
	var kc: int = e.keycode
	if lanes == 2:
		if pk in [KEY_D,KEY_F] or kc in [KEY_LEFT,KEY_DOWN]: return 0
		if pk in [KEY_J,KEY_K] or kc in [KEY_RIGHT,KEY_UP]: return 1
		return -1
	if pk == KEY_D or kc == KEY_LEFT: return 0
	if pk == KEY_F or kc == KEY_DOWN: return 1
	if lanes == 3:
		if kc == KEY_UP: return 1
		if pk in [KEY_J, KEY_K] or kc == KEY_RIGHT: return 2
		return -1
	if pk == KEY_J or kc == KEY_UP: return 2
	if pk == KEY_K or kc == KEY_RIGHT: return 3
	return -1

# Pad: A X (B Y also score) on two lanes, plus D-pad left/right; X A B (Y = A) on three; X A B Y on four; the D-pad
# mirrors the face buttons on 3/4.
func pad_slot(button: int) -> int:
	return pad_slot_for(lanes, button)

static func pad_slot_for(lanes: int, button: int) -> int:
	if lanes == 2:
		var s: int = PAD_BUTTONS.find(button)
		if s < 0: s = PAD_ALIASES.find(button)
		if s < 0: s = [JOY_BUTTON_DPAD_LEFT, JOY_BUTTON_DPAD_RIGHT].find(button)
		return s
	var ls: Dictionary = LANE_SETS[lanes]
	var slot: int = ls.buttons.find(button)
	if slot < 0 and button >= 0: slot = ls.aliases.find(button)
	if slot < 0: slot = ls.dpad.find(button)
	if slot < 0 and lanes == 3 and button == JOY_BUTTON_DPAD_UP: slot = 1
	return slot

func _style_lane_button(b: Button, slot: int):
	var c: Color = colors[slot]
	for state in ["normal", "hover", "pressed", "focus", "disabled"]:
		var st := StyleBoxFlat.new()
		st.bg_color = Color(c, .30 if state == "pressed" else .14)
		st.border_color = Color(c, .95 if state == "pressed" else .6)
		st.set_border_width_all(2)
		st.set_corner_radius_all(16)
		st.shadow_color = Color(c, .35 if state == "pressed" else .12)
		st.shadow_size = 12 if state == "pressed" else 5
		b.add_theme_stylebox_override(state, st)

# The song's clock; it comes from below zero while Steve counts.
func clock() -> float:
	return life.concert_time - (prelude.lead() if prelude else 0.0)
func strike(slot: int):
	if held.has(slot):return
	lane_flash[slot] = Time.get_ticks_msec() / 1000.0 + .16
	if prelude and not prelude.over():
		prelude.press(slot)
		return
	if not over.is_empty(): return
	var now := clock()
	var best := -1
	var error := HIT_WINDOW
	for i in range(maxi(0,next_miss-2),notes.size()):
		if float(notes[i].t) > now+HIT_WINDOW: break
		if judged.has(i) or slot_for(notes[i]) != slot: continue
		var delta := absf(now-float(notes[i].t))
		if delta < error: best = i; error = delta
	if best < 0:
		combo = 0
		feedback = "Keep the rhythm"
	else:
		judged[best] = true
		if float(notes[best].get("hold",0))>0:
			held[slot]={"index":best,"end":float(notes[best].t)+float(notes[best].hold)}
		else: award(best)
		combo += 1
		best_combo = maxi(combo,best_combo)
		points += (100 if error < PERFECT_WINDOW else 60) * (1 + mini(3,combo/10)) * (2 if clock()<encore_until else 1)
		feedback = "Perfect!" if error < PERFECT_WINDOW else "Good!"
		sparkle(slot, error < PERFECT_WINDOW)
		if life.main.me(): life.main.me().hold_clip = "wave" if combo % 8 == 0 else "dance"
	feedback_until = now+.5
func sparkle(slot: int, perfect: bool):
	sparks.append({"slot": slot, "born": Time.get_ticks_msec() / 1000.0, "perfect": perfect})
func award(index:int):
	life.hits.append(index)
	energy=mini(100,energy+5)
	phrase_hits+=1
func release_lane(slot:int):
	if not held.has(slot):return
	if clock()>=float(held[slot].end)-HOLD_GRACE:award(held[slot].index);feedback="Sustain complete!"
	else:combo=0;feedback="Hold until the tail reaches the ring"
	held.erase(slot)
	feedback_until=clock()+1
func boost():
	if energy<100:return
	energy=0;encore_until=clock()+8;feedback="ENCORE · Double points!";feedback_until=clock()+2
func _process(_dt):
	if input_style()!=device_style: layout()
	if not life or life.concert_time < 0: return
	queue_redraw()
	if not over.is_empty(): return
	encore.visible = prelude == null or prelude.over()
	if not encore.visible:
		prelude.tick(_dt)
		_fade_sparks()
		return
	for slot in held.keys():
		if clock()>=float(held[slot].end):release_lane(slot)
	var new_phrase := int(clock()/16.0)
	if new_phrase>phrase:
		if phrase_hits>0:   # an empty one needs no comment
			feedback="Phrase complete · %d %s!" % [phrase_hits,"note" if phrase_hits==1 else "notes"];feedback_until=clock()+2
		if phrase_hits>=8:energy=mini(100,energy+15);points+=500
		phrase_hits=0;phrase=new_phrase
	encore.disabled=energy<100
	encore.text=("Encore charging %d%%" % energy) if energy<100 else "Encore ready!"+( "" if preload("res://ui/touch_controls.gd").wanted() else " · "+shoulder_label() if preload("res://ui/input_prompts.gd").pad() else " · Space")
	while next_miss < notes.size() and float(notes[next_miss].t) < clock()-HIT_WINDOW:
		if not judged.has(next_miss):
			judged[next_miss] = false
			combo = 0
		next_miss += 1
	_fade_sparks()

func _fade_sparks():
	if sparks.is_empty(): return
	var now := Time.get_ticks_msec() / 1000.0
	sparks = sparks.filter(func(sp): return now - float(sp.born) < .7)

# The last note has rung out: the road, the buttons and the meters go, and the lawn has the picture (story_concert.gd).
func finale(title: String, words: String):
	over = [title, words]
	for one: Control in [row, encore, back]: one.visible = false
	queue_redraw()

# What a lane's button is called on what she holds in her hands.
func lane_label(slot: int) -> String:
	return str(pad_labels[slot] if device_style == "pad" else key_labels[slot] if device_style == "keys" else color_names[slot])

func _hint() -> String:
	if device_style == "touch": return "Tap a lane when its note reaches the ring. Hold the long ones."
	var keys: Array = pad_labels if device_style == "pad" else key_labels
	return "Press %s or %s when a note reaches its ring. Hold the long ones." % [", ".join(keys.slice(0, -1)), keys[-1]]

func _input(e):
	preload("res://ui/input_prompts.gd").note_event(e)  # labels follow the device last used, not a plugged-in pad
	if e is InputEventKey and not e.echo:
		if e.physical_keycode==KEY_SPACE and e.pressed:boost();get_viewport().set_input_as_handled();return
		var slot: int = key_slot(e)
		if slot >= 0:
			if e.pressed:strike(slot)
			else:release_lane(slot)
			get_viewport().set_input_as_handled()
	elif e is InputEventJoypadButton:
		ControllerUI.pad_active = true
		if e.button_index==JOY_BUTTON_LEFT_SHOULDER and e.pressed:boost();get_viewport().set_input_as_handled();return
		var slot: int = pad_slot(e.button_index)
		if slot >= 0:
			if e.pressed:strike(slot)
			else:release_lane(slot)
			get_viewport().set_input_as_handled()

# --- the highway ------------------------------------------------------------------------------------------------
# Perspective: depth t (0 at the ring, 1 at the far end) shrinks the lane toward a vanishing point above the ring.
func _geom() -> Dictionary:
	var row_top := size.y - 66.0 * dp
	var g := {}
	g.hit_y = row_top - 52.0 * dp  # b39: room between the rings' glow and the lane buttons
	g.h = clampf(size.y * .52, 190.0 * dp, 470.0 * dp)
	g.cx = size.x * .5
	g.near_w = minf(size.x * .92, (560.0 + 80.0 * (lanes - 2)) * dp)  # 2 lanes: 560 (2.17)
	g.lane_w = g.near_w / lanes
	g.norm = 1.0 - 1.0 / (1.0 + PERSPECTIVE)
	return g

func _p(g: Dictionary, t: float, slot_pos: float) -> Vector2:  # slot_pos -0.5 left edge .. 0.5 right edge of the highway
	var sc := 1.0 / (1.0 + PERSPECTIVE * maxf(t, -.2))
	var u: float = (1.0 - sc) / g.norm
	return Vector2(g.cx + slot_pos * g.near_w * sc, g.hit_y - g.h * u)

func _sc(t: float) -> float:
	return 1.0 / (1.0 + PERSPECTIVE * maxf(t, -.2))

func _quad(g: Dictionary, t0: float, t1: float, x0: float, x1: float, c_near: Color, c_far: Color):
	var a := _p(g, t0, x0)
	var b := _p(g, t0, x1)
	var c := _p(g, t1, x1)
	var d := _p(g, t1, x0)
	draw_polygon(PackedVector2Array([a, b, c, d]), PackedColorArray([c_near, c_near, c_far, c_far]))

func _glow(p: Vector2, r: float, c: Color, layers := 4):
	for i in layers:
		var k := float(i + 1) / layers
		draw_circle(p, r * (1.9 - 1.3 * k), Color(c, c.a * (.10 + .30 * k * k)))

func _draw_over():
	var heading := get_theme_font("font", "Heading")
	var foot := size.y - 96.0 * dp
	draw_polygon(PackedVector2Array([Vector2(0, foot - 150 * dp), Vector2(size.x, foot - 150 * dp), size, Vector2(0, size.y)]),
		PackedColorArray([Color(INK, 0), Color(INK, 0), Color(INK, .82), Color(INK, .82)]))
	for one in [[over[0], 46.0, 0.0, CREAM], [over[1], 24.0, 42.0, Color("ffe2a4")]]:
		draw_string_outline(heading, Vector2(0, foot + one[2] * dp), one[0], HORIZONTAL_ALIGNMENT_CENTER, size.x, int(one[1] * dp), int(8 * dp), Color(INK, .9))
		draw_string(heading, Vector2(0, foot + one[2] * dp), one[0], HORIZONTAL_ALIGNMENT_CENTER, size.x, int(one[1] * dp), one[3])

func _draw():
	if not life: return
	if not over.is_empty():
		_draw_over()
		return
	var g := _geom()
	var now := Time.get_ticks_msec() / 1000.0
	var clk := maxf(clock(), 0.0)
	var beat_phase := fposmod((clock() - FIRST_BEAT) / SONG_BEAT, 1.0)
	var heat := clampf(float(combo) / 24.0, 0.0, 1.0)
	var font := get_theme_font("font", "Label")
	var heading := get_theme_font("font", "Heading")
	# warm vignette at the foot of the screen so the highway reads over any sky
	draw_polygon(PackedVector2Array([Vector2(0, size.y - g.h - 140 * dp), Vector2(size.x, size.y - g.h - 140 * dp), Vector2(size.x, size.y), Vector2(0, size.y)]),
		PackedColorArray([Color(INK, 0), Color(INK, 0), Color(INK, .78), Color(INK, .78)]))
	# the road: dark warm glass fading into the distance, a lit lane tint each side
	_quad(g, 0.0, 1.05, -.5, .5, Color(.09, .05, .03, .66), Color(.09, .05, .03, 0.0))
	var inv := 1.0 / lanes
	for slot in lanes:
		var x0 := -.5 + inv * slot
		var flash: float = maxf(clampf((lane_flash[slot] - now) / .16, 0.0, 1.0), prelude.shine(slot) if prelude else 0.0)
		var base := .10 + .30 * flash + (.12 if held.has(slot) else 0.0)
		_quad(g, 0.0, 1.05, x0 + .03 * inv, x0 + .97 * inv, Color(colors[slot], base), Color(colors[slot], 0.0))
	# beat lines sweeping toward the ring
	for i in 8:
		var t := (float(i) + 1.0 - beat_phase) * SONG_BEAT / approach_seconds
		if t < 0.0 or t > 1.0: continue
		var pa := _p(g, t, -.5)
		var pb := _p(g, t, .5)
		draw_line(pa, pb, Color(GLOW, .22 * (1.0 - t)), maxf(1.0, 2.0 * dp * _sc(t)))
	# rails and the centre divider, with string-light bulbs riding the outer rails
	for k in lanes + 1:
		var x := -.5 + inv * k
		draw_polyline(PackedVector2Array([_p(g, 0.0, x), _p(g, .5, x), _p(g, 1.05, x)]), Color(GLOW, .55 if k == 0 or k == lanes else .25), 2.0 * dp, true)
	for i in 14:
		var t := fmod((float(i) + beat_phase) / 14.0, 1.0)
		for x in [-.5, .5]:
			var bp := _p(g, t, x * 1.04)
			var bs := _sc(t)
			_glow(bp + Vector2(0, -6.0 * dp * bs), 7.0 * dp * bs, Color(GLOW, (1.0 - t) * (.6 + .4 * sin(now * 3.0 + i))), 3)
	# the TD Stage canopy: ribs fanning from the far end of the highway, a bright shell edge over the lanes
	var far := _p(g, 1.0, 0.0)
	var span: float = g.near_w * _sc(1.0) * 1.9
	for i in 7:
		var k := float(i) / 6.0 - .5
		var tip := Vector2(g.cx + k * span * 1.5, far.y - 40.0 * dp - (1.0 - absf(k) * 1.4) * 60.0 * dp)
		draw_line(Vector2(g.cx + k * span * .5, far.y + 6.0 * dp), tip, Color(CREAM, .20), 2.0 * dp, true)
	draw_arc(Vector2(g.cx, far.y + 120.0 * dp), span * 1.05, PI * 1.12, PI * 1.88, 28, Color(CREAM, .28), 3.0 * dp, true)
	draw_arc(Vector2(g.cx, far.y + 120.0 * dp), span * .82, PI * 1.16, PI * 1.84, 24, Color(GLOW, .22), 2.0 * dp, true)
	# combo glow: the ring's pool of warm light grows with the streak
	if heat > 0.0:
		var pulse := 1.0 + .08 * sin(beat_phase * TAU)
		for i in 16:
			var k := float(i) / 15.0
			draw_circle(Vector2(g.cx, g.hit_y), g.near_w * (.55 - .45 * k) * pulse * (.6 + .4 * heat), Color(GLOW, .012 * heat * (1.0 + 2.0 * k)))
	if clock() < encore_until:
		draw_rect(Rect2(Vector2.ZERO, size), Color(1.0, .75, .35, .06 + .04 * sin(now * 8.0)))
	# the rings
	for slot in lanes:
		var cp := _p(g, 0.0, _sx(slot))
		var r: float = g.lane_w * .19
		var shine: float = prelude.shine(slot) if prelude else 0.0
		var flash2: float = maxf(clampf((lane_flash[slot] - now) / .16, 0.0, 1.0), shine)
		_glow(cp, r * (1.6 + .7 * shine), Color(colors[slot], .45 + .5 * flash2), 4)
		draw_set_transform(cp, 0.0, Vector2(1.0, .58))
		draw_arc(Vector2.ZERO, r, 0.0, TAU, 40, Color(colors[slot].lightened(.35), .95), 4.0 * dp, true)
		draw_arc(Vector2.ZERO, r * .72, 0.0, TAU, 32, Color(colors[slot], .5), 2.0 * dp, true)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		var key_hint: String = pad_labels[slot] if device_style == "pad" else key_labels[slot] if device_style == "keys" else ""
		if key_hint != "":
			var px := (20.0 + 12.0 * shine) * dp
			draw_string(heading, cp + Vector2(-.25 * px * key_hint.length(), .35 * px), key_hint, HORIZONTAL_ALIGNMENT_CENTER, -1, int(px), Color(CREAM, .85 + .15 * shine))
	# notes (far to near so the near ones sit on top)
	var last := notes.size() - 1
	for i in range(mini(last, notes.size()) , maxi(0, next_miss - 3) - 1, -1):
		if i < 0 or i >= notes.size(): continue
		var delta := float(notes[i].t) - clock()
		if delta > approach_seconds: continue
		if delta < -HIT_WINDOW or judged.has(i): continue
		var slot := slot_for(notes[i])
		var t := delta / approach_seconds
		var sx := _sx(slot)
		var c: Color = colors[slot]
		var hw := .12 / lanes
		var duration := float(notes[i].get("hold", 0))
		var np := _p(g, t, sx)
		if duration > 0.0:
			var t1 := minf(1.1, t + duration / approach_seconds)
			_quad(g, maxf(t, 0.0), t1, sx - hw, sx + hw, Color(c, .75), Color(c, .12))
		_note(np, g.lane_w * .124 * _sc(t), c, slot, 1.0 - clampf(t - .75, 0.0, .25) * 3.0)
	for slot in held.keys():
		var t1 := clampf((float(held[slot].end) - clock()) / approach_seconds, 0.0, 1.1)
		var sx: float = _sx(slot)
		_quad(g, 0.0, t1, sx - .14 / lanes, sx + .14 / lanes, Color(1, 1, 1, .85), Color(colors[slot], .15))
	# hit sparkles
	for sp in sparks:
		var age := (now - float(sp.born)) / .7
		var cp := _p(g, 0.0, _sx(sp.slot))
		var c: Color = colors[sp.slot].lightened(.4)
		var rays := 14 if sp.perfect else 8
		for k in rays:
			var ang := TAU * k / rays + float(sp.born) * 3.0
			var dir := Vector2(cos(ang), sin(ang) * .7)
			var d0 := (14.0 + 60.0 * age) * dp
			draw_line(cp + dir * d0 * .55, cp + dir * d0, Color(c, (1.0 - age) * .9), (3.0 - 2.0 * age) * dp, true)
			draw_circle(cp + dir * d0 * 1.25, (3.0 - 2.0 * age) * dp, Color(CREAM, (1.0 - age) * .8))
		draw_set_transform(cp, 0.0, Vector2(1.0, .58))
		draw_arc(Vector2.ZERO, (20.0 + 70.0 * age) * dp, 0.0, TAU, 32, Color(c, (1.0 - age) * .7), 3.0 * dp, true)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	# crowd silhouettes along the foot of the screen
	for m in crowd:
		var bob := sin(clk / BEAT * TAU + float(m.p)) * 3.0 * dp * (1.0 + heat)
		var h_s: float = float(m.s) * dp
		var base_y := size.y - (6.0 + 14.0 * float(m.row)) * dp + bob
		var px := 8.0 + float(m.x) * (size.x - 16.0)
		var col := Color(.04, .02, .012, .92 if m.row == 0 else .8)
		var head_c := Vector2(px, base_y - 34.0 * h_s)
		if m.arms:
			var wave := sin(clk / BEAT * TAU * .5 + float(m.p)) * 5.0 * dp
			draw_line(head_c + Vector2(-9, 22) * h_s, head_c + Vector2(-15 * h_s - wave, -14 * h_s), col, 5.0 * h_s * dp, true)
			draw_line(head_c + Vector2(9, 22) * h_s, head_c + Vector2(15 * h_s + wave, -14 * h_s), col, 5.0 * h_s * dp, true)
		draw_circle(head_c, 9.0 * h_s * dp, col)
		draw_set_transform(Vector2(px, base_y - 8.0 * h_s * dp), 0.0, Vector2(1.5, 1.0))
		draw_circle(Vector2.ZERO, 17.0 * h_s * dp, col)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		draw_arc(head_c, 9.0 * h_s * dp, PI * 1.15, PI * 1.85, 8, Color(GLOW, .35 * float(m.s) * .6), 1.5 * dp, true)
	# score plate, top left: a small canopy-shaped card
	var plate := Rect2(Vector2(14.0 * dp, 10.0 * dp), Vector2(minf(size.x * .62, 330.0 * dp), 50.0 * dp))
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(INK, .72)
	sb.border_color = Color(GLOW, .8)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(int(14 * dp))
	sb.corner_radius_top_left = int(26 * dp)
	sb.corner_radius_top_right = int(26 * dp)
	sb.shadow_color = Color(GLOW, .18)
	sb.shadow_size = int(10 * dp)
	draw_style_box(sb, plate)
	draw_string(heading, plate.position + Vector2(16.0 * dp, 21.0 * dp), "STEVE LIVE", HORIZONTAL_ALIGNMENT_LEFT, plate.size.x * .5, int(15 * dp), Color(GLOW, .95))
	draw_string(heading, plate.position + Vector2(16.0 * dp, 42.0 * dp), "%d" % points, HORIZONTAL_ALIGNMENT_LEFT, plate.size.x * .5, int(22 * dp), CREAM)
	var cstr := "%dx" % combo
	draw_string(heading, plate.position + Vector2(plate.size.x - 16.0 * dp - 90.0 * dp, 38.0 * dp), cstr, HORIZONTAL_ALIGNMENT_RIGHT, 90.0 * dp, int((22 + 6 * heat) * dp), Color(CREAM).lerp(GLOW, heat))
	# the encore meter under the plate
	var meter := Rect2(Vector2(plate.position.x + 6.0 * dp, plate.end.y + 6.0 * dp), Vector2(plate.size.x - 12.0 * dp, 7.0 * dp))
	draw_rect(meter, Color(INK, .7))
	draw_rect(Rect2(meter.position, Vector2(meter.size.x * energy / 100.0, meter.size.y)), Color(GLOW, .9 if energy < 100 else .7 + .3 * sin(now * 8.0)))
	# the line of feedback above the ring, and how it is played until that is clear
	var begun: bool = prelude == null or prelude.over()
	var big := not begun or clock() < feedback_until
	var line: String = feedback if big else "%d / %d notes · Goal %d" % [life.hits.size(), notes.size(), ceili(notes.size() * pass_ratio)]
	if not begun: line = prelude.line()
	var ty: float = g.hit_y - g.h - 26.0 * dp
	ty = maxf(ty, plate.end.y + 56.0 * dp)
	_line(heading, ty, line, int((24 if big else 17) * dp))
	if life.hits.size() < HINT_NOTES and (begun or prelude.phase == "try"): _line(heading, ty + 28.0 * dp, _hint(), int(18 * dp))
	if not begun: prelude.draw(heading, dp)

func _line(font: Font, y: float, words: String, px: int):
	draw_string_outline(font, Vector2(0, y), words, HORIZONTAL_ALIGNMENT_CENTER, size.x, px, int(6 * dp), Color(INK, .9))
	draw_string(font, Vector2(0, y), words, HORIZONTAL_ALIGNMENT_CENTER, size.x, px, Color("ffe2a4"))

func _sx(slot: int) -> float:  # lane centre across the highway (-0.5 .. 0.5); two lanes: -0.25, 0.25
	return -.5 + (slot + .5) / lanes

# One soft stage-light orb. Each lane has its own shape (amber circle, mint square, rose triangle, sky diamond), so lanes
# read without colour.
func _note(p: Vector2, r: float, c: Color, slot: int, fade: float):
	r = maxf(r, 3.0)
	_glow(p, r * 1.5, Color(c, .55 * fade), 4)
	var shape: String = shapes[slot]
	if shape == "square":
		draw_rect(Rect2(p - Vector2(r, r) * .92, Vector2(r, r) * 1.84), Color(c.lightened(.08), fade))
		draw_rect(Rect2(p - Vector2(r, r) * .55, Vector2(r, r) * 1.1), Color(c.lightened(.55), fade))
		draw_circle(p + Vector2(-r * .3, -r * .35), r * .17, Color(1, 1, 1, .85 * fade))
	elif shape == "triangle":
		draw_colored_polygon(PackedVector2Array([p + Vector2(0, -r * 1.25), p + Vector2(r * 1.15, r * .8), p + Vector2(-r * 1.15, r * .8)]), Color(c.lightened(.08), fade))
		draw_colored_polygon(PackedVector2Array([p + Vector2(0, -r * .62), p + Vector2(r * .58, r * .42), p + Vector2(-r * .58, r * .42)]), Color(c.lightened(.55), fade))
		draw_circle(p + Vector2(-r * .12, -r * .2), r * .15, Color(1, 1, 1, .85 * fade))
	elif shape == "circle":
		draw_circle(p, r, Color(c.lightened(.08), fade))
		draw_circle(p, r * .62, Color(c.lightened(.55), fade))
		draw_circle(p + Vector2(-r * .25, -r * .3), r * .2, Color(1, 1, 1, .85 * fade))
	else:
		var pts := PackedVector2Array([p + Vector2(0, -r * 1.2), p + Vector2(r * 1.2, 0), p + Vector2(0, r * 1.2), p + Vector2(-r * 1.2, 0)])
		draw_colored_polygon(pts, Color(c.lightened(.08), fade))
		var inner := PackedVector2Array([p + Vector2(0, -r * .72), p + Vector2(r * .72, 0), p + Vector2(0, r * .72), p + Vector2(-r * .72, 0)])
		draw_colored_polygon(inner, Color(c.lightened(.55), fade))
		draw_circle(p + Vector2(-r * .2, -r * .3), r * .17, Color(1, 1, 1, .85 * fade))

func layout():
	device_style = input_style()
	var touch: bool = preload("res://ui/touch_controls.gd").wanted()
	dp = preload("res://ui/touch_scroll.gd").dp(get_viewport()) if touch else 1.0
	theme = life.main.menus.touch_theme(dp)
	encore.position=Vector2(18*dp,82*dp)
	encore.size=Vector2(180,40)*dp
	row.offset_top = -58*dp
	back.set_anchors_preset(Control.PRESET_TOP_LEFT)
	back.text = "Exit" if touch else "Exit · Start" if preload("res://ui/input_prompts.gd").pad() else "Exit · Esc"
	back.size = Vector2(maxf(140*dp, back.get_combined_minimum_size().x), 44*dp)
	back.position = Vector2(size.x-back.size.x-14*dp,12)
	row.add_theme_constant_override("separation", int((14 if lanes == 2 else 10) * dp))
	for i in lanes:
		lane_buttons[i].text = color_names[i] if touch else pad_labels[i]+" · "+color_names[i] if preload("res://ui/input_prompts.gd").pad() else key_labels[i]+" · "+color_names[i]
		lane_buttons[i].add_theme_font_size_override("font_size", int((20 if lanes < 4 else 18) * dp))
		for state in ["font_color","font_hover_color","font_pressed_color","font_focus_color"]:
			lane_buttons[i].add_theme_color_override(state,colors[i].lightened(.25))
