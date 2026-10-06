extends Node3D
## Separate Compatibility-renderer browser slice. Distances between districts are curated to shorten the ride.

const FALLS := preload("res://assets/landmarks/falls_park.glb")
const LIBERTY := preload("res://assets/landmarks/liberty_bridge.glb")
const PEACE := preload("res://assets/landmarks/peace_center.glb")
const AURO := preload("res://assets/landmarks/unity_park_bridge.glb")
const SPINX := preload("res://assets/landmarks/unity_park_bridge_west.glb")
const HONOR := preload("res://assets/landmarks/unity_park_observation_tower.glb")
const RUSTY := preload("res://assets/landmarks/rusty_the_rabbit.glb")
const RIDER := preload("res://assets/rider.glb")
const BIKE := preload("res://assets/bike.glb")
const TITLE_IMAGE := preload("res://assets/ui/title.png")
const SCALE := 0.62
# Place the opening rider directly on the Falls Park trail, facing Liberty Bridge.
const SPAWN := Vector3(13.6, 0.1, 71.3)

var world: Node3D
var rider: CharacterBody3D
var camera: Camera3D
var ui: CanvasLayer
var title_screen: Control
var hud: Control
var pause_screen: Control
var playing := false
var paused := false
var bike_mode := false
var yaw := 0.0
var mouse_look := false
var touch_move := Vector2.ZERO
var touch_id := -1
var look_id := -1
var last_look := Vector2.ZERO
var jumping := false
var move_speed := 6.5
var banner: Label
var bike_visual: Node3D

func _ready() -> void:
	_build_ui()
	if "--webdemo-smoke" in OS.get_cmdline_user_args():
		call_deferred("_smoke_play")

func _smoke_play() -> void:
	await get_tree().process_frame
	_start_play()
	await get_tree().process_frame
	assert(playing and rider != null and world != null)
	print("WEB_DEMO_PLAY_OK")
	get_tree().quit()

func _build_ui() -> void:
	ui = CanvasLayer.new()
	ui.layer = 10
	ui.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(ui)
	title_screen = Control.new()
	title_screen.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	ui.add_child(title_screen)
	var art := TextureRect.new()
	art.texture = TITLE_IMAGE
	art.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	title_screen.add_child(art)
	var shade := ColorRect.new()
	shade.color = Color(0.035, 0.07, 0.065, 0.72)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	title_screen.add_child(shade)
	var panel := PanelContainer.new()
	panel.position = Vector2(56, 76)
	panel.custom_minimum_size = Vector2(450, 530)
	title_screen.add_child(panel)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 12)
	panel.add_child(column)
	var title := Label.new()
	title.text = "SWAMP RABBIT\nSURFERS"
	title.add_theme_font_size_override("font_size", 42)
	column.add_child(title)
	var subtitle := Label.new()
	subtitle.text = "Greenville, South Carolina"
	subtitle.add_theme_font_size_override("font_size", 20)
	column.add_child(subtitle)
	column.add_child(_line())
	column.add_child(_label("A condensed ride through Falls Park, RiverPlace and Unity Park."))
	column.add_child(_label("WASD move · right mouse drag look · Tab bike · Space jump · Esc pause"))
	column.add_child(_label("On phones: left side steers, right side looks, Jump button lifts."))
	var sensitivity_text := _label("Touch look sensitivity")
	column.add_child(sensitivity_text)
	var sensitivity := HSlider.new()
	sensitivity.min_value = 0.25
	sensitivity.max_value = 2.0
	sensitivity.step = 0.05
	sensitivity.value = _read_sensitivity()
	sensitivity.value_changed.connect(_write_sensitivity)
	column.add_child(sensitivity)
	var row := HBoxContainer.new()
	var play := Button.new()
	play.text = "PLAY"
	play.custom_minimum_size = Vector2(176, 52)
	play.pressed.connect(_start_play)
	row.add_child(play)
	var reset := Button.new()
	reset.text = "RESET SENSITIVITY"
	reset.pressed.connect(func(): sensitivity.value = 0.5; _write_sensitivity(0.5))
	row.add_child(reset)
	column.add_child(row)
	var pause_panel := PanelContainer.new()
	pause_panel.set_anchors_preset(Control.PRESET_CENTER)
	pause_panel.position = Vector2(-170, -120)
	pause_panel.custom_minimum_size = Vector2(340, 240)
	var pause_column := VBoxContainer.new()
	pause_column.add_child(_label("PAUSED"))
	var resume := Button.new()
	resume.text = "RESUME"
	resume.pressed.connect(_toggle_pause)
	pause_column.add_child(resume)
	var restart := Button.new()
	restart.text = "RESTART RIDE"
	restart.pressed.connect(_restart)
	pause_column.add_child(restart)
	var to_title := Button.new()
	to_title.text = "RETURN TO TITLE"
	to_title.pressed.connect(_return_title)
	pause_column.add_child(to_title)
	pause_panel.add_child(pause_column)
	pause_panel.visible = false
	ui.add_child(pause_panel)
	pause_screen = pause_panel

