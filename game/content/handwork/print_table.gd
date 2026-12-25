extends Node3D
# A print table: she picks an ink, rolls it on, does the same with the second ink, lays the paper down, leans on it, and
# pulls it off to the left like the page of a book. The print is hers, it hangs on the line over the table, and she can
# come back for another one in other colors. Nothing here can go wrong: the ink only ever gets better.
#
# The block is cut in two halves that take one ink each and go back together for the paper, so there is one pull at the
# end and one big surprise. While she works the picture is a close view over the table; the roller is her hand.
const PRINTS = preload("res://content/handwork/prints.gd")
const FX = preload("res://content/handwork/fx.gd")
const FONTS = preload("res://ui/ui_fonts.gd")
const ART := "res://content/handwork/art/"
const TOP := .836            # m: the table
const BED := Vector3(0, .864, .015)      # where a block lies in its frame
const ASIDE := Vector3(-.585, .838, .02)  # and where the other half waits
const SIZE := Vector2(.46, .575)
const PAPER := Vector2(.50, .625)
const THICK := .022
const LAYERS := 5
const DRUM := .031
const TINS_Z := -.345
const ROLLER_HOME := Vector3(.60, .87, .17)
const PAD_HOME := Vector3(.66, .836, -.10)
const LINE := Vector3(0, 1.235, -.40)    # the middle of a hanging print
const STAND := Vector3(0, 0, 1.42)       # where she stands: behind both cameras, or her own head is in the picture
const CLOSE := [Vector3(0, 1.98, .80), Vector3(0, .84, -.03), 46.0]
const UP := [Vector3(-.10, 1.50, .98), Vector3(0, 1.20, -.40), 46.0]
const REACH_M := 1.9
const ROLL := .72            # m/s
const ENOUGH_S := 7.0        # of rolling: then it is covered well enough, however she went about it
const PRESSES := [Vector2(.11, -.15), Vector2(-.10, .02), Vector2(.06, .17)]
const MASK := Vector2i(46, 58)

var shop: Node3D
var id := ""
var spec := {}
var record := {}
var working := false
var who: Node3D              # at the table right now
var act := ""                # "" nobody, "ink", "roll", "press", "peel", "hang", "show"; "busy" while things move by themselves
var _next := ""              # what comes after "busy"
var half := 0                # which half of the block is being inked
var inks := [-1, -1]
var _pick := 0
var _t := 0.0
var _seen := 0.0             # how much of the close view she sees
var _glide := 0.0            # from over the table (0) up to the line (1)
var _lens: Camera3D
var _view := []
var _targets := {}
var _tins: Array = []
var _names: Array = []
var _halves: Array = []      # {node, paint, mask, sheet}
var _roller: Node3D
var _drum: MeshInstance3D
var _pad: Node3D
var _paper: MeshInstance3D
var _dry: Node3D             # the print on the line
var _pins: Node3D
var _lamp: OmniLight3D
var _count_t := 0.0
var _sound_t := 0.0
var _stick_was := 0.0
var _dpad_bits := 0
var _pressed := 0
var _again := false          # pressed once more while the pad was still down
var _fold := 1.0
var _was_parked := false
var _tween: Tween

func build(owner_shop: Node3D, site: String, row: Dictionary, saved: Dictionary, open: bool):
	shop = owner_shop
	id = site
	spec = row
	record = saved
	working = open
	name = "PrintTable_" + id
	_mesh("print_table", Vector3.ZERO)
	_mesh("plate_base", Vector3(0, TOP, .015))
	for i in PRINTS.INKS.size():
		var tin := _mesh("ink_tin", Vector3(-.475 + i * .19, TOP, TINS_Z))
		var top := _mesh("ink_top", Vector3(0, .043, 0), tin)
		top.material_override = _wet(PRINTS.ink(i))
		_tins.append(tin)
		var word := Label3D.new()
		word.text = PRINTS.INKS[i][0]
		word.font = FONTS.bold()
		word.font_size = 64
		word.pixel_size = .072 / 64.0
		word.modulate = Color("fff3d8")
		word.outline_modulate = Color("3a2415")
		word.outline_size = 26
		word.position = Vector3(0, .115, -.045)
		word.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		word.hide()
		tin.add_child(word)
		_names.append(word)
	_roller = Node3D.new()
	add_child(_roller)
	_mesh("roller", Vector3.ZERO, _roller)
	_drum = _mesh("roller_drum", Vector3.ZERO, _roller)
	_pad = _mesh("press_pad", PAD_HOME)
	_body()
	_clear_table()
	_hang_up()

