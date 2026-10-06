extends PanelContainer
# Steve's concert: two lanes (the gentle chart only ever uses the first and third source lanes; the unused two are gone),
# drawn as a warm stage-light highway in perspective over the live TD Stage view: soft glowing notes, hit sparkles, a combo
# glow, crowd silhouettes, string lights and the stage's canopy ribs. A song-synchronised chart, one note at a time.
var life: Node
var dp := 1.0
var row: HBoxContainer
var back: Button
var notes: Array = []
var judged := {}
var combo := 0
var best_combo := 0
var points := 0
var feedback := "One note at a time · Tap rings · Hold long tails"
var feedback_until := 8.0
var next_miss := 0
var held := {}
var energy := 0
var encore_until := 0.0
var phrase := 0
var phrase_hits := 0
var encore: Button
var lane_buttons: Array[Button] = []
var sparks: Array = []
var lane_flash := [0.0, 0.0]
var crowd: Array = []
const COLORS = [Color("ffb347"),Color("7cc8ff")]  # amber and sky: warm and cool stage gels, also told apart by note shape
const COLOR_NAMES = ["Amber","Sky"]
const PAD_LABELS = ["A","X"]
const PAD_BUTTONS = [JOY_BUTTON_A,JOY_BUTTON_X]
const PAD_ALIASES = [JOY_BUTTON_B,JOY_BUTTON_Y]  # B / Y score too (never exit)
const KEY_LABELS = ["D","J"]
const APPROACH_SECONDS := 5.0
const HIT_WINDOW := .34
const PERFECT_WINDOW := .14
const HOLD_GRACE := .22
const MIN_NOTE_GAP := 1.2
const PASS_RATIO := .4
const BEAT := 60.0 / 89.1
const PERSPECTIVE := 2.4
const INK := Color("120a05")
const CREAM := Color("fff1d2")
const GLOW := Color("ffc872")
var device_style := ""

# A source-chart lane lands on the left (0, 1) or right (2, 3) of the two-lane highway.
static func slot_of(lane: int) -> int:
	return 0 if lane < 2 else 1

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
	return "touch" if preload("res://ui/touch_controls.gd").wanted() else "pad" if ControllerUI.pad_active else "keys"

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
	notes = gentle_chart(JSON.parse_string(FileAccess.get_file_as_string("res://data/concert_chart.json")).notes)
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
	for slot in 2:
		var b := Button.new()
		b.text = PAD_LABELS[slot]+" · "+COLOR_NAMES[slot]
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.focus_mode = Control.FOCUS_NONE
		b.button_down.connect(strike.bind(slot))
		b.button_up.connect(release_lane.bind(slot))
		_style_lane_button(b, slot)
		row.add_child(b)
		lane_buttons.append(b)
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

func _style_lane_button(b: Button, slot: int):
	var c: Color = COLORS[slot]
	for state in ["normal", "hover", "pressed", "focus", "disabled"]:
		var st := StyleBoxFlat.new()
		st.bg_color = Color(c, .30 if state == "pressed" else .14)
		st.border_color = Color(c, .95 if state == "pressed" else .6)
		st.set_border_width_all(2)
		st.set_corner_radius_all(16)
		st.shadow_color = Color(c, .35 if state == "pressed" else .12)
		st.shadow_size = 12 if state == "pressed" else 5
		b.add_theme_stylebox_override(state, st)

func clock() -> float:
	return life.concert_time
func strike(slot: int):
	if held.has(slot):return
	lane_flash[slot] = Time.get_ticks_msec() / 1000.0 + .16
	var now := clock()
	var best := -1
	var error := HIT_WINDOW
	for i in range(maxi(0,next_miss-2),notes.size()):
		if float(notes[i].t) > now+HIT_WINDOW: break
		if judged.has(i) or slot_of(int(notes[i].lane)) != slot: continue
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
		sparks.append({"slot": slot, "born": Time.get_ticks_msec() / 1000.0, "perfect": error < PERFECT_WINDOW})
		if life.main.me(): life.main.me().hold_clip = "wave" if combo % 8 == 0 else "dance"
	feedback_until = now+.5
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
	if not life or clock() < 0: return
	for slot in held.keys():
		if clock()>=float(held[slot].end):release_lane(slot)
	var new_phrase := int(clock()/16.0)
	if new_phrase>phrase:
		feedback="Phrase complete · %d notes!" % phrase_hits
		if phrase_hits>=8:energy=mini(100,energy+15);points+=500
		phrase_hits=0;phrase=new_phrase;feedback_until=clock()+2
	encore.disabled=energy<100
	encore.text=("Encore!" if energy>=100 else "Encore %d%%" % energy)+( "" if preload("res://ui/touch_controls.gd").wanted() else " · "+shoulder_label() if ControllerUI.pad_active else " · Space")
	while next_miss < notes.size() and float(notes[next_miss].t) < clock()-HIT_WINDOW:
		if not judged.has(next_miss):
			judged[next_miss] = false
			combo = 0
		next_miss += 1
	var now := Time.get_ticks_msec() / 1000.0
	sparks = sparks.filter(func(sp): return now - float(sp.born) < .7)
	queue_redraw()