func _line() -> HSeparator:
	return HSeparator.new()

func _label(value: String) -> Label:
	var l := Label.new()
	l.text = value
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return l

func _read_sensitivity() -> float:
	var path := "user://web_demo_settings.json"
	if not FileAccess.file_exists(path): return 0.5
	var d = JSON.parse_string(FileAccess.get_file_as_string(path))
	return clampf(float(d.get("touch_sensitivity", 0.5)), 0.25, 2.0) if d is Dictionary else 0.5

func _write_sensitivity(value: float) -> void:
	var file := FileAccess.open("user://web_demo_settings.json", FileAccess.WRITE)
	if file: file.store_string(JSON.stringify({"touch_sensitivity": clampf(value, 0.25, 2.0)}))

func _start_play() -> void:
	if playing: return
	playing = true
	title_screen.visible = false
	_build_world()
	_build_player()
	_build_hud()
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func _world_point(x: float, z: float, y := 0.0) -> Vector3:
	return Vector3(x * SCALE, y, z * SCALE)

func _build_world() -> void:
	world = Node3D.new()
	world.name = "FallsRiverplaceUnitySlice"
	add_child(world)
	var env := WorldEnvironment.new()
	var environment := Environment.new()
	environment.background_mode = Environment.BG_SKY
	environment.sky = Sky.new()
	environment.sky.sky_material = ProceduralSkyMaterial.new()
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color("#bdc9bb")
	environment.ambient_light_energy = 0.8
	env.environment = environment
	world.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-48, -32, 0)
	sun.light_energy = 1.25
	world.add_child(sun)
	# The compacted map keeps the actual local landmarks and folds the travel distances between them.
	_box("regional ground", Vector3(-330, -0.45, -215), Vector3(1000, 0.5, 940), Color("#738653"), true)
	# Falls Park and Liberty Bridge share the same ground datum; elevating the
	# imported park mesh makes its broad lawn read as a floating canopy.
	_add_mesh("Falls Park on the Reedy", FALLS, _world_point(0, 95.6), 172.0)
	_add_mesh("Liberty Bridge", LIBERTY, _world_point(0, 95.6, 0), 172.0)
	_add_mesh("Peace Center", PEACE, _world_point(-52.9, -230.2, 0), -21.3)
	_add_mesh("Auro Bridge", AURO, _world_point(-1033.9, -644.9, 0), -331.2)
	_add_mesh("Spinx Bridge", SPINX, _world_point(-1162.6, -786.1, 0), -310.4)
	_add_mesh("Honor Tower", HONOR, _world_point(-1129.8, -607.1, 0), -218.3)
	_add_mesh("Rusty the Rabbit", RUSTY, _world_point(-1301.3, -955.2, 0), -34.7)
	_add_river()
	_add_paths()
	_add_falls_foliage()
	_add_riverplace()
	_add_unity_green()
	_add_label("FALLS PARK", _world_point(0, 170, 18))
	_add_label("RIVERPLACE", _world_point(-100, -245, 22))
	_add_label("UNITY PARK", _world_point(-1110, -690, 25))

