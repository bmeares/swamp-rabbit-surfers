extends Node3D
# Batting practice at Fluor Field: slow pitches, one button. A ring closes round the spot where the ball will be, and she
# swings when it is shut. It is over when she has hit enough of them; until then there is always another pitch, and after
# a few misses the ring is more forgiving. No points, no lost round. The balls along the top of the picture count the hits.
const HUD := preload("res://ui/hud.gd")
const TOTAL := 10
const REQUIRED := 4  # Easy (2.17); required() is the live goal (b39 difficulty: 4 / 5 / 6)
const DIFF = preload("res://content/difficulty.gd")
const WINDOW := 0.24
const ART := "res://content/stops/art/"
const FX := preload("res://content/handwork/fx.gd")
const SOUNDS := preload("res://content/handwork/sounds.gd")
const HANDS = preload("res://content/handwork/body.gd")
const TURN = preload("res://content/turn_head.gd")
const COACH := "carlos_mendez"
const BOX := Vector3(-1.2, 0, 42.3)            # the batter's box; she faces the plate and looks at the mound
const MOUND := Vector3(0, .25, 24.5)
const STANCE := -PI * .5
const GRIPS := [.17, .02]                      # m along the handle: the back hand is the upper one
var activity: Node

func required() -> int:
	return DIFF.batting_contacts(main if main else (activity.main if activity else null))

var main: Node
var pitch := 0
var contacts := 0
var score := 0
var phase := "ready"
var elapsed := 0.0
var swung := false
var follow := 0.0
var flight := Vector3.ZERO
var return_state := {}
var frozen_before := false
var old_camera: Camera3D
var camera: Camera3D
var ball: MeshInstance3D
var bat: Node3D
var coach: Node3D
var _batter_hands: RefCounted
var _coach_hands: RefCounted
var zone: MeshInstance3D
var layer: CanvasLayer
var ui: Control
var pips: Control               # one ball for every hit she needs
var swing_button: Button        # the hint at the bottom; on a touch screen it is the button itself
var missed := 0                 # in a row
var ring_paint: ShaderMaterial
var disposed := false
var suspended := {}

func _init(activity_owner: Node):
	activity = activity_owner
	main = activity.main

func build():
	activity.add_child(self)
	name = "FluorBatting"
	transform = main.lmx.fluor_field
	# Use the real stadium collision support; the player stays at the accessible gate.
	var home: Vector3 = transform * Vector3(0, 0, 43)
	var support: Vector3 = main.ground(Vector2(home.x, home.z))
	if support.is_finite(): position.y += support.y - home.y
	old_camera = get_viewport().get_camera_3d()
	frozen_before = main.env.frozen
	main.env.frozen = true
	var p = main.me()
	if p:
		return_state = {"player":p,"parked":p.parked,"physics":p.is_physics_processing(),"visible":p.visible,"velocity":p.velocity,
			"transform":p.global_transform,"hold_clip":p.hold_clip,"mode":p.mode}
		if p.mode != "walk": p.mode = "walk"
		p.parked = true
		p.set_physics_process(false)
		p.visible = true
	activity.session_panel.visible = false
	var saved: Dictionary = activity.session.get("saved", {})
	pitch = maxi(int(saved.get("pitch", 0)), 0)
	contacts = clampi(int(saved.get("contacts", 0)), 0, pitch)
	score = clampi(int(saved.get("score", 0)), 0, contacts * 100)
	# The streamed terrain can overlap the flat authored diamond while it catches up.
	# Reuse the real stadium asset in a temporary, bounded practice view.
	for node in [main.get_node_or_null("World"),main.content,main.community,main.wildlife,get_node_or_null("/root/Crowd")]:
		if node is Node3D:
			suspended[node] = [node.visible,node.process_mode]
			node.visible = false
			node.process_mode = Node.PROCESS_MODE_DISABLED
	var stadium: Node3D = load("res://assets/v2/landmarks/fluor_field.glb").instantiate()
	stadium.name = "PracticeStadium"
	add_child(stadium)
	for collision in stadium.find_children("*","CollisionObject3D",true,false): collision.queue_free()
	_build_scene()
	_build_ui()
	if contacts >= required(): contacts = 0      # a round that was finished before the last button was pressed
	begin()