func _input(e):
	if e is InputEventKey and not e.echo:
		if e.physical_keycode==KEY_SPACE and e.pressed:boost();get_viewport().set_input_as_handled();return
		var slot: int = -1
		if e.physical_keycode in [KEY_D,KEY_F] or e.keycode in [KEY_LEFT,KEY_DOWN]: slot = 0
		elif e.physical_keycode in [KEY_J,KEY_K] or e.keycode in [KEY_RIGHT,KEY_UP]: slot = 1
		if slot >= 0:
			if e.pressed:strike(slot)
			else:release_lane(slot)
			get_viewport().set_input_as_handled()
	elif e is InputEventJoypadButton:
		ControllerUI.pad_active = true
		if e.button_index==JOY_BUTTON_LEFT_SHOULDER and e.pressed:boost();get_viewport().set_input_as_handled();return
		var slot: int = PAD_BUTTONS.find(e.button_index)
		if slot < 0: slot = PAD_ALIASES.find(e.button_index)
		if slot >= 0:
			if e.pressed:strike(slot)
			else:release_lane(slot)
			get_viewport().set_input_as_handled()

# --- the highway ------------------------------------------------------------------------------------------------
# Perspective: depth t (0 at the ring, 1 at the far end) shrinks the lane toward a vanishing point above the ring.
func _geom() -> Dictionary:
	var row_top := size.y - 66.0 * dp
	var g := {}
	g.hit_y = row_top - 34.0 * dp
	g.h = clampf(size.y * .52, 190.0 * dp, 470.0 * dp)
	g.cx = size.x * .5
	g.near_w = minf(size.x * .92, 560.0 * dp)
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

