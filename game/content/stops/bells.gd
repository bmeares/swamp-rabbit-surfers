extends "res://content/stops/stand.gd"
# Three bells at Furman Lake. They ring a little tune and she rings it back: left, up, right are the three bells as they
# hang there. Three tunes, each a note longer. A wrong bell only rings; the tune comes again, and after that the bells glow
# where it goes next. When the postcard is finished they stay, and she can play whatever she likes.
const HANGS := [Vector3(-.62, 1.62, 0), Vector3(0, 1.62, 0), Vector3(.56, 1.62, 0)]
const LOOKS := ["bell_low", "bell_mid", "bell_high"]
const DROP := [.40, .34, .29]        # m from the beam to the rim
const EYE := [Vector3(.26, 1.46, 2.35), Vector3(.26, 1.22, 0), 50.0]
const STAND := Vector3(-1.05, 0, .55)
const REACH_M := 2.4
const GAP := .56                     # s between two notes of the tune
const C5 := 523.25
var _bells: Array = []
var _swing := [0.0, 0.0, 0.0]        # how far each one is still swinging
var _glow: Array = []
var _arrows: Array = []
var _who: Node3D
var _was_parked := false
var _was_mode := "walk"
var _act := ""                       # "" nobody, "tune" the bells play, "hers", "done"
var _t := 0.0
var _at := 0                         # the next note
var _misses := 0
var _stick := Vector2.ZERO
var _dpad_hit := -1
var _seen := 0.0
var _mallet: Node3D
var _hands: RefCounted
var _reach_t := 0.0
var _last := 1

func build():
	piece("bell_frame")
	var box := BoxShape3D.new()
	box.size = Vector3(2.0, 1.9, .5)
	solid(box, Transform3D(Basis.IDENTITY, Vector3(0, .95, 0)))
	for i in 3:
		var pivot := Node3D.new()
		add_child(pivot)
		pivot.position = HANGS[i]
		piece(LOOKS[i], Vector3.ZERO, pivot)
		_bells.append(pivot)
		var light := MeshInstance3D.new()
		var quad := QuadMesh.new()
		quad.size = Vector2.ONE * .95
		light.mesh = quad
		var paint := StandardMaterial3D.new()
		paint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		paint.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		paint.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		paint.albedo_texture = _halo()
		paint.albedo_color = Color.BLACK
		light.material_override = paint
		light.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(light)
		light.position = HANGS[i] + Vector3(0, -DROP[i] * .55, -.22)
		_glow.append(paint)
		var arrow := MeshInstance3D.new()
		var face := QuadMesh.new()
		face.size = Vector2.ONE * .19
		arrow.mesh = face
		var ink := ShaderMaterial.new()
		ink.shader = load("res://content/stops/arrow.gdshader")
		ink.set_shader_parameter("turn", [-1.0, 0.0, 1.0][i])
		arrow.material_override = ink
		arrow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(arrow)
		arrow.position = Vector3(HANGS[i].x, .98, .12)
		arrow.hide()
		_arrows.append(arrow)

func _halo() -> Texture2D:
	var g := Gradient.new()
	g.colors = PackedColorArray([Color("ffd98a"), Color("8a5a20"), Color.BLACK])
	g.offsets = PackedFloat32Array([0, .45, 1])
	var t := GradientTexture2D.new()
	t.gradient = g
	t.fill = GradientTexture2D.FILL_RADIAL
	t.fill_from = Vector2(.5, .5)
	t.fill_to = Vector2(.5, 0)
	t.width = 64
	t.height = 64
	return t

func _tune() -> Array: return main().content.data.quests[quest].steps[step].rounds[mini(got.size(), 2)]
func busy() -> bool: return _who != null
func says() -> String:
	if not busy(): return str(row.goal)
	match _act:
		"tune": return "Listen…"
		"hers": return "Ring it back: left, up and right" if working else "Ring them: left, up and right"
	return "What a tune"