func _add_mesh(label: String, scene: PackedScene, position: Vector3, heading: float) -> void:
	var node := scene.instantiate() as Node3D
	node.name = label
	node.position = position
	node.rotation.y = deg_to_rad(heading)
	world.add_child(node)

func _add_river() -> void:
	var course := [[-1120.0, -760.0], [-940.0, -675.0], [-760.0, -545.0], [-590.0, -420.0], [-425.0, -330.0], [-270.0, -275.0], [-130.0, -180.0], [-60.0, -55.0], [0.0, 75.0], [0.0, 150.0]]
	for i in range(course.size() - 1):
		var a := _world_point(course[i][0], course[i][1], 0.0)
		var b := _world_point(course[i + 1][0], course[i + 1][1], 0.0)
		var middle := (a + b) * 0.5
		var delta := b - a
		_box("Reedy River", middle + Vector3.UP * 0.01, Vector3(23, 0.08, delta.length()), Color("#347f86"), false, atan2(delta.x, delta.z))

func _add_paths() -> void:
	var line := [[-1125.0, -770.0], [-970.0, -660.0], [-800.0, -530.0], [-620.0, -415.0], [-450.0, -328.0], [-290.0, -260.0], [-150.0, -170.0], [-68.0, -54.0], [-55.0, 75.0], [-100.0, 170.0], [-15.0, 170.0], [35.0, 95.0], [60.0, 133.0]]
	for i in range(line.size() - 1):
		var a := _world_point(line[i][0], line[i][1], 0.0) + Vector3.UP * 0.04
		var b := _world_point(line[i + 1][0], line[i + 1][1], 0.0) + Vector3.UP * 0.04
		var mid := (a + b) * 0.5
		var delta := b - a
		_box("Swamp Rabbit Trail", mid, Vector3(7.0, 0.12, delta.length()), Color("#d5c59f"), false, atan2(delta.x, delta.z))
	# A branch crosses downtown's riverfront and loops through the parks.
	for road in [[Vector3(-90, 0.04, -245), Vector3(180, 0.12, 8)], [Vector3(-190, 0.04, -335), Vector3(280, 0.12, 8)],
		[Vector3(-175, 0.04, -275), Vector3(8, 0.12, 130)], [Vector3(-105, 0.04, -315), Vector3(8, 0.12, 125)]]:
		_box("RiverPlace promenade", Vector3(road[0].x * SCALE, road[0].y, road[0].z * SCALE), Vector3(road[1].x * SCALE, road[1].y, road[1].z * SCALE), Color("#afa98f"), false)