func _mesh(piece: String, on: Node3D = null) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = load(ART + piece + ".res")
	(on if on else self).add_child(node)
	return node

func _build_scene():
	coach = main.content.npc_body(main.content.npc(COACH), false)
	coach.position = MOUND
	coach.rotation.y = PI
	add_child(coach)
	_coach_hands = _hands_of(coach.find_children("*", "Skeleton3D", true, false))
	var p = return_state.get("player")
	if p:
		if is_instance_valid(p.rider_anim) and p.rider_anim.has_animation("idle"): p.rider_anim.play("idle")
		_batter_hands = _hands_of([p.rider_skel])
	ball = _mesh("baseball")
	ball.position = Vector3(0, 1.3, 25)
	ball.visible = false
	zone = MeshInstance3D.new()
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE * 3.4
	zone.mesh = quad
	ring_paint = ShaderMaterial.new()
	ring_paint.shader = preload("res://content/stops/ring.gdshader")
	zone.material_override = ring_paint
	zone.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	zone.position = target(0)
	add_child(zone)
	bat = Node3D.new()
	bat.position = Vector3(-.8, 1.3, 42.1)
	add_child(bat)
	_mesh("bat", bat)
	_pose_batter()
	if p:
		p.reset_physics_interpolation()
		TURN.look(p, to_global(MOUND + Vector3.UP * 1.4))
	camera = Camera3D.new()
	camera.fov = 62
	camera.near = .5
	camera.far = 220
	add_child(camera)
	_camera_fit()
	camera.make_current()

func _camera_fit():
	var portrait := get_viewport().get_visible_rect().size.y > get_viewport().get_visible_rect().size.x
	camera.position = Vector3(0, 5, 53) if portrait else Vector3(4, 4, 51)
	camera.look_at(to_global(Vector3(0, 1.2, 33)), global_basis.y)

func _build_ui():
	layer = CanvasLayer.new()
	layer.layer = 35
	add_child(layer)
	ui = Control.new()
	ui.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	ui.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(ui)
	pips = Control.new()
	pips.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	pips.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pips.draw.connect(_draw_pips)
	ui.add_child(pips)
	swing_button = Button.new()
	swing_button.focus_mode = Control.FOCUS_NONE
	swing_button.pressed.connect(swing)
	swing_button.draw.connect(_draw_button)
	ui.add_child(swing_button)
	get_viewport().size_changed.connect(_layout_ui)
	_layout_ui()

# White balls on a soft dark strip; the ones she has hit are gold.
func _draw_pips():
	var u := _unit()
	var n := required()
	var step := 34.0 * u
	var wide := step * n + 14 * u
	var strip := StyleBoxFlat.new()
	strip.bg_color = Color(.16, .10, .07, .82)
	strip.set_corner_radius_all(roundi(21 * u))
	pips.draw_style_box(strip, Rect2(-wide / 2, 18 * u, wide, 42 * u))
	for i in n:
		var at := Vector2((i - (n - 1) * .5) * step, 39 * u)
		var on := i < contacts
		pips.draw_circle(at, 11 * u, Color("ffd15c") if on else Color(1, .95, .85, .22), true, -1, true)
		if on: for s in [-1, 1]: pips.draw_arc(at + Vector2(s * 13, 0) * u, 9 * u, PI * .72 if s > 0 else -PI * .28, PI * 1.28 if s > 0 else PI * .28, 8, Color("c0503a"), 1.6 * u, true)

# How early or late she may be; it grows while she misses.
func window() -> float: return WINDOW + .04 * mini(missed, 4)