func _mesh(piece: String, at: Vector3, on: Node3D = null) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	m.name = piece
	m.mesh = load(ART + piece + ".res")
	m.visibility_range_end = 70.0 if on == null else 30.0
	m.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	(on if on else self).add_child(m)
	m.position = at
	return m

func _wet(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = .22
	return m

# People walk round a table.
func _body():
	var b := StaticBody3D.new()
	var s := CollisionShape3D.new()
	s.shape = BoxShape3D.new()
	s.shape.size = Vector3(1.9, 1.0, .95)
	s.position.y = .4
	b.add_child(s)
	add_child(b)

# Everything as it lies there before anybody has begun.
func _clear_table():
	if _tween: _tween.kill()
	for h in _halves: h.node.queue_free()
	_halves.clear()
	if is_instance_valid(_paper): _paper.queue_free()
	_paper = null
	for part in 2: _halves.append(_half(part))
	_halves[0].node.position = BED
	_halves[1].node.position = ASIDE
	_roller.position = ROLLER_HOME
	_roller.rotation = Vector3(0, .5, 0)
	_drum.material_override = _wet(Color("e9e2d2"))
	_pad.position = PAD_HOME
	half = 0
	inks = [-1, -1]
	_pressed = 0
	_again = false
	_fold = 1.0

func _half(part: int) -> Dictionary:
	var node := Node3D.new()
	node.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(node)
	var paint := ShaderMaterial.new()
	paint.shader = preload("res://content/handwork/block.gdshader")
	var mask := Image.create_empty(MASK.x, MASK.y, false, Image.FORMAT_L8)
	var sheet := ImageTexture.create_from_image(mask)
	paint.set_shader_parameter("plates", load(PRINTS.ART % spec.print))
	paint.set_shader_parameter("rolled", sheet)
	paint.set_shader_parameter("part", part)
	var plane := PlaneMesh.new()
	plane.size = SIZE
	for i in LAYERS:
		var m := MeshInstance3D.new()
		m.mesh = plane
		m.material_override = paint
		m.position.y = THICK * (i + 1) / LAYERS
		m.set_instance_shader_parameter("level", float(i) / (LAYERS - 1))
		m.visibility_range_end = 25.0
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.add_child(m)
	return {"node": node, "paint": paint, "mask": mask, "sheet": sheet, "last": Vector2.INF, "full": 0.0, "rolled": 0.0}

func _hang_up():
	if is_instance_valid(_dry): _dry.queue_free()
	if not is_instance_valid(_pins):
		_pins = Node3D.new()
		add_child(_pins)
		for x in [-.17, .17]: _mesh("clothespin", Vector3(x, 1.552, -.425), _pins)
	var row: Dictionary = shop.print_of(spec.print, true)
	_pins.visible = not row.is_empty()
	if row.is_empty(): return
	_dry = PRINTS.sheet(spec.print, row, PAPER.y)
	_dry.position = LINE
	add_child(_dry)

# --- at the table ----------------------------------------------------------------------------------------------------------
func look(p: Node3D):
	_targets.erase(p)
	if who != null: return
	var d := Vector2(to_local(p.global_position).x, to_local(p.global_position).z)
	if maxf(absf(d.x) - .9, 0.0) + maxf(absf(d.y) - .45, 0.0) > (REACH_M if working else REACH_M * .6) or absf(p.global_position.y - global_position.y) > 2.0: return
	if not working and p.global_basis.z.dot(global_position - p.global_position) > 0.0: return      # a table that only stands there must not take the button from somebody beside it
	if str(p.mode) != "walk":
		if absf(p.speed) < 4.0: _targets[p] = {"line": "F to get off and help" if working else ""}
	else: _targets[p] = {"line": "F to make a print" if working or shop.print_of(spec.print, true).is_empty() else "F to make another print"}

func press(p: Node3D) -> bool:
	if who == p:
		_go_on()
		return true
	if who != null or not _targets.has(p) or _targets[p].line == "": return false
	_targets.erase(p)
	if str(p.mode) != "walk":
		p.mode = "walk"
		return true
	_begin(p)
	return true

func _begin(p: Node3D):
	who = p
	_clear_table()
	_was_parked = p.parked
	p.parked = true
	p.speed = 0.0
	p.velocity = Vector3.ZERO
	var at := to_global(STAND)
	at.y = shop.height(Vector2(at.x, at.z)) + .02
	p.global_position = at
	p._face(global_rotation.y)
	_view = CLOSE
	_glide = 0.0
	_pick = PRINTS.FIRST[spec.print].a
	_do("ink")
	shop.sound("take", to_global(BED))
	if is_instance_valid(_dry): _dry.visible = false
	_pins.visible = false
	if not is_instance_valid(_lamp):
		_lamp = OmniLight3D.new()
		_lamp.light_color = Color("ffd9a0")
		_lamp.omni_range = 3.2
		_lamp.position = Vector3(.25, 1.95, .35)
		_lamp.shadow_enabled = false
		add_child(_lamp)
	_lamp.light_energy = .25 + 1.5 * float(shop.main().env.night)

func _do(what: String):
	act = what
	_t = 0.0

# Out of the way again, whatever was going on.
func leave():
	if act == "" and not is_instance_valid(who): return
	if is_instance_valid(who): who.parked = _was_parked
	who = null
	act = ""
	_dpad_bits = 0
	if is_instance_valid(_lamp): _lamp.light_energy = 0.0
	_clear_table()
	_hang_up()

func close():
	leave()

func _busy(steps: Callable, then: String):
	_do("busy")
	_next = then
	if _tween: _tween.kill()
	_tween = create_tween()
	steps.call(_tween)
	_tween.tween_callback(_do.bind(then))

func _go_on():
	match act:
		"ink": _dip()
		"roll": pass
		"press": _lean_on_it()
		"peel": _pull(.22)
		"show": if _t > .8: _t = 99.0

func _dip():
	inks[half] = _pick
	var c := PRINTS.ink(_pick)
	var tin: Vector3 = _tins[_pick].position
	_halves[half].paint.set_shader_parameter("ink", c)
	_busy(func(w: Tween):
		w.tween_property(_roller, "position", tin + Vector3(0, .15, .02), .28).set_trans(Tween.TRANS_SINE)
		w.parallel().tween_property(_roller, "rotation", Vector3.ZERO, .28)
		w.tween_property(_roller, "position", tin + Vector3(0, .092, .0), .14)
		w.tween_callback(func():
			_drum.material_override = _wet(c)
			shop.sound("wipe", to_global(tin), 2.0, .8)
			FX.burst(self, to_global(tin + Vector3.UP * .08), FX.DOT, [c, c.lightened(.2)], 6, .5, .03, -2.4, .5))
		w.tween_interval(.12)
		w.tween_property(_roller, "position", BED + Vector3(0, THICK + DRUM + .09, .10), .30).set_trans(Tween.TRANS_SINE)
		w.tween_property(_roller, "position", BED + Vector3(0, THICK + DRUM, .16), .14), "roll")

# After the first ink the halves change places, after the second they go back together.
func _swap():
	var a: Node3D = _halves[0].node
	var b: Node3D = _halves[1].node
	var over := func(n: Node3D, from: Vector3, to: Vector3, high: float, u: float): n.position = from.lerp(to, u) + Vector3.UP * sin(u * PI) * high
	if half == 0:
		half = 1
		_pick = PRINTS.FIRST[spec.print].b if PRINTS.FIRST[spec.print].b != inks[0] else (int(inks[0]) + 1) % PRINTS.INKS.size()
		_busy(func(w: Tween):
			w.tween_property(_roller, "position", ROLLER_HOME, .3).set_trans(Tween.TRANS_SINE)
			w.tween_method(func(u):
				over.call(a, BED, ASIDE, .20, u)
				over.call(b, ASIDE, BED, .07, u), 0.0, 1.0, .7).set_trans(Tween.TRANS_SINE)
			w.tween_callback(shop.sound.bind("click", to_global(BED))), "ink")
	else:
		_busy(func(w: Tween):
			w.tween_property(_roller, "position", ROLLER_HOME, .3).set_trans(Tween.TRANS_SINE)
			w.tween_method(func(u): over.call(a, ASIDE, BED, .16, u), 0.0, 1.0, .6).set_trans(Tween.TRANS_SINE)
			w.tween_callback(shop.sound.bind("click", to_global(BED)))
			w.tween_callback(FX.stars.bind(self, to_global(BED + Vector3.UP * .1)))
			w.tween_interval(.25)
			w.tween_callback(_lay_paper), "wait")

func _lay_paper():
	_paper = MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = PAPER
	plane.subdivide_width = 44
	_paper.mesh = plane
	_paper.material_override = PRINTS.paint(spec.print, {"a": inks[0], "b": inks[1]})
	_paper.material_override.set_shader_parameter("bends", true)
	_paper.material_override.set_shader_parameter("wide", PAPER.x)
	_paper.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_paper.custom_aabb = AABB(Vector3(-.9, -.05, -.4), Vector3(1.4, .3, .8))
	add_child(_paper)
	var on := BED + Vector3.UP * (THICK + .003)
	_paper.position = on + Vector3(1.15, .22, .10)
	_paper.rotation.z = .25
	_busy(func(w: Tween):
		w.tween_property(_paper, "position", on + Vector3.UP * .07, .55).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
		w.parallel().tween_property(_paper, "rotation:z", 0.0, .5)
		w.tween_property(_paper, "position", on, .28).set_trans(Tween.TRANS_SINE)
		w.tween_callback(shop.sound.bind("pot", to_global(BED), -8.0, 1.5)), "press")

func _lean_on_it():
	if _tween and _tween.is_running():
		_again = _pressed < PRESSES.size()
		return
	_again = false
	var spot: Vector2 = PRESSES[_pressed]
	_pressed += 1
	var at := BED + Vector3(spot.x, THICK + .006, spot.y)
	if _tween: _tween.kill()
	_tween = create_tween()
	_tween.tween_property(_pad, "position", at + Vector3.UP * .07, .16).set_trans(Tween.TRANS_SINE)
	_tween.tween_property(_pad, "position", at, .10).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	_tween.tween_callback(func():
		shop.sound("press", to_global(at))
		_paper.material_override.set_shader_parameter("pressed", _pressed / 3.0))
	_tween.tween_property(_pad, "scale", Vector3(1.10, .78, 1.10), .09)
	_tween.tween_property(_pad, "scale", Vector3.ONE, .16).set_trans(Tween.TRANS_BACK)
	if _pressed < PRESSES.size():
		_tween.finished.connect(func(): if _again and act == "press": _lean_on_it())
		return
	_tween.tween_property(_pad, "position", PAD_HOME, .3).set_trans(Tween.TRANS_SINE)
	_tween.tween_callback(_do.bind("peel"))

func _pull(by: float):
	_fold = clampf(_fold - by, 0.0, 1.0)
	if _sound_t <= 0.0:
		_sound_t = .55
		shop.sound("peel", to_global(BED), -2.0, 1.0 + (1.0 - _fold) * .2)

func _hang():
	_do("hang")
	var row := {"a": inks[0], "b": inks[1]}
	shop.keep_print(spec.print, row)
	_paper.queue_free()
	_paper = null
	_hang_up()
	_pins.visible = false
	var end := _dry.transform
	_dry.transform = Transform3D(Basis(Vector3.RIGHT, -PI / 2), BED + Vector3(-PAPER.x + .132, THICK + .087, 0))
	_view = UP
	shop.sound("match", to_global(LINE))
	_tween = create_tween()
	_tween.tween_property(_dry, "transform", end, .95).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT).set_delay(.45)
	_tween.tween_callback(func():
		_pins.visible = true
		shop.sound("click", to_global(LINE), -4.0, 1.4)
		FX.stars(self, to_global(LINE + Vector3(0, .1, .1)))
		FX.hearts(self, to_global(LINE + Vector3(0, .25, .1)), 5))
	_tween.tween_property(_dry, "rotation:x", .10, .22).set_ease(Tween.EASE_OUT)
	_tween.tween_property(_dry, "rotation:x", 0.0, .5).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_tween.tween_callback(_do.bind("show"))

