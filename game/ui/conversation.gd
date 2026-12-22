extends HFlowContainer
## A pinned name, readable speech and replies in reading order. Keep buttons
## as direct children for the controller, the numerical shortcuts and co-op.
const ART = preload("res://ui/hud_art.gd")
const COLOR = preload("res://ui/palette.gd")
const TYPE = preload("res://ui/ui_fonts.gd")
var _dp := 1.0
var _width := 0.0
var _framing := false
var leave: Button

var content: Node
var camera: Camera3D
var previous_camera: Camera3D
var was_parked := false
var was_mode := ""
var was_hold := ""
var tween: Tween
var shot := 0
var frame: PanelContainer
var scroll: ScrollContainer
var footer: HBoxContainer
var scroll_hint: Label
# b36 SOCIAL: the friendship header over the dialogue (name, five hearts, level name, what the last level unlocked).
var friend_row: HBoxContainer
var friend_name: Label
var portrait: TextureRect
var friend_hearts: Control
var friend_level: Label
var friend_note: Label
var _friend := ["", -1, 0.0, "", "", false]
func _ready():
	get_viewport().size_changed.connect(layout)
	visibility_changed.connect(func():
		if is_instance_valid(frame): frame.visible = visible)
	_mount.call_deferred()
func _mount():
	# Keep the dialogue's direct children stable for content and controller input.
	# The surrounding frame owns the bounded viewport, rather than clipping choices.
	frame = PanelContainer.new()
	frame.name = "ConversationFrame"
	frame.add_theme_stylebox_override("panel", style())
	minimum_size_changed.connect(_reflow)
	get_parent().add_child(frame)
	scroll = preload("res://ui/touch_scroll.gd").new()
	scroll.follow_focus = true
	if not preload("res://ui/touch_controls.gd").wanted():
		# RESERVE, not AUTO: AUTO narrows the wrapped lines when the bar shows, and when that makes them fit the bar hides
		# and they widen again; Godot re-sorts inside one deferred flush forever (Deck crash 2026-10-10, Knox's finish
		# dialogue: a 16 s freeze, the call queue's 32 MB overflowed, segfault). RESERVE keeps the bar's width set aside.
		scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_RESERVE
	var stack := VBoxContainer.new()
	stack.add_theme_constant_override("separation", 5)
	frame.add_child(stack)
	_make_friend_row(stack)
	stack.add_child(scroll)
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	footer = HBoxContainer.new()
	stack.add_child(footer)
	scroll_hint = Label.new()
	scroll_hint.text = "Swipe for more" if preload("res://ui/touch_controls.gd").wanted() else "Scroll for more"
	scroll_hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ART.type(scroll_hint, TYPE.bold(), 15, ART.JADE)
	footer.add_child(scroll_hint)
	var close := Button.new()
	leave = close
	close.name = "Leave"
	close.size_flags_horizontal = Control.SIZE_SHRINK_END
	close.icon = preload("res://ui/icons.gd").texture("back",17,ART.INK)
	close.text = "Leave"
	close.custom_minimum_size.y = 44
	close.pressed.connect(func():
		if content: content.close_talk()
		else: finish(); visible = false)
	footer.add_child(close)
	reparent(scroll)
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	frame.visible = visible
	layout()
func _make_friend_row(stack: VBoxContainer):
	var box := VBoxContainer.new()
	box.name = "FriendHeader"
	box.add_theme_constant_override("separation", 0)
	friend_row = HBoxContainer.new()
	friend_row.add_theme_constant_override("separation", 12)
	portrait = TextureRect.new()
	portrait.name = "Portrait"
	portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	portrait.mouse_filter = Control.MOUSE_FILTER_IGNORE
	friend_row.add_child(portrait)
	friend_name = Label.new()
	friend_name.theme_type_variation = "Heading"
	friend_name.add_theme_font_size_override("font_size", 22)
	friend_name.add_theme_color_override("font_color", ART.INK)
	friend_name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	friend_name.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	friend_name.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	friend_row.add_child(friend_name)
	friend_hearts = preload("res://content/hearts.gd").new(18.0)
	friend_hearts.name = "Hearts"
	friend_hearts.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	friend_row.add_child(friend_hearts)
	friend_level = Label.new()
	friend_level.theme_type_variation = "SmallCaps"
	friend_level.add_theme_font_size_override("font_size", 15)
	friend_level.add_theme_color_override("font_color", ART.JADE)
	friend_level.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	friend_row.add_child(friend_level)
	box.add_child(friend_row)
	friend_note = Label.new()
	friend_note.theme_type_variation = "SmallCaps"
	friend_note.add_theme_font_size_override("font_size", 14)
	friend_note.add_theme_color_override("font_color", ART.JADE)
	friend_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(friend_note)
	stack.add_child(box)
	_apply_friend()