func line() -> String:
	if busy(): return "F to hear it again" if _act == "hers" and working else "F to stop" if _act == "hers" else ""
	return "F to ring the bells" if away(rider()) < REACH_M and absf(rider().global_position.y - global_position.y) < 2.0 else ""

func press(p: Node3D) -> bool:
	if busy():
		if _act == "hers" and _t > .3:
			if working: _play()
			else: leave()
		return true
	if line() == "": return false
	_who = p
	_was_parked = p.parked
	_was_mode = str(p.mode)
	p.mode = "walk"
	p.parked = true
	p.speed = 0.0
	p.velocity = Vector3.ZERO
	var at := to_global(STAND)
	at.y = ground(at) + .02
	p.global_position = at
	p._face(global_rotation.y - .55)
	_hands = BODY.new()
	_hands.attach(p.rider_skel)
	_mallet = piece("mallet", Vector3(.95, 1.0, .5))
	_mallet.scale = Vector3.ONE * .8
	_misses = 0
	if working: _play(.9)
	else: _turn("hers")
	return true

func _turn(what: String):
	_act = what
	_t = 0.0
	_dpad_hit = -1

func _play(wait := .35):
	_turn("tune")
	_t = -wait
	_at = 0

func leave():
	if not busy(): return
	if is_instance_valid(_who):
		_who.parked = _was_parked
		if _was_mode != "walk" and _was_mode in _who.allowed: _who.mode = _was_mode
	if _hands: _hands.release()
	if is_instance_valid(_mallet): _mallet.queue_free()
	_who = null
	_act = ""
	_dpad_hit = -1

func _ring(i: int, soft := false):
	_swing[i] = 1.0
	_last = i
	_reach_t = .16
	var sound := AudioStreamPlayer3D.new()
	sound.stream = load("res://content/stops/bell.ogg")
	sound.pitch_scale = [1.0, 1.259921, 1.498307][i] * .75
	sound.volume_db = -9.0 if soft else -5.0
	sound.unit_size = 9.0
	sound.max_distance = 60.0
	if AudioServer.get_bus_index("SFX") >= 0: sound.bus = &"SFX"
	add_child(sound)
	sound.global_position = _bells[i].global_position
	sound.finished.connect(sound.queue_free)
	sound.play()

func _input(e: InputEvent):
	if not busy() or not is_instance_valid(_who) or stops.wm.hands.blocked() or not (e is InputEventJoypadButton): return
	var b := (e as InputEventJoypadButton).button_index
	if b not in [JOY_BUTTON_DPAD_UP, JOY_BUTTON_DPAD_DOWN, JOY_BUTTON_DPAD_LEFT, JOY_BUTTON_DPAD_RIGHT]: return
	if e.pressed and not e.is_echo():
		match b:
			JOY_BUTTON_DPAD_LEFT: _dpad_hit = 0
			JOY_BUTTON_DPAD_UP: _dpad_hit = 1
			JOY_BUTTON_DPAD_RIGHT: _dpad_hit = 2
	get_viewport().set_input_as_handled()

func tick(dt: float):
	for i in 3:
		_swing[i] = maxf(0.0, _swing[i] - dt * .55)
	if not busy(): return
	if not is_instance_valid(_who):
		leave()
		return
	_t += dt
	_reach_t -= dt
	_who.speed = 0.0
	if _t > .3 and _act != "done" and _who._ijp("gear"):
		leave()
		return
	var stick := Vector2(_who._iax("move_left", "move_right"), _who._iax("move_forward", "move_back"))
	var hit := _dpad_hit
	_dpad_hit = -1
	if hit < 0 and stick.length() > .55 and _stick.length() <= .55: hit = 1 if absf(stick.y) > absf(stick.x) else 0 if stick.x < 0 else 2
	_stick = stick
	match _act:
		"tune":
			var tune := _tune()
			if _at < tune.size() and _t >= _at * GAP:
				_ring(tune[_at], true)
				_at += 1
			elif _at >= tune.size() and _t > tune.size() * GAP + .15:
				_at = 0
				_turn("hers")
		"hers":
			if hit >= 0: hit_bell(hit)
		"done":
			if _t > 1.0 and _t - dt <= 1.0: for i in 3: get_tree().create_timer(i * .16).timeout.connect(func(): if is_instance_valid(self) and is_inside_tree(): _ring(i))
			if _t > 2.4:
				FX.hearts(self, to_global(Vector3(0, 1.8, .1)))
				leave()
				did(got.size())