func duration(index: int) -> float:
	return [2.6, 2.6, 2.4, 2.15, 1.9, 2.3, 1.8, 2.05, 1.7, 2.2][index % TOTAL] + .12 * mini(missed, 4)

func target(index: int) -> Vector3:
	return Vector3([0.0, 0.0, 0.0, -.32, .3, -.22, .35, 0.0, -.3, .2][index % TOTAL], [1.3, 1.3, 1.3, 1.1, 1.65, 1.5, 1.15, 1.75, 1.25, 1.5][index % TOTAL], 42)

func begin():
	if disposed or not activity._session_valid(): return
	phase = "ready"
	elapsed = 0
	swung = false
	_update_ui()

func swing():
	if disposed or phase != "pitch" or swung or not activity._session_valid(): return
	swung = true
	follow = .48
	var error := elapsed - duration(pitch)
	if absf(error) <= window():
		contacts += 1
		missed = 0
		var points := roundi(100 * (1.0 - .55 * absf(error) / window()))
		score += points
		flight = Vector3((pitch % 3 - 1) * 8.0, 12 + points * .04, -22 - points * .12)
		phase = "flight"
		elapsed = 0
		SOUNDS.play(self, "click", ball.global_position, 7.0, .8)
		SOUNDS.play(self, "press", ball.global_position, 2.0, 1.7)
		if absf(error) < .10: FX.stars(self, ball.global_position)
		else: FX.dust(self, ball.global_position)
		activity._play_tone([523.25, 587.33, 659.25, 783.99, 880.0, 1046.5][mini(contacts - 1, 5)])
	else:
		missed += 1
		SOUNDS.play(self, "flutter", to_global(BOX), -2.0, 1.5)
	_checkpoint(true)
	_update_ui()

func _process(dt: float):
	if disposed: return
	if not activity._session_valid(): cancel(); return
	_camera_fit()
	follow = maxf(0, follow - dt)
	_pose_batter()
	_pose_coach()
	elapsed += dt
	match phase:
		"ready":
			if elapsed >= 1.0:
				phase = "pitch"
				elapsed = 0
				swung = false
				ball.visible = true
				zone.position = target(pitch)
				_update_ui()
		"pitch":
			ball.position = Vector3(0, 1.65, 25).lerp(target(pitch), elapsed / duration(pitch))
			ball.rotation = Vector3(-elapsed * 9.0, 0, .4)
			var left := duration(pitch) - elapsed
			ring_paint.set_shader_parameter("open", clampf(left / 1.5, 0.0, 1.0))
			ring_paint.set_shader_parameter("lit", 1.0 if absf(left) <= window() else 0.0)
			zone.visible = left < 1.6 and not swung
			if elapsed > duration(pitch) + window():
				if not swung: missed += 1
				zone.hide()
				ball.hide()
				phase = "rest"
				elapsed = 0
				_update_ui()
		"flight":
			ball.position += flight * dt
			flight.y -= 9.8 * dt
			if elapsed > 1.6:
				phase = "rest"
				elapsed = 0
				_update_ui()
		"rest":
			if elapsed > .9:
				pitch += 1
				_checkpoint()
				ball.visible = false
				if contacts >= required(): _results()
				else: begin()
		"results":
			if elapsed > 1.7: complete()

func _checkpoint(include_current := false):
	if activity._work_valid():
		activity.state().quests[activity.session.quest][activity.WORK_KEY] = {"version":1,"step":int(activity.session.step),"type":"batting","pitch":pitch + (1 if include_current and (phase in ["flight", "rest"] or phase == "pitch" and swung) else 0),"contacts":contacts,"score":score}
		activity.session.dirty = true