# Who is talking and how close you are: level -1 hides the hearts (a resident without a friendship).
func set_friend(who: String, level: int, frac: float, level_name: String, note := "", pulse := false):
	_friend = [who, level, frac, level_name, note, pulse]
	_apply_friend()

func _apply_friend():
	if not is_instance_valid(friend_row): return
	var dp: float = preload("res://ui/touch_scroll.gd").dp(get_viewport()) if is_inside_tree() and preload("res://ui/touch_controls.gd").wanted() else 1.0
	var speaker := str(content.talk_npc) if is_instance_valid(content) else ""
	var path := "res://sunday/portraits/"+speaker+".png"
	portrait.texture = load(path) if speaker.is_valid_identifier() and ResourceLoader.exists(path) else null
	portrait.visible = portrait.texture != null and get_viewport().get_visible_rect().size.x >= 520 * dp
	portrait.custom_minimum_size = Vector2.ONE * roundf(50 * dp)
	friend_name.text = str(_friend[0])
	friend_name.visible = friend_name.text != ""
	friend_name.add_theme_font_size_override("font_size", int(22 * dp))
	friend_row.get_parent().visible = friend_name.visible
	friend_hearts.visible = int(_friend[1]) >= 0
	friend_level.visible = int(_friend[1]) >= 0 and get_viewport().get_visible_rect().size.x >= 600 * dp
	if int(_friend[1]) >= 0:
		friend_hearts.heart = (14.0 if get_viewport().get_visible_rect().size.x < 500 * dp else 18.0) * dp
		friend_hearts.custom_minimum_size = Vector2(friend_hearts.heart * 5 + friend_hearts.gap * 4, friend_hearts.heart)
		friend_hearts.set_value(int(_friend[1]), float(_friend[2]), bool(_friend[5]))
		friend_level.text = str(_friend[3]).to_upper()
	friend_note.text = str(_friend[4])
	friend_note.visible = friend_note.text != ""
	_friend[5] = false

func style() -> StyleBoxFlat:
	var page := ART.sign(COLOR.PAPER, 24, 20, 12)
	page.shadow_size = 14
	page.shadow_color = Color(COLOR.INK,.32)
	return page

func _reply(button: Button, back: bool):
	button.add_theme_font_override("font",TYPE.bold())
	button.add_theme_font_size_override("font_size",roundi((16 if back else 18) * _dp))
	for state in ["font_color","font_hover_color","font_focus_color","font_pressed_color","icon_normal_color","icon_focus_color","icon_hover_color","icon_pressed_color"]:
		button.add_theme_color_override(state,COLOR.INK)
	var border := Color("cfb48a")
	var normal := ART.MENUS._box(Color.TRANSPARENT if back else Color("ffe6b8"),border,0 if back else 1,13,14,5)
	var active := ART.MENUS._box(COLOR.HONEY,COLOR.EDGE,2,13,14,5)
	button.add_theme_stylebox_override("normal",normal)
	for state in ["hover","pressed","focus","hover_pressed"]:
		button.add_theme_stylebox_override(state,active)
	button.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND

