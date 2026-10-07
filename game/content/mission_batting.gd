extends Node3D
# Fictional community practice at the existing stadium. No native input-map edits.
const TOTAL := 10
const REQUIRED := 4  # Easy (2.17); required() is the live goal (b39 difficulty: 4 / 5 / 6)
const DIFF = preload("res://content/difficulty.gd")
const WINDOW := 0.24
var activity: Node

func required() -> int:
	return DIFF.batting_contacts(main if main else (activity.main if activity else null))

static func _word(n: int) -> String:
	return ["zero", "one", "two", "three", "four", "five", "six", "seven", "eight", "nine", "ten"][clampi(n, 0, 10)]
var main: Node
var pitch := 0
var contacts := 0
var score := 0
var phase := "intro"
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
var arms: Array[MeshInstance3D] = []
var hands: Array[MeshInstance3D] = []
var shoulders: Array[Vector3] = []
var zone: MeshInstance3D
var layer: CanvasLayer
var ui: Control
var top_panel: PanelContainer
var bottom_panel: PanelContainer
var title: Label
var feedback: Label
var timing: ProgressBar
var timing_window: ColorRect
var controls_label: Label
var swing_button: Button
var start_button: Button
var close_button: Button
var complete_button: Button
var cheers: AudioStreamPlayer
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
		return_state = {"player":p,"parked":p.parked,"physics":p.is_physics_processing(),"visible":p.visible,"velocity":p.velocity}
		p.parked = true
		p.set_physics_process(false)
		p.visible = false
	activity.session_panel.visible = false
	var saved: Dictionary = activity.session.get("saved", {})
	pitch = clampi(int(saved.get("pitch", 0)), 0, TOTAL)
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
	if pitch == TOTAL: _results()
	_update_ui()

func _mesh(mesh: Mesh, at: Vector3, color: Color) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.position = at
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	node.material_override = material
	add_child(node)
	return node

func _build_scene():
	var pitcher_body := CapsuleMesh.new()
	pitcher_body.radius = .24
	pitcher_body.height = .95
	_mesh(pitcher_body, Vector3(0,.85,24.5), Color("ccd5cf"))
	var pitcher_head := SphereMesh.new()
	pitcher_head.radius = .18
	pitcher_head.height = .36
	_mesh(pitcher_head, Vector3(0,1.5,24.5), Color("e2b991"))
	var sphere := SphereMesh.new()
	sphere.radius = 0.23
	sphere.height = 0.46
	sphere.radial_segments = 12
	sphere.rings = 6
	ball = _mesh(sphere, Vector3(0, 1.3, 25), Color("fff6da"))
	ball.visible = false
	var ring := TorusMesh.new()
	ring.inner_radius = 0.58
	ring.outer_radius = 0.66
	zone = _mesh(ring, Vector3(0, 1.3, 42), Color("f5cf6d"))
	zone.rotation.x = PI / 2
	bat = Node3D.new()
	bat.position = Vector3(-.8, 1.3, 42.1)
	add_child(bat)
	var shaft := CylinderMesh.new()
	shaft.top_radius = 0.09
	shaft.bottom_radius = 0.045
	shaft.height = 1.6
	var wood := _mesh(shaft, Vector3.ZERO, Color("dfaa70"))
	remove_child(wood)
	bat.add_child(wood)
	wood.position = Vector3(.7, 0, 0)
	wood.rotation.z = PI / 2
	bat.rotation.y = -1.2
	# A lightweight practice partner makes the bat's stance readable.
	var torso := CapsuleMesh.new()
	torso.radius = .25
	torso.height = .9
	_mesh(torso, Vector3(-1.15, .95, 42.3), Color("38666c"))
	var head := SphereMesh.new()
	head.radius = .19
	head.height = .38
	_mesh(head, Vector3(-1.15, 1.6, 42.3), Color("e2b991"))
	for x in [-1.32, -.98]:
		var leg := CylinderMesh.new()
		leg.top_radius = .09
		leg.bottom_radius = .08
		leg.height = .55
		_mesh(leg, Vector3(x, .28, 42.3), Color("ccd5cf"))
	var cap := SphereMesh.new()
	cap.radius = .21
	cap.height = .22
	_mesh(cap, Vector3(-1.15, 1.74, 42.3), Color("38666c"))
	var brim := BoxMesh.new()
	brim.size = Vector3(.32,.04,.27)
	_mesh(brim, Vector3(-1.15,1.72,42.12), Color("38666c"))
	for offset in [-.08,.08]:
		var arm := CapsuleMesh.new()
		arm.radius = .07
		arm.height = .48
		var upper := _mesh(arm, Vector3(-1.0,1.22,42.22+offset), Color("e2b991"))
		upper.rotation.z = -.8
		arms.append(upper)
		shoulders.append(Vector3(-1.1,1.32,42.3+offset*2))
		var hand := SphereMesh.new()
		hand.radius = .08
		hand.height = .16
		var grip := _mesh(hand, Vector3.ZERO, Color("e2b991"))
		remove_child(grip)
		bat.add_child(grip)
		grip.position.x = .08 + offset
		hands.append(grip)
	camera = Camera3D.new()
	camera.fov = 62
	camera.near = .5
	camera.far = 220
	add_child(camera)
	var environment := Environment.new()
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Color("8daab5")
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color("fff0d5")
	environment.ambient_light_energy = .85
	camera.environment = environment
	_camera_fit()
	camera.make_current()
	cheers = AudioStreamPlayer.new()
	cheers.stream = load("res://assets/v2/audio/crowd_stadium.ogg")
	cheers.bus = "SFX" if AudioServer.get_bus_index("SFX") >= 0 else "Master"
	cheers.volume_db = -18
	add_child(cheers)