func _input(e: InputEvent):
	if not (e is InputEventJoypadButton): return
	var b := (e as InputEventJoypadButton).button_index
	if b not in [JOY_BUTTON_DPAD_UP, JOY_BUTTON_DPAD_DOWN, JOY_BUTTON_DPAD_LEFT, JOY_BUTTON_DPAD_RIGHT]: return
	var bit := 1 << (b - JOY_BUTTON_DPAD_UP)
	if not e.pressed:
		_dpad_bits &= ~bit
		if is_instance_valid(who) and not shop.blocked(): get_viewport().set_input_as_handled()
		return
	if not is_instance_valid(who) or shop.blocked(): return
	_dpad_bits |= bit
	get_viewport().set_input_as_handled()

func tick(dt: float):
	if not is_instance_valid(who):
		if act != "": leave()
		return
	_t += dt
	_sound_t -= dt
	who.speed = 0.0
	var dpad := Vector2(float((_dpad_bits >> (JOY_BUTTON_DPAD_RIGHT - JOY_BUTTON_DPAD_UP)) & 1) - float((_dpad_bits >> (JOY_BUTTON_DPAD_LEFT - JOY_BUTTON_DPAD_UP)) & 1),
		float((_dpad_bits >> (JOY_BUTTON_DPAD_DOWN - JOY_BUTTON_DPAD_UP)) & 1) - float((_dpad_bits >> (JOY_BUTTON_DPAD_UP - JOY_BUTTON_DPAD_UP)) & 1))
	var stick := (Vector2(who._iax("move_left", "move_right"), who._iax("move_forward", "move_back")) + dpad).limit_length()
	if act in ["ink", "roll", "press", "peel"] and _t > .25 and who._ijp("gear"):
		leave()
		return
	if act in ["ink", "press", "show"] and _t > .2 and who._ijp("jump"): _go_on()
	match act:
		"ink":
			var step := 0
			if absf(stick.x) > .5 and absf(_stick_was) <= .5: step = int(signf(stick.x))
			_stick_was = stick.x
			while step != 0:
				_pick = posmod(_pick + step, _tins.size())
				if half == 0 or _pick != inks[0]:
					shop.sound("pot", to_global(_tins[_pick].position), -7.0, 1.2 + .06 * _pick)
					break
		"roll": _roll(stick, dt)
		"peel":
			if stick.x < -.15: _pull(-stick.x * dt * .62)
			if _fold < .16: _fold = maxf(0.0, _fold - dt * .8)      # the last bit comes by itself
			_paper.material_override.set_shader_parameter("fold", _fold)
			if _fold <= 0.0: _hang()
		"show":
			if _t > 3.2: _over()
	for i in _tins.size():
		var on: bool = act == "ink" and i == _pick
		_tins[i].position.y = lerpf(_tins[i].position.y, TOP + (.045 if on else 0.0), 1.0 - exp(-12.0 * dt))
		_names[i].visible = on

