extends Control
# Shared in-game text entry for a TV or desktop with only controllers. Drafts
# stay local until Done; Back never edits the underlying field or starts a game.
var _target: WeakRef
var _layer: CanvasLayer
var _draft := ""
var _caret := 0
var _limit := 128
var _replace_pending := true
var _upper := false
var _closing := false
var _fit_pending := false
var _title := "Enter text"
var panel: PanelContainer
var preview: Label
var keys: GridContainer
var scroller: ScrollContainer
var shift: Button
var edits: GridContainer
var _letters: Array[Button] = []

static func open(field: LineEdit, title := "") -> Control:
	if not is_instance_valid(field) or not field.editable or not field.is_visible_in_tree(): return null
	var tree := field.get_tree()
	var existing := tree.get_first_node_in_group("controller_keyboard")
	if is_instance_valid(existing) and not existing.is_queued_for_deletion(): return existing
	var keyboard = load("res://ui/controller_keyboard.gd").new()
	keyboard.name = "ControllerKeyboard"
	keyboard.process_mode = Node.PROCESS_MODE_ALWAYS
	keyboard._target = weakref(field)
	keyboard._draft = field.text
	keyboard._caret = clampi(field.caret_column,0,field.text.length())
	keyboard._limit = field.max_length if field.max_length>0 else 128
	keyboard._title = title if title!="" else str(field.get_meta("controller_keyboard_title",field.placeholder_text if field.placeholder_text!="" else "Enter text"))
	var parent: Node = field
	while parent:
		if parent is Control and parent.theme:
			keyboard.theme = parent.theme
			break
		parent = parent.get_parent()
	var layer := CanvasLayer.new()
	layer.name = "ControllerKeyboardLayer"
	layer.layer = 120
	layer.process_mode = Node.PROCESS_MODE_ALWAYS
	keyboard._layer = layer
	keyboard.add_to_group("controller_keyboard")
	keyboard.set_meta("on_back",keyboard.cancel)
	tree.root.add_child(layer)
	layer.add_child(keyboard)
	return keyboard

func _button(parent: Node, label: String, node_name: String, action: Callable) -> Button:
	var button := Button.new()
	button.name = node_name
	button.text = label
	button.custom_minimum_size.y = 44
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.add_theme_font_size_override("font_size",20)
	button.pressed.connect(action)
	parent.add_child(button)
	return button

func _ready():
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var shade := ColorRect.new()
	shade.color = Color(.015,.025,.022,.92)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shade.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(shade)
	panel = PanelContainer.new()
	panel.name = "KeyboardPanel"
	var style := StyleBoxFlat.new()
	style.bg_color = Color("112b26")
	style.border_color = Color("83d4c1")
	style.set_border_width_all(2); style.set_corner_radius_all(16)
	style.content_margin_left=16; style.content_margin_right=16
	style.content_margin_top=14; style.content_margin_bottom=14
	panel.add_theme_stylebox_override("panel",style)
	add_child(panel)
	var body := VBoxContainer.new()
	body.add_theme_constant_override("separation",8)
	panel.add_child(body)
	var heading := Label.new()
	heading.text = _title
	heading.add_theme_font_size_override("font_size",26)
	heading.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	body.add_child(heading)
	preview = Label.new()
	preview.name = "Draft"
	preview.custom_minimum_size.y = 42
	preview.add_theme_font_size_override("font_size",26)
	preview.clip_text = true
	body.add_child(preview)
	var hint := Label.new()
	hint.text = "A select · B cancel · X delete · Y space · Start done · LB/RB move cursor"
	hint.add_theme_font_size_override("font_size",14)
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.add_child(hint)
	scroller = ScrollContainer.new()
	scroller.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroller.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroller.follow_focus = true
	body.add_child(scroller)
	keys = GridContainer.new()
	keys.name = "Keys"
	keys.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	keys.add_theme_constant_override("h_separation",5)
	keys.add_theme_constant_override("v_separation",5)
	scroller.add_child(keys)
	for character in "abcdefghijklmnopqrstuvwxyz0123456789-_' .".replace(" ",""):
		var button := _button(keys,character,"Key_"+str(character.unicode_at(0)),func(): insert(character.to_upper() if _upper else character))
		if character in "abcdefghijklmnopqrstuvwxyz": _letters.append(button)
	edits = GridContainer.new(); edits.columns=4; edits.add_theme_constant_override("h_separation",6); edits.add_theme_constant_override("v_separation",6); body.add_child(edits)
	shift = _button(edits,"ABC","Shift",func():
		_upper = not _upper
		for button in _letters: button.text = button.text.to_upper() if _upper else button.text.to_lower()
		shift.text = "abc" if _upper else "ABC")
	_button(edits,"Space","Space",func(): insert(" "))
	_button(edits,"Delete","Delete",erase)
	_button(edits,"Clear","Clear",clear)
	var footer := HBoxContainer.new(); footer.add_theme_constant_override("separation",8); body.add_child(footer)
	_button(footer,"Cancel","Cancel",cancel)
	_button(footer,"Done","Done",commit)
	get_viewport().size_changed.connect(_fit)
	panel.minimum_size_changed.connect(_request_fit)
	_fit()
	_request_fit()
	_refresh()
	(keys.get_child(0) as Control).grab_focus.call_deferred()

