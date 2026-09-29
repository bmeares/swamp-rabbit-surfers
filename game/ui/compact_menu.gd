extends CanvasLayer
## Compact-play menu using the established Greenville title palette and typography.

signal play_requested
signal quality_changed(level: String)

const MENUS = preload("res://ui/menus.gd")
const TOUCH = preload("res://ui/touch_controls.gd")
const TITLE_IMAGE = preload("res://ui/loading/unity_reedy_spring.png")
var visual = MENUS.new()
var root: Control
var settings_open := false

func _ready() -> void:
	_apply_master_volume(float(_settings().get("compact_master", 1.0)))

func _exit_tree() -> void:
	if is_instance_valid(visual):
		visual.free()

func _init() -> void:
	layer = 10
	process_mode = Node.PROCESS_MODE_ALWAYS

func show_title() -> void:
	_clear()
	root = _page()
	var column := _column()
	column.add_child(visual._label("Swamp Rabbit\nSurfers", "TitleLabel"))
	column.add_child(visual._label("Greenville, South Carolina"))
	column.add_child(_spacer(4))
	column.add_child(visual._rule(280))
	column.add_child(_spacer(12))
	column.add_child(visual._button("Play", func(): play_requested.emit()))
	var panel := _settings_panel()
	panel.name = "SettingsPanel"
	panel.visible = false
	panel.anchor_top = 0.12
	panel.anchor_bottom = 1.0
	panel.offset_left = 520
	panel.offset_right = 860
	panel.offset_bottom = -52
	column.add_child(visual._button("Settings", func(): panel.visible = not panel.visible))
	column.add_child(visual._button("Quit", func(): get_tree().quit()))
	root.add_child(column)
	root.add_child(panel)
	root.add_child(visual._version())
	add_child(root)
	column.get_node("Play").grab_focus()

func show_pause(resume: Callable, quit_to_title: Callable, restart: Callable = Callable()) -> void:
	_clear()
	root = _page()
	var panel := PanelContainer.new()
	panel.anchor_bottom = 1.0
	panel.offset_left = 72
	panel.offset_right = 532
	panel.offset_top = 36
	panel.offset_bottom = -36
	var sc := ScrollContainer.new()
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 8)
	column.add_child(visual._label("Paused", "Heading"))
	column.add_child(visual._rule(260))
	column.add_child(visual._button("Resume", func(): resume.call()))
	if restart.is_valid():
		column.add_child(visual._button("Restart", func(): restart.call()))
	column.add_child(_sensitivity())
	column.add_child(visual._button("Quit to title", func(): quit_to_title.call()))
	sc.add_child(column)
	panel.add_child(sc)
	root.add_child(panel)
	add_child(root)
	column.get_node("Resume").grab_focus()

func configure(_play: Callable = Callable(), _settings: Callable = Callable()) -> void:
	# Compatibility hook for compact_main; title actions are exposed by play_requested.
	pass

func _clear() -> void:
	if root:
		root.queue_free()
	root = null

func _page() -> Control:
	var page := Control.new()
	page.set_anchors_preset(Control.PRESET_FULL_RECT)
	page.theme = MENUS.make_theme()
	var image := TextureRect.new()
	image.texture = TITLE_IMAGE
	image.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	image.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	image.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	image.mouse_filter = Control.MOUSE_FILTER_IGNORE
	page.add_child(image)
	page.add_child(visual._scrim())
	page.add_child(visual._vignette())
	return page

func _column() -> VBoxContainer:
	var box := VBoxContainer.new()
	box.name = "Menu"
	box.anchor_top = 0.12
	box.offset_left = 88
	box.custom_minimum_size.x = 400
	box.add_theme_constant_override("separation", 8)
	return box

func _settings_panel() -> PanelContainer:
	var panel := PanelContainer.new()
	var sc := ScrollContainer.new()
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_theme_constant_override("separation", 6)
	v.add_child(visual._label("Settings", "Heading"))
	v.add_child(_master_volume())
	v.add_child(_quality())
	v.add_child(_sensitivity())
	sc.add_child(v)
	panel.add_child(sc)
	return panel

func _sensitivity() -> VBoxContainer:
	var v := VBoxContainer.new()
	v.add_child(visual._label("Touch look sensitivity"))
	var slider := HSlider.new()
	slider.name = "TouchLookSensitivity"
	slider.min_value = 0.25
	slider.max_value = 2.0
	slider.step = 0.05
	slider.scrollable = false
	slider.custom_minimum_size.x = 280
	slider.value = TOUCH.look_sensitivity()
	slider.value_changed.connect(func(value): TOUCH.set_look_sensitivity(value))
	v.add_child(slider)
	v.add_child(visual._button("Reset touch sensitivity", func():
		slider.value = TOUCH.LOOK_DEFAULT
		TOUCH.set_look_sensitivity(TOUCH.LOOK_DEFAULT)))
	return v

func _master_volume() -> VBoxContainer:
	var v := VBoxContainer.new()
	v.add_child(visual._label("Master sound"))
	var slider := HSlider.new()
	slider.min_value = 0.0
	slider.max_value = 1.0
	slider.step = 0.05
	slider.scrollable = false
	slider.custom_minimum_size.x = 280
	slider.value = float(_settings().get("compact_master", 1.0))
	slider.value_changed.connect(func(value):
		var prefs := _settings()
		prefs.compact_master = value
		_write_settings(prefs)
		_apply_master_volume(value))
	v.add_child(slider)
	return v

func _quality() -> VBoxContainer:
	var v := VBoxContainer.new()
	v.add_child(visual._label("Quality"))
	var picker := OptionButton.new()
	var levels: Array = ["Low", "High"]
	for level in levels:
		picker.add_item(level)
	picker.selected = 0 if _settings().get("quality", "High") == "Low" else 1
	picker.item_selected.connect(func(i):
		var prefs := _settings()
		prefs.quality = levels[i]
		_write_settings(prefs)
		quality_changed.emit(levels[i]))
	v.add_child(picker)
	return v

func _settings() -> Dictionary:
	var path := "user://settings.json"
	var value = JSON.parse_string(FileAccess.get_file_as_string(path)) if FileAccess.file_exists(path) else {}
	return value if value is Dictionary else {}

func _write_settings(value: Dictionary) -> void:
	var file := FileAccess.open("user://settings.json", FileAccess.WRITE)
	if file:
		file.store_string(JSON.stringify(value))

func _apply_master_volume(value: float) -> void:
	var index := AudioServer.get_bus_index("Master")
	if index >= 0:
		AudioServer.set_bus_volume_db(index, linear_to_db(maxf(value, 0.0001)))
		AudioServer.set_bus_mute(index, value <= 0.001)

func _spacer(height: float) -> Control:
	var spacer := Control.new()
	spacer.custom_minimum_size.y = height
	return spacer