func _camera_fit():
	var portrait := get_viewport().get_visible_rect().size.y > get_viewport().get_visible_rect().size.x
	camera.position = Vector3(0, 5, 53) if portrait else Vector3(4, 4, 51)
	camera.look_at(to_global(Vector3(0, 1.2, 33)), global_basis.y)

func _label(parent: Node, value: String, size := 22) -> Label:
	var label := Label.new()
	label.text = value
	label.set_meta("batting_font", size)
	label.add_theme_font_size_override("font_size", size)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	parent.add_child(label)
	return label

func _button(parent: Node, value: String, callback: Callable) -> Button:
	var button := Button.new()
	button.text = value
	button.custom_minimum_size.y = 52
	button.pressed.connect(callback)
	parent.add_child(button)
	return button

func _build_ui():
	layer = CanvasLayer.new()
	layer.layer = 35
	add_child(layer)
	ui = Control.new()
	ui.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	ui.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui.theme = preload("res://ui/menus.gd").make_theme()
	layer.add_child(ui)
	var top := PanelContainer.new()
	top_panel = top
	top.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	top.offset_left = 12
	top.offset_right = -12
	top.offset_top = 12
	ui.add_child(top)
	var head := VBoxContainer.new()
	top.add_child(head)
	title = _label(head, "Fluor Field · Community batting", 24)
	feedback = _label(head, "Watch the ball approach the gold ring. Swing once as it arrives.\nTen pitches · %s contacts to finish. First three pitches are slow." % _word(required()), 19)
	var bottom := PanelContainer.new()
	bottom_panel = bottom
	bottom.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	bottom.offset_left = 12
	bottom.offset_right = -12
	bottom.offset_top = -228
	bottom.offset_bottom = -12
	ui.add_child(bottom)
	var actions := VBoxContainer.new()
	actions.add_theme_constant_override("separation", 5)
	bottom.add_child(actions)
	timing = ProgressBar.new()
	timing.max_value = 1
	timing.show_percentage = false
	timing.custom_minimum_size.y = 16
	actions.add_child(timing)
	timing_window = ColorRect.new()
	timing_window.color = Color(1, .78, .25, .4)
	timing_window.mouse_filter = Control.MOUSE_FILTER_IGNORE
	timing_window.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	timing.add_child(timing_window)
	controls_label = _label(actions, "", 17)
	swing_button = _button(actions, "Swing", swing)
	start_button = _button(actions, "Begin practice", begin)
	complete_button = _button(actions, "Continue mission", complete)
	complete_button.visible = false
	close_button = _button(actions, "Save & close" if not activity.session.practice else "Close practice", _close)
	get_viewport().size_changed.connect(_layout_ui)
	_layout_ui()
	start_button.grab_focus()