func hit_bell(i: int):
	_ring(i)
	FX.burst(self, _bells[i].global_position + Vector3(0, -DROP[i], .05), FX.DOT, ["ffd98a", "fff4d6"], 5, .8, .05, -.5, .5)
	if not working: return
	var tune := _tune()
	if i != int(tune[_at]):
		_misses += 1
		_play(1.0)
		return
	_at += 1
	if _at < tune.size(): return
	_misses = 0
	FX.stars(self, to_global(Vector3(0, 1.75, .1)))
	if got.size() >= count() - 1:
		_turn("done")
		return
	did(got.size())
	_play(1.1)

func see(dt: float):
	var next: int = _tune()[_at] if _act == "hers" and working and _misses > 0 and _at < _tune().size() else -1
	for i in 3:
		var pivot: Node3D = _bells[i]
		pivot.rotation.x = sin((1.0 - _swing[i]) * 26.0) * _swing[i] * _swing[i] * .42
		var bright := pow(_swing[i], 3.0) * .9 + (.30 + .12 * sin(Time.get_ticks_msec() * .006) if i == next else 0.0)
		_glow[i].albedo_color = Color(bright, bright, bright)
		_arrows[i].visible = _seen > .02
		_arrows[i].material_override.set_shader_parameter("lit", 1.0 if i == next else clampf(_swing[i] * 1.6 - .6, 0.0, 1.0))
		_arrows[i].scale = Vector3.ONE * (1.18 + .08 * sin(Time.get_ticks_msec() * .006) if i == next else 1.0)
		_arrows[i].material_override.set_shader_parameter("shown", _seen * (1.0 if _act == "hers" else .45))
	if busy() and is_instance_valid(_mallet):
		var rest := to_global(Vector3(.95, 1.05, .55))
		var goal: Vector3 = _bells[_last].global_position + global_basis * Vector3(.10, -DROP[_last] - .30, .22) if _reach_t > -.14 else rest
		_mallet.global_position = _mallet.global_position.lerp(goal, 1.0 - exp(-22.0 * dt))
		_mallet.rotation = Vector3(-.5 if _reach_t > 0.0 else -.1, 0, .25)
	_seen = move_toward(_seen, 1.0 if busy() else 0.0, dt / .6)
	if _seen <= 0.0 or rider() == null: return
	var lens: Camera3D = stops.wm.hands.lens_of(rider())
	if lens == null: return
	var e := smoothstep(0.0, 1.0, _seen)
	var from: Vector3 = EYE[0]
	var to: Vector3 = EYE[1]
	var fov := float(EYE[2])
	var vp := lens.get_viewport()
	if vp:
		var vs := vp.get_visible_rect().size
		if vs.x > 1.0 and vs.y > 1.0:
			var aspect := vs.x / vs.y
			if aspect < 1.35:
				var shift := lerpf(0.0, from.x, clampf((aspect - 0.8) / 0.55, 0.0, 1.0))
				from.x = shift
				to.x = shift
				fov = minf(84.0, rad_to_deg(2.0 * atan(tan(deg_to_rad(fov) * 0.5) * 1.35 / aspect)))
	lens.global_transform = lens.global_transform.interpolate_with(Transform3D(Basis.IDENTITY, to_global(from)).looking_at(to_global(to)), e)
	lens.fov = lerpf(lens.fov, fov, e)