func _draw():
	if not life: return
	var g := _geom()
	var now := Time.get_ticks_msec() / 1000.0
	var clk := maxf(clock(), 0.0)
	var beat_phase := fmod(clk / BEAT, 1.0)
	var heat := clampf(float(combo) / 24.0, 0.0, 1.0)
	var font := get_theme_font("font", "Label")
	var heading := get_theme_font("font", "Heading")
	# warm vignette at the foot of the screen so the highway reads over any sky
	draw_polygon(PackedVector2Array([Vector2(0, size.y - g.h - 140 * dp), Vector2(size.x, size.y - g.h - 140 * dp), Vector2(size.x, size.y), Vector2(0, size.y)]),
		PackedColorArray([Color(INK, 0), Color(INK, 0), Color(INK, .78), Color(INK, .78)]))
	# the road: dark warm glass fading into the distance, a lit lane tint each side
	_quad(g, 0.0, 1.05, -.5, .5, Color(.09, .05, .03, .66), Color(.09, .05, .03, 0.0))
	for slot in 2:
		var x0 := -.5 + .5 * slot
		var flash: float = clampf((lane_flash[slot] - now) / .16, 0.0, 1.0)
		var base := .10 + .30 * flash + (.12 if held.has(slot) else 0.0)
		_quad(g, 0.0, 1.05, x0 + .015, x0 + .485, Color(COLORS[slot], base), Color(COLORS[slot], 0.0))
	# beat lines sweeping toward the ring
	for i in 8:
		var t := (float(i) + 1.0 - beat_phase) * BEAT / APPROACH_SECONDS
		if t < 0.0 or t > 1.0: continue
		var pa := _p(g, t, -.5)
		var pb := _p(g, t, .5)
		draw_line(pa, pb, Color(GLOW, .22 * (1.0 - t)), maxf(1.0, 2.0 * dp * _sc(t)))
	# rails and the centre divider, with string-light bulbs riding the outer rails
	for x in [-.5, 0.0, .5]:
		draw_polyline(PackedVector2Array([_p(g, 0.0, x), _p(g, .5, x), _p(g, 1.05, x)]), Color(GLOW, .55 if x != 0.0 else .25), 2.0 * dp, true)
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
	for slot in 2:
		var cp := _p(g, 0.0, -.25 + .5 * slot)
		var r: float = g.near_w * .095
		var flash2: float = clampf((lane_flash[slot] - now) / .16, 0.0, 1.0)
		_glow(cp, r * 1.6, Color(COLORS[slot], .45 + .5 * flash2), 4)
		draw_set_transform(cp, 0.0, Vector2(1.0, .58))
		draw_arc(Vector2.ZERO, r, 0.0, TAU, 40, Color(COLORS[slot].lightened(.35), .95), 4.0 * dp, true)
		draw_arc(Vector2.ZERO, r * .72, 0.0, TAU, 32, Color(COLORS[slot], .5), 2.0 * dp, true)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		var key_hint: String = PAD_LABELS[slot] if device_style == "pad" else KEY_LABELS[slot] if device_style == "keys" else ""
		if key_hint != "": draw_string(heading, cp + Vector2(-5.0 * dp * key_hint.length(), 7.0 * dp), key_hint, HORIZONTAL_ALIGNMENT_CENTER, -1, int(20 * dp), Color(CREAM, .85))
	# notes (far to near so the near ones sit on top)
	var last := notes.size() - 1
	for i in range(mini(last, notes.size()) , maxi(0, next_miss - 3) - 1, -1):
		if i < 0 or i >= notes.size(): continue
		var delta := float(notes[i].t) - clock()
		if delta > APPROACH_SECONDS: continue
		if delta < -HIT_WINDOW or judged.has(i): continue
		var slot := slot_of(int(notes[i].lane))
		var t := delta / APPROACH_SECONDS
		var sx := -.25 + .5 * slot
		var c: Color = COLORS[slot]
		var duration := float(notes[i].get("hold", 0))
		var np := _p(g, t, sx)
		if duration > 0.0:
			var t1 := minf(1.1, t + duration / APPROACH_SECONDS)
			_quad(g, maxf(t, 0.0), t1, sx - .06, sx + .06, Color(c, .75), Color(c, .12))
		_note(np, g.near_w * .062 * _sc(t), c, slot, 1.0 - clampf(t - .75, 0.0, .25) * 3.0)
	for slot in held.keys():
		var t1 := clampf((float(held[slot].end) - clock()) / APPROACH_SECONDS, 0.0, 1.1)
		var sx: float = -.25 + .5 * slot
		_quad(g, 0.0, t1, sx - .07, sx + .07, Color(1, 1, 1, .85), Color(COLORS[slot], .15))
	# hit sparkles
	for sp in sparks:
		var age := (now - float(sp.born)) / .7
		var cp := _p(g, 0.0, -.25 + .5 * sp.slot)
		var c: Color = COLORS[sp.slot].lightened(.4)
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
	# the line of feedback above the ring
	var line: String = feedback if clock() < feedback_until else "%d / %d notes · Goal %d" % [life.hits.size(), notes.size(), ceili(notes.size() * PASS_RATIO)]
	var fs := int(24 * dp) if clock() < feedback_until else int(17 * dp)
	var ty: float = g.hit_y - g.h - 26.0 * dp
	ty = maxf(ty, plate.end.y + 56.0 * dp)
	draw_string_outline(heading, Vector2(0, ty), line, HORIZONTAL_ALIGNMENT_CENTER, size.x, fs, int(6 * dp), Color(INK, .9))
	draw_string(heading, Vector2(0, ty), line, HORIZONTAL_ALIGNMENT_CENTER, size.x, fs, Color("ffe2a4"))

# One soft stage-light orb. Amber is a circle, sky a diamond, so lanes read without colour.
func _note(p: Vector2, r: float, c: Color, slot: int, fade: float):
	r = maxf(r, 3.0)
	_glow(p, r * 1.5, Color(c, .55 * fade), 4)
	if slot == 0:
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
	back.text = "Exit" if touch else "Exit · Start" if ControllerUI.pad_active else "Exit · Esc"
	back.size = Vector2(maxf(140*dp, back.get_combined_minimum_size().x), 44*dp)
	back.position = Vector2(size.x-back.size.x-14*dp,12)
	for i in 2:
		lane_buttons[i].text = COLOR_NAMES[i] if touch else PAD_LABELS[i]+" · "+COLOR_NAMES[i] if ControllerUI.pad_active else KEY_LABELS[i]+" · "+COLOR_NAMES[i]
		lane_buttons[i].add_theme_font_size_override("font_size", int(20 * dp))
		for state in ["font_color","font_hover_color","font_pressed_color","font_focus_color"]:
			lane_buttons[i].add_theme_color_override(state,COLORS[i].lightened(.25))