func duration(index: int) -> float:
	return [2.6, 2.6, 2.4, 2.15, 1.9, 2.3, 1.8, 2.05, 1.7, 2.2][clampi(index, 0, 9)]

func target(index: int) -> Vector3:
	return Vector3([0.0, 0.0, 0.0, -.32, .3, -.22, .35, 0.0, -.3, .2][clampi(index, 0, 9)], [1.3, 1.3, 1.3, 1.1, 1.65, 1.5, 1.15, 1.75, 1.25, 1.5][clampi(index, 0, 9)], 42)

func begin():
	if disposed or not activity._session_valid(): return
	if phase == "results":
		pitch = 0
		contacts = 0
		score = 0
	phase = "ready"
	elapsed = 0
	swung = false
	feedback.text = "Pitch %d · watch the windup…" % (pitch + 1)
	_update_ui()

func swing():
	if disposed or phase != "pitch" or swung or not activity._session_valid(): return
	swung = true
	follow = .48
	var error := elapsed - duration(pitch)
	if absf(error) <= WINDOW:
		contacts += 1
		var points := roundi(100 * (1.0 - .55 * absf(error) / WINDOW))
		score += points
		flight = Vector3((pitch % 3 - 1) * 8.0, 12 + points * .04, -22 - points * .12)
		phase = "flight"
		elapsed = 0
		feedback.text = ("Sweet spot!" if absf(error) < .08 else "Contact!") + "  +%d · watch it fly" % points
		cheers.play()
	else:
		feedback.text = "Early swing — wait for the gold ring." if error < 0 else "Late swing — try a little sooner."
	_checkpoint(true)
	_update_ui()

func _process(dt: float):
	if disposed: return
	if not activity._session_valid(): cancel(); return
	_camera_fit()
	bat.position.y = target(pitch).y
	follow = maxf(0, follow - dt)
	bat.rotation.y = lerpf(-1.2, 1.4, sin((1.0 - follow / .48) * PI)) if follow > 0 else -1.2
	_pose_batter()
	elapsed += dt
	match phase:
		"ready":
			if elapsed >= 1.0:
				phase = "pitch"
				elapsed = 0
				swung = false
				ball.visible = true
				zone.position = target(pitch)
				feedback.text = "Watch the ball · swing at the gold ring"
				_update_ui()
		"pitch":
			ball.position = Vector3(0, 1.65, 25).lerp(target(pitch), elapsed / duration(pitch))
			timing.value = minf(1, elapsed / (duration(pitch) + WINDOW))
			zone.material_override.albedo_color = Color("80ffc1") if absf(elapsed - duration(pitch)) <= WINDOW else Color("f5cf6d")
			if elapsed > duration(pitch) + WINDOW:
				if not swung: feedback.text = "No swing — next time, press Swing at the ring."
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
				if pitch >= TOTAL: _results()
				else: begin()

func _checkpoint(include_current := false):
	if activity._work_valid():
		activity.state().quests[activity.session.quest][activity.WORK_KEY] = {"version":1,"step":int(activity.session.step),"type":"batting","pitch":mini(TOTAL, pitch + (1 if include_current and (phase in ["flight", "rest"] or phase == "pitch" and swung) else 0)),"contacts":contacts,"score":score}
		activity.session.dirty = true