func _add_falls_foliage() -> void:
	# Small shared primitive meshes keep the opening park from reading as an empty plane.
	var trunk_mesh := CylinderMesh.new()
	trunk_mesh.top_radius = 0.20
	trunk_mesh.bottom_radius = 0.32
	trunk_mesh.height = 3.1
	trunk_mesh.radial_segments = 6
	var crown_mesh := SphereMesh.new()
	crown_mesh.radius = 2.0
	crown_mesh.height = 4.0
	crown_mesh.radial_segments = 7
	crown_mesh.rings = 4
	var trunk_mat := _material(Color("#65513a"))
	var crown_mat := _material(Color("#426d43"))
	var crowns := [Vector2(34, 123), Vector2(10, 107), Vector2(35, 121), Vector2(55, 107),
		Vector2(2, 145), Vector2(49, 151), Vector2(-28, 137), Vector2(83, 126)]
	for i in crowns.size():
		var p := _world_point(crowns[i].x, crowns[i].y)
		var trunk := MeshInstance3D.new()
		trunk.mesh = trunk_mesh
		trunk.position = p + Vector3.UP * 1.55
		trunk.material_override = trunk_mat
		world.add_child(trunk)
		var crown := MeshInstance3D.new()
		crown.mesh = crown_mesh
		crown.position = p + Vector3.UP * (4.1 + float(i % 3) * 0.25)
		crown.scale = Vector3(1.0 + float(i % 2) * 0.18, 1.0 + float(i % 3) * 0.08, 1.0)
		crown.material_override = crown_mat
		world.add_child(crown)
	# A few low shrubs add park detail along the verge without obstructing the ride line.
	var shrub := SphereMesh.new()
	shrub.radius = 0.9
	shrub.height = 1.5
	shrub.radial_segments = 7
	shrub.rings = 3
	var shrub_mat := _material(Color("#587849"))
	for p2 in [Vector2(4, 126), Vector2(62, 116), Vector2(-17, 155), Vector2(74, 143)]:
		var plant := MeshInstance3D.new()
		plant.mesh = shrub
		plant.position = _world_point(p2.x, p2.y, 0.72)
		plant.material_override = shrub_mat
		world.add_child(plant)

func _add_riverplace() -> void:
	# RiverPlace's terraced plaza and fountain bowls sit beside the modeled Peace Center and the river.
	var center := _world_point(-105, -278)
	for i in 4:
		var step := i * 1.15
		_box("RiverPlace terrace", center + Vector3(0, step * 0.5, float(i) * 3.4), Vector3(46 - i * 4, maxf(step, 0.4), 3.8), Color("#c7bda3"), false)
	for x in [-13.0, 0.0, 13.0]:
		var basin := MeshInstance3D.new()
		var ring := CylinderMesh.new()
		ring.top_radius = 2.3
		ring.bottom_radius = 2.3
		ring.height = 0.22
		basin.mesh = ring
		basin.position = center + Vector3(x, 0.16, -9.0)
		basin.material_override = _material(Color("#4c9291"))
		world.add_child(basin)
		var fountain := MeshInstance3D.new()
		var column := CylinderMesh.new()
		column.top_radius = 0.22
		column.bottom_radius = 0.45
		column.height = 2.4
		fountain.mesh = column
		fountain.position = center + Vector3(x, 1.25, -9.0)
		fountain.material_override = _material(Color("#a3aa9d"))
		world.add_child(fountain)

func _add_unity_green() -> void:
	var center := _world_point(-1088.7, -736.1)
	_box("Unity Park open lawn", center + Vector3.UP * 0.06, Vector3(230, 0.12, 180), Color("#729458"), false)
	for i in 6:
		var x := -80.0 + float(i) * 28.0
		_box("Unity Park walk", center + Vector3(x * SCALE, 0.14, 12), Vector3(7 * SCALE, 0.16, 125 * SCALE), Color("#d8c99f"), false)
	for x in [-27.0, 27.0]:
		var tree := MeshInstance3D.new()
		var crown := SphereMesh.new()
		crown.radius = 5.0
		crown.height = 10.0
		tree.mesh = crown
		tree.position = center + Vector3(x * SCALE, 5, -35)
		tree.material_override = _material(Color("#466b41"))
		world.add_child(tree)

func _add_label(text: String, at: Vector3) -> void:
	var label := Label3D.new()
	label.text = text
	label.position = at
	label.font_size = 48
	label.pixel_size = 0.006
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.modulate = Color("#f2e8c7")
	world.add_child(label)