func _roll(stick: Vector2, dt: float):
	var h: Dictionary = _halves[half]
	if h.full > 0.0:      # enough: it evens out by itself
		h.full = minf(1.0, h.full + dt * 2.4)
		h.paint.set_shader_parameter("full", h.full)
		if h.full >= 1.0:
			shop.sound("ready", to_global(BED))
			_swap()
		return
	var at := _roller.position
	at.x = clampf(at.x + stick.x * ROLL * dt, -.30, .30)
	at.z = clampf(at.z + stick.y * ROLL * dt, BED.z - .31, BED.z + .31)
	_drum.rotation.x += (at.z - _roller.position.z) / DRUM
	_roller.position = Vector3(at.x, BED.y + THICK + DRUM, at.z)
	if stick.length() > .2: h.rolled += dt
	if stick.length() > .2 and _sound_t <= 0.0:
		_sound_t = .34
		shop.sound("roll", to_global(at), 0.0, randf_range(.92, 1.08))
	var spot := Vector2((at.x - BED.x) / SIZE.x + .5, (at.z - BED.z) / SIZE.y + .5) * Vector2(MASK)
	if spot.distance_to(h.last) > .4:
		h.last = spot
		(h.mask as Image).fill_rect(Rect2i(roundi(spot.x) - 10, roundi(spot.y) - 4, 20, 8), Color.WHITE)
		h.sheet.update(h.mask)
	_count_t -= dt
	if _count_t > 0.0: return
	_count_t = .2
	if h.rolled > ENOUGH_S or (h.mask as Image).get_data().count(0) < MASK.x * MASK.y * .16: h.full = .01