func layout():
	if not is_inside_tree() or not is_instance_valid(frame): return
	var view := get_viewport().get_visible_rect().size
	var safe: Array = load("res://ui/hud.gd").safe_insets(get_viewport())
	_dp = preload("res://ui/touch_scroll.gd").dp(get_viewport()) if preload("res://ui/touch_controls.gd").wanted() else 1.0
	_width = maxf(1, minf(770 * _dp, view.x-safe[0]-safe[2]-32))
	if content: theme = content.main.menus.touch_theme(_dp)
	frame.theme = theme if theme else ART.MENUS.make_theme()
	var gutter := roundi(8 * _dp)
	add_theme_constant_override("h_separation", gutter)
	add_theme_constant_override("v_separation", roundi(7 * _dp))
	var reserved := scroll.get_v_scroll_bar().get_combined_minimum_size().x
	var inner := floorf(maxf(1, _width - 40 - reserved))
	custom_minimum_size.x = inner
	size.x = inner
	_apply_friend()
	_reply(leave, true)
	leave.custom_minimum_size = Vector2(119,40) * _dp
	ART.type(scroll_hint, TYPE.bold(), roundi(15 * _dp), ART.JADE)
	var two := inner >= 570 * _dp
	for c in get_children():
		if c is Label:
			if not friend_name.text.is_empty(): c.text = c.text.trim_prefix(friend_name.text + ": ")
			c.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			c.custom_minimum_size.x = inner
			ART.type(c, TYPE.body(), roundi(20 * _dp * preload("res://ui/a11y_prefs.gd").caption_scale()), ART.INK)
			c.add_theme_constant_override("line_spacing",3)
		elif c is Button:
			if not c.has_meta("conversation_focus"):
				c.set_meta("conversation_focus",true)
				c.focus_entered.connect(_reveal_choice.bind(c))
			_reply(c, false)
			c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			c.custom_minimum_size = Vector2(floorf((inner - gutter) * 0.5) if two else inner, 46 * _dp)
	_fit()
	var focused := get_viewport().gui_get_focus_owner()
	if focused and is_ancestor_of(focused): scroll.ensure_control_visible.call_deferred(focused)

func _reflow():
	if _framing or not is_inside_tree() or not is_instance_valid(frame): return
	_framing = true
	_fit.call_deferred()

func _fit():
	_framing = false
	if not is_inside_tree() or not is_instance_valid(frame) or _width <= 0: return
	var view := get_viewport().get_visible_rect().size
	var safe: Array = load("res://ui/hud.gd").safe_insets(get_viewport())
	var available := view - Vector2(safe[0]+safe[2]+32, safe[1]+safe[3]+32)
	var head := friend_row.get_parent() as Control
	var head_h := head.get_combined_minimum_size().y + 5 if head.visible else 0.0
	var max_height := minf(maxf(1, available.y), view.y * 0.57)
	var height := minf(max_height,ceilf(get_combined_minimum_size().y + 30 + footer.get_combined_minimum_size().y + head_h))
	frame.set_anchors_preset(Control.PRESET_TOP_LEFT)
	frame.size = Vector2(_width,height)
	frame.position = Vector2(safe[0]+16+(available.x-frame.size.x)/2, view.y-safe[3]-16-frame.size.y)
	_update_hint.call_deferred()
	_compose_speaker.call_deferred()

# Collision-safe framing chooses the lens position. Aim that same lens into the
# uncovered part of the view after text wrapping and controller font sizing have
# established the panel's actual height. A long greeting must not cover the face.
func _compose_speaker():
	if not visible or not is_instance_valid(camera) or not is_instance_valid(frame) or not content: return
	var npc: Node3D = content.npcs.get(content.talk_npc)
	if not is_instance_valid(npc): return
	var view := get_viewport().get_visible_rect().size
	if view.y < 1.0: return
	var head := _speaker_head(npc)
	var toward := head - camera.global_position
	if toward.length_squared() < 0.01: return
	var clear_height := clampf(frame.position.y / view.y, 0.15, 1.0)
	var head_y := clampf(clear_height * 0.51, 0.18, 0.32)
	var pitch := atan((1.0 - 2.0 * head_y) * tan(deg_to_rad(camera.fov) * 0.5))
	var centered := Basis.looking_at(toward, Vector3.UP)
	camera.global_basis = centered * Basis(Vector3.RIGHT, -pitch)