func _results():
	phase = "results"
	elapsed = 0
	var records: Dictionary = activity.state().get_or_add("batting_best", {})
	var best: Dictionary = records.get(activity.session.quest, {"contacts":0,"score":0})
	records[activity.session.quest] = {"contacts":maxi(contacts,int(best.contacts)),"score":maxi(score,int(best.score))}
	main.content.commit("")
	var p = return_state.get("player")
	if is_instance_valid(p) and is_instance_valid(p.rider_anim) and p.rider_anim.has_animation("cheer"): p.rider_anim.play("cheer", .2)
	for i in 3: get_tree().create_timer(i * .13).timeout.connect(func(): if is_instance_valid(self) and is_inside_tree() and is_instance_valid(activity): activity._play_tone([659.25, 783.99, 1046.5][i]))
	FX.stars(self, to_global(BOX + Vector3.UP * 2.3))
	FX.hearts(self, to_global(BOX + Vector3.UP * 2.1), 7)
	_update_ui()

func _update_ui():
	if not is_instance_valid(ui): return
	swing_button.visible = phase != "results"
	swing_button.disabled = phase != "pitch" or swung
	zone.visible = zone.visible and phase == "pitch"
	pips.queue_redraw()

func _hands_of(rigs: Array) -> RefCounted:
	if rigs.is_empty() or not is_instance_valid(rigs[0]): return null
	var work := HANDS.new()
	work.pace = 9.0
	work.attach(rigs[0])
	return work

# She waits with the bat over her back shoulder and turns into the swing, both hands on the handle.
func _pose_batter():
	var turn := sin((1.0 - follow / .48) * PI) if follow > 0.0 else 0.0
	bat.position.y = lerpf(1.24, target(pitch).y, minf(turn * 3.0, 1.0))
	bat.rotation = Vector3(0, lerpf(-1.2, 1.4, turn), lerpf(.95, 0.0, minf(turn * 3.0, 1.0)))
	var p = return_state.get("player")
	if not is_instance_valid(p): return
	p.global_transform = global_transform.orthonormalized() * Transform3D(Basis(Vector3.UP, STANCE + .8 * turn), BOX)
	if _batter_hands == null: return
	for i in 2: _batter_hands.reach(["L", "R"][i], bat.to_global(Vector3(GRIPS[i], 0, 0)), global_basis * Vector3(.8, -.2, -.5))

# The coach holds the ball before him, takes it back over his shoulder, and lets it go as the pitch begins.
func _pose_coach():
	if _coach_hands == null: return
	var at := Vector3.INF
	if phase == "ready": at = Vector3(.08, 1.16, -.34) if elapsed < .55 else Vector3(.42, 1.72, .22)
	elif phase == "pitch" and elapsed < .45: at = Vector3(.12, 1.3, -.62)
	if not at.is_finite():
		_coach_hands.rest()
		return
	_coach_hands.reach("L", coach.to_global(at), coach.global_basis * Vector3(0, .4, -.9))
	if phase == "ready": _coach_hands.reach("R", coach.to_global(Vector3(-.08, 1.16, -.34)), coach.global_basis * Vector3(.3, .5, -.8))
	else: _coach_hands.rest("R")

func _unit() -> float:
	var vp := get_viewport()
	return vp.get_visible_rect().size.x / maxf(float(vp.get_window().size.x), 1)

# The same cream pill as every other button hint of the game.
func _layout_ui():
	if not is_instance_valid(ui): return
	var u := _unit()
	var touch: bool = preload("res://ui/touch_controls.gd").wanted()
	swing_button.text = "Swing"
	var room := 0.0 if touch else 34.0 if preload("res://ui/input_prompts.gd").pad() else 78.0      # for the button in front of the word
	swing_button.add_theme_font_override("font", preload("res://ui/ui_fonts.gd").bold())
	swing_button.add_theme_font_size_override("font_size", roundi(22 * u))
	for state in ["normal", "hover", "pressed", "disabled"]:
		var pill := StyleBoxFlat.new()
		pill.bg_color = Color("fff3dc") if state != "disabled" else Color(1, .953, .863, .72)
		pill.set_corner_radius_all(roundi(27 * u))
		pill.content_margin_left = (26 + room) * u
		pill.content_margin_right = 26 * u
		pill.shadow_color = Color(0, 0, 0, .18)
		pill.shadow_size = roundi(5 * u)
		swing_button.add_theme_stylebox_override(state, pill)
	for state in ["font_color", "font_hover_color", "font_pressed_color", "font_disabled_color"]: swing_button.add_theme_color_override(state, Color("3b2618") if state != "font_disabled_color" else Color(.23, .15, .09, .6))
	swing_button.custom_minimum_size = Vector2(150, 54) * u
	swing_button.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	swing_button.grow_horizontal = Control.GROW_DIRECTION_BOTH
	swing_button.grow_vertical = Control.GROW_DIRECTION_BEGIN
	swing_button.offset_bottom = -34 * u
	swing_button.offset_top = swing_button.offset_bottom - 54 * u
	pips.queue_redraw()