func _fit():
	if not is_instance_valid(panel) or _closing or not is_inside_tree() or is_queued_for_deletion(): return
	var view := get_viewport_rect().size
	var columns := 10 if view.x>=760 else 8 if view.x>=620 else 6 if view.x>=460 else 5
	if keys.columns!=columns:keys.columns=columns
	columns=4 if view.x>=560 else 2
	if edits.columns!=columns:edits.columns=columns
	var desired := Vector2(maxf(120,minf(900,view.x-24)),maxf(220,minf(600,view.y-24)))
	if not panel.size.is_equal_approx(desired):panel.size=desired
	var at := (view-panel.size)*.5
	if not panel.position.is_equal_approx(at):panel.position=at

func _request_fit(): _fit_pending=true

func _refresh():
	preview.text = _draft.left(_caret)+"│"+_draft.substr(_caret)
	preview.add_theme_color_override("font_color",Color("f4ce89") if _replace_pending else Color("f8efdc"))
	preview.tooltip_text = "Choose a letter to replace this text, or move the cursor to edit it." if _replace_pending else ""

func insert(value: String):
	if _closing: return
	var available := _limit-(0 if _replace_pending else _draft.length())
	if available<=0: return
	if _replace_pending: _draft=""; _caret=0; _replace_pending=false
	var addition := value.left(available)
	_draft = _draft.left(_caret)+addition+_draft.substr(_caret)
	_caret += addition.length()
	_refresh()

func erase():
	if _closing: return
	if _replace_pending: _draft=""; _caret=0; _replace_pending=false
	elif _caret>0:
		_draft = _draft.left(_caret-1)+_draft.substr(_caret)
		_caret -= 1
	_refresh()

func clear():
	if _closing: return
	_draft=""; _caret=0; _replace_pending=false; _refresh()

func move_cursor(step: int):
	_replace_pending=false
	_caret=clampi(_caret+step,0,_draft.length())
	_refresh()

func pad_input(event: InputEvent) -> bool:
	if not event is InputEventJoypadButton or not event.pressed: return false
	match event.button_index:
		JOY_BUTTON_START: commit()
		JOY_BUTTON_X: erase()
		JOY_BUTTON_Y: insert(" ")
		JOY_BUTTON_LEFT_SHOULDER: move_cursor(-1)
		JOY_BUTTON_RIGHT_SHOULDER: move_cursor(1)
		_: return false
	return true

func commit():
	if _closing: return
	var field: LineEdit = _target.get_ref()
	if is_instance_valid(field) and field.is_inside_tree() and not field.is_queued_for_deletion() and field.editable:
		field.text = _draft.left(_limit)
		field.text_changed.emit(field.text)
		field.caret_column = mini(_caret,field.text.length())
	_close()

func cancel(): _close()

func _close():
	if _closing: return
	_closing=true
	remove_from_group("controller_keyboard")
	var field: LineEdit = _target.get_ref()
	if is_instance_valid(field) and field.is_inside_tree() and field.is_visible_in_tree() and not field.is_queued_for_deletion(): field.grab_focus()
	if is_instance_valid(_layer): _layer.queue_free()
	else: queue_free()

func _process(_dt):
	if _fit_pending:
		_fit_pending=false
		_fit()
	var field = _target.get_ref()
	if not is_instance_valid(field) or not field.is_inside_tree() or field.is_queued_for_deletion() or not field.is_visible_in_tree(): cancel()