# The kit's head centre follows the animated head bone, including children and
# per-character scale. Other rigs retain a small face offset above their head
# joint; simple placeholder residents keep the established adult-height fallback.
func _speaker_head(npc: Node3D) -> Vector3:
	for node in npc.find_children("*", "Skeleton3D", true, false):
		var skeleton := node as Skeleton3D
		if not skeleton.is_visible_in_tree(): continue
		var head := skeleton.find_bone("head")
		if head < 0: head = skeleton.find_bone("Head")
		if head < 0: continue
		var rest := skeleton.get_bone_global_rest(head)
		var center := rest.origin + Vector3.UP * 0.10
		var ancestor: Node = skeleton
		while ancestor != npc and ancestor != null:
			if ancestor.has_meta("kit"):
				var side: Dictionary = preload("res://content/char_kit.gd").sidecar(str(ancestor.get_meta("kit")))
				var point: Array = side.get("head_centre_godot", [])
				if point.size() == 3: center = Vector3(point[0], point[1], point[2])
				break
			ancestor = ancestor.get_parent()
		var face := skeleton.global_transform * (skeleton.get_bone_global_pose(head) * (rest.affine_inverse() * center))
		if face.is_finite(): return face
	return npc.global_position + Vector3.UP * 1.62
func _reveal_choice(button: Control):
	if is_instance_valid(scroll):
		scroll._v = 0.0
		scroll.ensure_control_visible.call_deferred(button)
func _update_hint():
	if is_instance_valid(scroll_hint):
		var more := scroll.get_v_scroll_bar().max_value > scroll.size.y+1
		var dev: String = preload("res://ui/input_prompts.gd").device()  # b33: name the right stick on a pad
		scroll_hint.text = {"touch": "Swipe for more", "pad": "Right stick for more"}.get(dev, "Scroll for more") if more else ""
func reset_scroll():
	if is_instance_valid(scroll): scroll.scroll_vertical = 0
func begin(c: Node):
	content = c
	var p = content.main.me()
	if not p: return
	was_mode = str(p.mode)
	was_hold = str(p.hold_clip)
	if content.talk_npc != "" and content.has_method("stand_for_conversation"):
		content.stand_for_conversation(content.talk_npc)  # on foot, at the stand in front of the speaker
	else:
		p.ground_for_conversation()
	was_parked = p.parked
	p.parked = true
	p.velocity = Vector3.ZERO
	previous_camera = get_viewport().get_camera_3d()
	camera = Camera3D.new()
	content.main.add_child(camera)
	camera.global_transform = previous_camera.global_transform if previous_camera else p.global_transform
	camera.fov = 55
	camera.make_current()
	shot = 0
func change_shot():
	reset_scroll()
	layout.call_deferred()
	if not is_instance_valid(camera) or not content.npcs.has(content.talk_npc): return
	var npc: Node3D = content.npcs[content.talk_npc]
	var p: Node3D = content.main.me()
	var axis := (p.global_position-npc.global_position).normalized()
	axis.y = 0
	axis = axis.normalized() if axis.length() >= .1 else Vector3.FORWARD
	var head := _speaker_head(npc)
	var side := axis.cross(Vector3.UP)
	# Keep the lens between the two friends. A slight sidestep gives the face
	# depth without putting the rider’s head over the dialogue choices.
	var pref := head + axis * 1.99 + side * .81 + Vector3.UP * .04
	# b37: content/framing.gd keeps the lens out of walls and the Main St bridge underpass, with the head in frame
	var aspect := get_viewport().get_visible_rect().size.aspect()
	var pose: Transform3D = preload("res://content/framing.gd").best(npc.get_world_3d().direct_space_state, head, pref, axis, [p.get_rid()], camera.fov, aspect, 2.1)
	if tween: tween.kill()
	tween = create_tween().set_parallel(true)
	camera.global_transform = pose  # cut to the speaker; interpolated rotations wandered away from them
	_compose_speaker.call_deferred()
	modulate.a = 0
	tween.tween_property(self,"modulate:a",1.0,.22)
	shot += 1
func finish():
	if tween: tween.kill()
	if is_instance_valid(previous_camera): previous_camera.make_current()
	if is_instance_valid(camera): camera.queue_free()
	camera = null
	if content and content.main.me():
		var p = content.main.me()
		p.parked = was_parked
		p.hold_clip = was_hold
		if was_mode != "" and str(p.mode) != was_mode:
			p.mode = was_mode  # back on the bicycle (or whatever) after the conversation
			p._cam_fresh = true