func _material(color: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = 0.94
	return m

func _box(label: String, at: Vector3, size: Vector3, color: Color, collision := false, rotation := 0.0) -> void:
	var mesh := BoxMesh.new()
	mesh.size = size
	var node := MeshInstance3D.new()
	node.name = label
	node.mesh = mesh
	node.position = at
	node.rotation.y = rotation
	node.material_override = _material(color)
	world.add_child(node)
	if collision:
		var body := StaticBody3D.new()
		body.position = at
		body.rotation.y = rotation
		var shape := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = size
		shape.shape = box
		body.add_child(shape)
		world.add_child(body)

func _build_player() -> void:
	rider = CharacterBody3D.new()
	rider.name = "BrowserRider"
	rider.position = SPAWN
	var collision := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.42
	capsule.height = 1.9
	collision.shape = capsule
	collision.position.y = 0.95
	rider.add_child(collision)
	var torso := MeshInstance3D.new()
	torso.name = "RiderVisual"
	var avatar := RIDER.instantiate() as Node3D
	avatar.scale = Vector3.ONE * 1.0
	torso.add_child(avatar)
	rider.add_child(torso)
	bike_visual = BIKE.instantiate() as Node3D
	bike_visual.position = Vector3(0, 0.05, 0.12)
	bike_visual.visible = false
	rider.add_child(bike_visual)
	var camera_pivot := Node3D.new()
	camera_pivot.name = "CameraPivot"
	rider.add_child(camera_pivot)
	camera = Camera3D.new()
	camera.position = Vector3(0, 3.0, 8.0)
	camera.fov = 67
	camera_pivot.add_child(camera)
	camera.current = true
	world.add_child(rider)

func _build_hud() -> void:
	hud = Control.new()
	hud.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	ui.add_child(hud)
	var info := Label.new()
	info.name = "District"
	info.text = "FALLS PARK"
	info.position = Vector2(24, 20)
	info.add_theme_font_size_override("font_size", 21)
	hud.add_child(info)
	var hint := Label.new()
	hint.text = "WASD ride · Shift sprint · Tab bike · Esc pause"
	hint.position = Vector2(24, 52)
	hint.add_theme_font_size_override("font_size", 14)
	hud.add_child(hint)
	var pause := Button.new()
	pause.text = "PAUSE"
	pause.position = Vector2(-118, 18)
	pause.anchor_left = 1.0
	pause.anchor_right = 1.0
	pause.size = Vector2(96, 42)
	pause.pressed.connect(_toggle_pause)
	hud.add_child(pause)
	var jump := Button.new()
	jump.text = "JUMP"
	jump.position = Vector2(-140, -90)
	jump.anchor_left = 1.0
	jump.anchor_right = 1.0
	jump.anchor_top = 1.0
	jump.anchor_bottom = 1.0
	jump.size = Vector2(110, 64)
	jump.button_down.connect(func(): jumping = true)
	jump.button_up.connect(func(): jumping = false)
	jump.set_meta("mobile_only", true)
	hud.add_child(jump)
	var touch_hint := Label.new()
	touch_hint.text = "STEER"
	touch_hint.position = Vector2(34, -98)
	touch_hint.anchor_top = 1.0
	touch_hint.anchor_bottom = 1.0
	touch_hint.add_theme_font_size_override("font_size", 12)
	touch_hint.set_meta("mobile_only", true)
	hud.add_child(touch_hint)
	var bike := Button.new()
	bike.text = "WALK / BIKE"
	bike.position = Vector2(-152, -164)
	bike.anchor_left = 1.0
	bike.anchor_right = 1.0
	bike.anchor_top = 1.0
	bike.anchor_bottom = 1.0
	bike.size = Vector2(122, 54)
	bike.pressed.connect(func(): bike_mode = not bike_mode)
	bike.set_meta("mobile_only", true)
	hud.add_child(bike)
	_set_touch_visibility()
	banner = info

func _set_touch_visibility() -> void:
	var touchscreen := DisplayServer.is_touchscreen_available() or OS.has_feature("web_android") or OS.has_feature("web_ios")
	if hud:
		for child in hud.get_children():
			if child.has_meta("mobile_only"): child.visible = touchscreen

func _input(event: InputEvent) -> void:
	if not playing or paused: return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_RIGHT:
		mouse_look = event.pressed
		if event.pressed: Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	elif event is InputEventMouseMotion and mouse_look:
		yaw -= event.relative.x * 0.003
	elif event is InputEventScreenTouch:
		if event.pressed:
			if event.position.x < get_viewport().get_visible_rect().size.x * 0.43 and touch_id < 0:
				touch_id = event.index
				touch_move = Vector2.ZERO
			elif look_id < 0:
				look_id = event.index
				last_look = event.position
		else:
			if event.index == touch_id:
				touch_id = -1
				touch_move = Vector2.ZERO
			if event.index == look_id: look_id = -1
	elif event is InputEventScreenDrag:
		if event.index == touch_id:
			var size := get_viewport().get_visible_rect().size
			var center := Vector2(size.x * 0.20, size.y * 0.79)
			touch_move = ((event.position - center) / 72.0).limit_length(1.0)
		elif event.index == look_id:
			yaw -= (event.position.x - last_look.x) * 0.004 * _read_sensitivity()
			last_look = event.position
	elif event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_ESCAPE: _toggle_pause()
		elif event.keycode == KEY_TAB: bike_mode = not bike_mode

func _physics_process(dt: float) -> void:
	if not playing or paused or rider == null: return
	var x := Input.get_action_strength("move_right") - Input.get_action_strength("move_left") + touch_move.x
	var z := Input.get_action_strength("move_back") - Input.get_action_strength("move_forward") + touch_move.y
	var direction := Vector3(x, 0.0, z).limit_length(1.0).rotated(Vector3.UP, yaw)
	var speed := 13.0 if bike_mode else 7.0
	if Input.is_key_pressed(KEY_SHIFT): speed *= 1.35
	if bike_visual: bike_visual.visible = bike_mode
	rider.velocity.x = move_toward(rider.velocity.x, direction.x * speed, 16.0 * dt)
	rider.velocity.z = move_toward(rider.velocity.z, direction.z * speed, 16.0 * dt)
	if rider.is_on_floor() and (jumping or Input.is_action_just_pressed("jump")): rider.velocity.y = 8.0
	rider.velocity.y -= 24.0 * dt
	rider.move_and_slide()
	rider.position.x = clampf(rider.position.x, -820.0, 90.0)
	rider.position.z = clampf(rider.position.z, -640.0, 120.0)
	if rider.position.y < -10.0:
		rider.position = SPAWN
		rider.velocity = Vector3.ZERO
	rider.rotation.y = yaw
	var camera_want := rider.global_position + Vector3(0, 3.2, 8.5).rotated(Vector3.UP, yaw)
	camera.global_position = camera.global_position.lerp(camera_want, 1.0 - exp(-7.0 * dt))
	camera.look_at(rider.global_position + Vector3(0, 1.15, 0), Vector3.UP)
	banner.text = _district_name(rider.global_position)

func _district_name(pos: Vector3) -> String:
	var real_x := pos.x / SCALE
	var real_z := pos.z / SCALE
	if real_x < -820: return "UNITY PARK · HONOR TOWER"
	if real_z < -330: return "SWAMP RABBIT TRAIL"
	if real_z < -115: return "RIVERPLACE · PEACE CENTER"
	return "FALLS PARK · LIBERTY BRIDGE"

func _toggle_pause() -> void:
	if not playing: return
	paused = not paused
	get_tree().paused = paused
	pause_screen.visible = paused
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if paused else Input.MOUSE_MODE_CAPTURED

func _restart() -> void:
	get_tree().paused = false
	paused = false
	pause_screen.visible = false
	rider.position = SPAWN
	rider.velocity = Vector3.ZERO
	bike_mode = false
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func _return_title() -> void:
	get_tree().paused = false
	paused = false
	playing = false
	if world: world.queue_free()
	if hud: hud.queue_free()
	rider = null
	world = null
	title_screen.visible = true
	pause_screen.visible = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