func _over():
	var first := working
	leave()
	if first:
		working = false
		shop.finish(id)

# --- what she sees ------------------------------------------------------------------------------------------------------------
# After the rider's own camera: the close view is laid over it, in whichever view on this screen is theirs.
func see(dt: float):
	_seen = move_toward(_seen, 1.0 if who != null else 0.0, dt / .7)
	if is_instance_valid(who): _lens = shop.lens_of(who)      # the picture may be divided or joined meanwhile
	if _seen <= 0.0 or not is_instance_valid(_lens) or _view.is_empty():
		_lens = null
		return
	_glide = move_toward(_glide, 1.0 if _view == UP else 0.0, dt / .9) if who != null else _glide
	var u := smoothstep(0.0, 1.0, _glide)
	var from: Vector3 = (CLOSE[0] as Vector3).lerp(UP[0], u)
	var to: Vector3 = (CLOSE[1] as Vector3).lerp(UP[1], u)
	var goal := Transform3D(Basis(), to_global(from)).looking_at(to_global(to), Vector3.UP)
	var e := smoothstep(0.0, 1.0, _seen)
	_lens.global_transform = _lens.global_transform.interpolate_with(goal, e)
	var fov := float(CLOSE[2])
	var vp := _lens.get_viewport()
	if vp:
		var vs := vp.get_visible_rect().size
		if vs.x > 1.0 and vs.y > 1.0:
			var aspect := vs.x / vs.y
			if aspect < 1.35:
				fov = minf(84.0, rad_to_deg(2.0 * atan(tan(deg_to_rad(fov) * 0.5) * 1.35 / aspect)))
	_lens.fov = lerpf(_lens.fov, fov, e)

func line(p: Node3D) -> String:
	if who != p: return str(_targets[p].line) if _targets.has(p) else ""
	match act:
		"ink": return "F to take this ink"
		"roll": return "Roll the ink over the block"
		"press": return "F to press the paper down"
		"peel": return "Pull the print off to the left"
	return ""

func instruction() -> String:
	match _next if act == "busy" else act:
		"ink": return "Pick the first ink" if half == 0 else "Pick the second ink"
		"roll": return "Roll it on until the block is covered"
		"wait", "press": return "Press the paper down"
		"peel": return "Pull the print off"
		"hang", "show": return "That one is yours"
	return str(spec.begin)

func light() -> Array:
	return [to_global(STAND) + Vector3.UP * .03, .8] if working and who == null else []