func _draw_button():
	if preload("res://ui/touch_controls.gd").wanted(): return
	var u := _unit()
	var pad: bool = preload("res://ui/input_prompts.gd").pad()
	swing_button.draw_set_transform(Vector2(14, 27) * u, 0.0, Vector2.ONE * 1.1 * u)
	HUD.key_glyph(swing_button, Vector2(15 if pad else 33, 0), "pad" if pad else "kb", "A" if pad else "Space")

func _input(event: InputEvent):
	if disposed: return
	if (event is InputEventJoypadButton or event is InputEventJoypadMotion) and Engine.has_meta("coop_pads") and event.device in Engine.get_meta("coop_pads"):
		if main and main.get("coop"): main.coop._reconnect_member(event)
		get_viewport().set_input_as_handled()
		return
	var swing_press: bool = event is InputEventKey and event.pressed and not event.echo and event.keycode in [KEY_SPACE, KEY_ENTER]
	swing_press = swing_press or (event is InputEventJoypadButton and event.pressed and event.button_index in [JOY_BUTTON_A, JOY_BUTTON_X])
	if swing_press and phase in ["ready", "pitch", "flight", "rest"]:
		swing()
		get_viewport().set_input_as_handled()
	var exit_press: bool = event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE
	exit_press = exit_press or (event is InputEventJoypadButton and event.pressed and event.button_index == JOY_BUTTON_B)
	if exit_press:
		_close()
		get_viewport().set_input_as_handled()

func complete():
	if disposed or phase != "results" or contacts < required() or not activity._session_valid(): return
	var message := "That was fun. Mike will want to hear about it."
	cancel()
	activity._finish_activity(message)

func _close():
	if disposed: return
	_checkpoint(true)
	if activity._work_valid(): main.content.commit("")
	cancel()
	main.lifestyle.close_panel()

func cancel():
	if disposed: return
	_checkpoint(true)
	disposed = true
	if not return_state.is_empty() and is_instance_valid(return_state.player):
		var p = return_state.player
		if _batter_hands: _batter_hands.release()
		if _coach_hands: _coach_hands.release()
		TURN.look(p, Vector3.INF)
		p.global_transform = return_state.transform
		p.hold_clip = return_state.hold_clip
		var old_mode: String = return_state.get("mode", "walk")
		if old_mode != p.mode and old_mode in p.allowed: p.mode = old_mode
		p.parked = return_state.parked if is_instance_valid(main.lifestyle.panel) else false
		p.visible = return_state.visible
		p.velocity = return_state.velocity
		p.set_physics_process(return_state.physics)
		p.reset_physics_interpolation()
	if is_instance_valid(main) and is_instance_valid(main.env): main.env.frozen = frozen_before
	for node in suspended:
		if is_instance_valid(node):
			node.visible = suspended[node][0]
			node.process_mode = suspended[node][1]
	suspended.clear()
	if is_instance_valid(old_camera): old_camera.make_current()
	if is_instance_valid(activity.session_panel): activity.session_panel.visible = true
	if is_instance_valid(layer): layer.queue_free()
	queue_free()

func _exit_tree():
	# Parent/scene teardown may bypass the ordinary Close callback.
	if not disposed: cancel()