func _results():
	phase = "results"
	var records: Dictionary = activity.state().get_or_add("batting_best", {})
	var best: Dictionary = records.get(activity.session.quest, {"contacts":0,"score":0})
	records[activity.session.quest] = {"contacts":maxi(contacts,int(best.contacts)),"score":maxi(score,int(best.score))}
	main.content.commit("")
	var medal := "Gold" if score >= 700 else "Silver" if score >= 450 else "Bronze" if contacts >= required() else "Practice"
	feedback.text = "%s · %d/%d contacts · %d points\n%s" % [medal, contacts, TOTAL, score, "Community practice complete!" if contacts >= required() else "%s contacts finish the session. Try again at your pace." % _word(required()).capitalize()] + "\nPersonal best: %d points" % int(records[activity.session.quest].score)
	_update_ui()
	if contacts >= required(): complete_button.grab_focus()
	else: start_button.grab_focus()

func _update_ui():
	if not is_instance_valid(ui): return
	title.text = "Fluor Field · %d/%d pitches · %d/%d contacts" % [pitch, TOTAL, contacts, required()]
	swing_button.visible = phase in ["ready", "pitch", "flight", "rest"]
	swing_button.disabled = phase != "pitch" or swung
	start_button.visible = phase in ["intro", "results"]
	start_button.text = "Try again" if phase == "results" else "Resume practice" if pitch > 0 else "Begin practice"
	complete_button.visible = phase == "results" and contacts >= required()
	timing_window.anchor_left = (duration(pitch) - WINDOW) / (duration(pitch) + WINDOW)
	_layout_ui()
	controls_label.text = "Tap Swing · gold band = contact" if preload("res://ui/touch_controls.gd").wanted() else "A: Swing · gold band = contact" if ControllerUI.pad_active else "Space / Enter: Swing · gold band = contact"



func _pose_batter():
	for i in arms.size():
		var grip_at: Vector3 = bat.transform * hands[i].position
		var reach := grip_at - shoulders[i]
		arms[i].position = (grip_at + shoulders[i]) * .5
		arms[i].quaternion = Quaternion(Vector3.UP, reach.normalized())
		arms[i].scale.y = maxf(.1, reach.length() / .48)

func _layout_ui():
	if not is_instance_valid(ui): return
	var vp := get_viewport()
	var unit: float = vp.get_visible_rect().size.x / maxf(float(vp.get_window().size.x), 1)
	for label in ui.find_children("*", "Label", true, false):
		label.add_theme_font_size_override("font_size", roundi(float(label.get_meta("batting_font", 19)) * unit))
	for button in [swing_button,start_button,complete_button,close_button]:
		button.custom_minimum_size.y = 52 * unit
		button.add_theme_font_size_override("font_size", roundi(20 * unit))
	for panel in [top_panel,bottom_panel]:
		panel.offset_left = 12 * unit
		panel.offset_right = -12 * unit
	top_panel.offset_top = 12 * unit
	bottom_panel.offset_top = -(248 if phase == "results" else 190) * unit
	bottom_panel.offset_bottom = -12 * unit
	timing.custom_minimum_size.y = 16 * unit

func _input(event: InputEvent):
	if disposed: return
	var swing_press: bool = event is InputEventKey and event.pressed and not event.echo and event.keycode in [KEY_SPACE, KEY_ENTER]
	swing_press = swing_press or (event is InputEventJoypadButton and event.pressed and event.button_index == JOY_BUTTON_A)
	if swing_press and phase == "intro":
		begin()
		get_viewport().set_input_as_handled()
		return
	if swing_press and phase == "results" and get_viewport().gui_get_focus_owner() == complete_button:
		complete()
		get_viewport().set_input_as_handled()
		return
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
	var message := "Ten batting pitches finished: %d contacts, %d skill points." % [contacts, score]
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
		p.parked = return_state.parked if is_instance_valid(main.lifestyle.panel) else false
		p.visible = return_state.visible
		p.velocity = return_state.velocity
		p.set_physics_process(return_state.physics)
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
