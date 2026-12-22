extends Node
# An evening in the rocking chair on her own porch: the sun goes down over Pinckney Street, the lamps come on, and she
# decides whether the day is over. She can stay as long as she likes. "Good night" puts her into her own bed and lets the
# night go by (home/nights.gd). The first evening ends Mike's chapter (content/home_visit.gd); whoever had the key before
# there was such an evening gets it the first time she rests on the porch while the sun is going down.
# The picture goes into her album, and from there onto the memory board indoors.
const SEEN := "porch_evening"          # save.flags
const EARLY := 17.0                    # an ordinary rest on the porch becomes this evening between these hours
const LAMPS := 19.42                   # windows and porch lamp are lit, the sky is still blue
const MORNING := 7.6
const SUNSET_S := 15.0                 # the last light, in real seconds
const LATE := 22.5                     # while she stays, the night comes on slowly, up to here
const STAY_H := 40.0                   # s for one hour of it
const STAY_SHOT := 16.0                # s until the picture changes
const FEEL = preload("res://player/feel_prefs.gd")
const PALETTE = preload("res://ui/palette.gd")
const FONTS = preload("res://ui/ui_fonts.gd")
const ART = preload("res://ui/hud_art.gd")
const ALBUM := "user://postcards"

var content: Node
var choice := ""                       # "stay", then "up" or "night": what she decided (checks read it)
var _guided := false
var _chair := -1
var _swing := 0.0
var _was_frozen := false
var _hurry := false                    # a button was pressed
var _staying := false
var _photo: Texture2D
var _buttons: HBoxContainer

func _home() -> Node:
	return content.main.get_node_or_null("Home")

func _seen() -> bool:
	return SEEN in content.st().get("flags", [])

# The porch and the front walk; the door itself stays the way in.
func near(p: Node3D) -> bool:
	var home := _home()
	if home == null or p == null or p.parked or home.inside or not home.on_ground(p) or not home.has_key(): return false
	if p.mode == "walk" and home.near_door(p): return false
	var at: Vector3 = home.lot_xf.affine_inverse() * p.global_position
	return at.z > 2.4 and at.z < 7.6 and at.x > -3.2 and at.x < 3.8 and absf(at.y - 0.3) < 1.3

func prompt(_p: Node3D) -> String:
	return ""                          # home/home.gd says "Rest on the porch"

func use(p: Node3D) -> bool:
	var home := _home()
	if home == null or p.parked or _seen() or content.main.env.hour < EARLY or content.main.env.hour > LAMPS: return false
	return not home.porch_seat(p).is_empty() and _own_clock() and play(false)

# With friends from other houses the hours belong to everybody.
func _own_clock() -> bool:
	var together = content.main.get("coop")
	return together == null or not together.online()

func play(guided: bool) -> bool:
	var home := _home()
	var cs: Node = content.main.cutscenes
	if cs.active(): return true
	_guided = guided
	var seat: Array = home.porch_seat(content.main.me())
	_chair = int(seat[3]) if not seat.is_empty() else 0
	cs.stage("porch:evening", _scene, _done)
	return true

func _process(dt: float):
	if _chair < 0 or content.main.me() == null or not content.main.cutscenes.active(): return
	_swing += dt
	_home().rock(content.main.me(), _chair, 0.0 if FEEL.reduce_motion() else _swing)

func _scene():
	var main: Node = content.main
	var cs: Node = main.cutscenes
	var home := _home()
	var p: Node3D = main.me()
	var env: Node3D = main.env
	var lot: Transform3D = home.lot_xf
	choice = ""
	_photo = null
	_swing = 0.0
	_hurry = false
	_was_frozen = env.frozen
	if p.mode != "walk": p.mode = "walk"
	main._apply_play(p)
	p.hold_clip = "sit"
	env.frozen = true
	cs.view.advanced.connect(func(): _hurry = true)
	# along the porch first, her face against the street
	var push := func(u: float): cs.look(lot * Vector3(1.6 - 0.5 * u, 1.9 - 0.06 * u, 3.2 + 0.12 * u), lot * Vector3(-4.0, 1.5, 6.0), 50.0)
	var street := func(u: float): cs.look(lot * Vector3(5.6 + 0.9 * u, 2.4 + 0.2 * u, 15.4 + 1.6 * u), lot * Vector3(-0.5, 1.9, 3.0), 45.0)
	var chair := func(_u: float):           # the picture of every ordinary rest on the porch (interact/sit.gd)
		cs.cam.fov = 53.0
		cs.cam.global_transform = home.porch_view(_chair)
	push.call(0.0)
	var from: float = env.hour
	var night: bool = from >= LAMPS or from < 5.0 or not _own_clock()
	if not night and from < 18.4:       # the rest of the afternoon goes by first
		await _pass_time(from, 18.4, clampf((18.4 - from) * 2.5, 1.0, 6.0), func(_u): push.call(0.0))
		from = 18.4
	await _pass_time(from, from if night else lerpf(from, LAMPS, 0.6), SUNSET_S * (0.35 if night else 0.58), push)
	await _pass_time(from if night else lerpf(from, LAMPS, 0.6), from if night else LAMPS, SUNSET_S * (0.25 if night else 0.42), street)
	if cs.skipping(): return
	street.call(1.0)
	await cs.pause(0.8)
	await _take_picture()
	await _ask([["Stay a while", "stay"], ["Good night, Greenville", "night"]])
	if choice == "stay":
		await _stay([push, street, chair])
		await _ask([["Get up", "up"], ["Good night, Greenville", "night"]])
	if choice == "night": await _memory()

# Runs the clock from one hour to the other in so many seconds; confirm makes it hurry.
func _pass_time(from: float, to: float, secs: float, view: Callable):
	var cs: Node = content.main.cutscenes
	var u := 0.0
	while u < 1.0:
		if cs.skipping(): u = 1.0
		else: u = minf(u + get_process_delta_time() * (5.0 if _hurry else 1.0) / secs, 1.0)
		if content.main.menus and content.main.menus.title_ui != null: cs.abort()
		if to > from: _clock(lerpf(from, to, u))
		if not cs.skipping(): view.call(0.0 if FEEL.reduce_motion() else smoothstep(0.0, 1.0, u))
		if u < 1.0: await get_tree().process_frame
	_hurry = false

func _clock(hour: float):
	var env: Node3D = content.main.env
	var quarter := int(env.hour * 4)
	env.hour = hour
	env._update()
	if int(hour * 4) != quarter: env.changed.emit()       # lamps, neighbors and leaves keep up, as in world/env.gd

# --- the choice and the memory -----------------------------------------------------------------------------------------
func _ask(rows: Array):
	var cs: Node = content.main.cutscenes
	if cs.skipping(): return
	var view: CanvasLayer = cs.view
	view.accept_input = false
	view._skip_done = true
	choice = ""
	_buttons = HBoxContainer.new()
	_buttons.add_theme_constant_override("separation", 22)
	for row in rows:
		var b := Button.new()
		b.text = row[0]
		b.custom_minimum_size = Vector2(250, 62)
		b.add_theme_font_size_override("font_size", 25)
		b.pressed.connect(func(): choice = row[1])
		_buttons.add_child(b)
	_buttons.set_meta("back", rows[0][1])
	view.root.add_child(_buttons)
	_buttons.reset_size()
	_buttons.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM, Control.PRESET_MODE_KEEP_SIZE, 26)
	_buttons.modulate.a = 0.0
	create_tween().tween_property(_buttons, "modulate:a", 1.0, 0.4)
	(_buttons.get_child(0) as Button).grab_focus()
	while choice == "" and not cs.skipping():
		if content.main.menus and content.main.menus.title_ui != null: cs.abort()
		await get_tree().process_frame
	if is_instance_valid(_buttons): _buttons.queue_free()
	_buttons = null

# Nothing asks for anything. The stars come out, and any button brings the two answers back.
func _stay(views: Array):
	var cs: Node = content.main.cutscenes
	var view: CanvasLayer = cs.view
	var env: Node3D = content.main.env
	var explore: Node = _explore()
	view.set_letterbox(false)
	var caption := Label.new()
	caption.add_theme_font_override("font", FONTS.body())
	caption.add_theme_font_size_override("font_size", 20)
	caption.add_theme_color_override("font_color", PALETTE.PAPER)
	caption.add_theme_color_override("font_shadow_color", Color(PALETTE.INK, 0.7))
	view.root.add_child(caption)
	var t := 0.0
	var minute := -1
	_hurry = false
	_staying = true
	while not _hurry and not cs.skipping():
		if content.main.menus and content.main.menus.title_ui != null: cs.abort()
		t += get_process_delta_time()
		if env.hour >= LAMPS - 0.1 and env.hour < LATE and _own_clock(): _clock(minf(env.hour + get_process_delta_time() / STAY_H, LATE))
		views[int(t / STAY_SHOT) % views.size()].call(0.0 if FEEL.reduce_motion() else smoothstep(0.0, 1.0, fmod(t, STAY_SHOT) / STAY_SHOT))
		if explore and int(env.hour * 60.0) != minute:
			minute = int(env.hour * 60.0)
			caption.text = "On your porch  ·  " + explore.clock_text(env.hour)
			caption.reset_size()
			caption.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT, Control.PRESET_MODE_KEEP_SIZE, 30)
		await get_tree().process_frame
	_staying = false
	_hurry = false
	if is_instance_valid(caption): caption.queue_free()

func _input(e: InputEvent):
	if is_instance_valid(_buttons) and choice == "":
		if e.is_action_pressed("ui_cancel") or e.is_action_pressed("pause"):
			get_viewport().set_input_as_handled()
			choice = _buttons.get_meta("back")
	elif _staying and (e is InputEventKey or e is InputEventJoypadButton or e is InputEventMouseButton or e is InputEventScreenTouch) and e.is_pressed() and not e.is_echo():
		get_viewport().set_input_as_handled()
		_hurry = true

# The street with her on the porch, as it looks right now, without bars and letters.
func _take_picture():
	var explore: Node = _explore()
	if explore == null: return
	var at: Node3D = content.main.me()
	var card: Dictionary = explore.when()
	card.merge({"place": "Your porch", "grade": "Natural", "frame": "none", "frame_name": "None", "subjects": [], "photo_target": {},
		"x": snappedf(at.global_position.x, 0.1), "z": snappedf(at.global_position.z, 0.1), "file": "", "thumb": "", "title": _title()})
	if DisplayServer.get_name() != "headless":
		var view: CanvasLayer = content.main.cutscenes.view
		view.visible = false
		await RenderingServer.frame_post_draw
		await RenderingServer.frame_post_draw
		var image := get_viewport().get_texture().get_image()
		if is_instance_valid(view): view.visible = true
		if image == null or image.is_empty(): return
		_photo = ImageTexture.create_from_image(image)
		DirAccess.make_dir_recursive_absolute(ALBUM)
		var path := "%s/postcard_%s_porch.png" % [ALBUM, Time.get_datetime_string_from_system().replace(":", "").replace("-", "")]
		if image.save_png(path) != OK: return
		card.file = path
		var small: Image = image.duplicate()
		small.resize(384, maxi(1, int(384.0 * image.get_height() / image.get_width())), Image.INTERPOLATE_LANCZOS)
		if small.save_png(path.get_basename() + "_thumb.png") == OK: card.thumb = path.get_basename() + "_thumb.png"
	explore.journal().postcards.append(card)

func _explore() -> Node:
	var interact := get_node_or_null("/root/Interact")
	return interact.get("explore") if interact else null

func _title() -> String:
	return "Your first evening in Greenville" if _guided else "An evening on your own porch"

func _memory():
	var cs: Node = content.main.cutscenes
	var view: CanvasLayer = cs.view
	var screen: Vector2 = get_viewport().get_visible_rect().size
	view.set_letterbox(false)
	view.set_dim(0.62)
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", ART.sign(PALETTE.PAPER, 14, 20, 18))
	var rows := VBoxContainer.new()
	rows.add_theme_constant_override("separation", 10)
	card.add_child(rows)
	if _photo:
		var picture := TextureRect.new()
		picture.texture = _photo
		picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		var wide := minf(screen.x * 0.56, screen.y * 0.86)
		picture.custom_minimum_size = Vector2(wide, wide * 0.6)
		rows.add_child(picture)
	for line in [[_title(), FONTS.heading(), 34], [str(_explore().when().date) if _explore() else "", FONTS.body(), 22]]:
		var l := Label.new()
		l.text = line[0]
		l.add_theme_font_override("font", line[1])
		l.add_theme_font_size_override("font_size", line[2])
		l.add_theme_color_override("font_color", PALETTE.INK)
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		rows.add_child(l)
	view.root.add_child(card)
	card.reset_size()
	card.position = (screen - card.size) * 0.5
	card.pivot_offset = card.size * 0.5
	card.rotation = deg_to_rad(-1.6)
	card.modulate.a = 0.0
	card.scale = Vector2.ONE * 1.05
	var come := create_tween().set_parallel(true).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	come.tween_property(card, "modulate:a", 1.0, 0.7)
	come.tween_property(card, "scale", Vector2.ONE, 0.9)
	await cs.pause(0.9)
	if is_instance_valid(view): view.accept_input = true
	await cs._wait_advance()

# --- back into the evening, or into the next morning -----------------------------------------------------------------------
func _done(ok: bool):
	var main: Node = content.main
	var home := _home()
	var p: Node3D = main.me()
	var env: Node3D = main.env
	var chair := _chair
	_chair = -1
	env.frozen = _was_frozen
	if home: home.stop_rocking()
	if p == null or home == null: return
	p.hold_clip = ""
	p._cam_fresh = true
	var step: Transform3D = home.lot_xf * (home.ROCKERS[chair] as Transform3D)
	p.global_transform = Transform3D(Basis(Vector3.UP, step.basis.get_euler().y + PI), step * Vector3(0.0, 0.06, 0.95))
	p.reset_physics_interpolation()
	if not ok: return
	var flags: Array = content.st().get_or_add("flags", [])
	if SEEN not in flags: flags.append(SEEN)
	content.commit("")
	if _guided and content.st().has("home_visit"): content.first_hour.visit.finish()
	_photo = null
	if choice == "night" and not _to_bed(p):
		if env.hour > 12.0: env.day += 1
		_clock(MORNING)
		var out: Transform3D = home.door_out()
		p.global_transform = Transform3D(Basis(Vector3.UP, out.basis.get_euler().y), out.origin)
		p.reset_physics_interpolation()
		main.msg = "Good morning, Greenville."
	main.save_time()

# Still in the dark she lies down in her own bed; then the lamp goes out and the night passes behind the window.
func _to_bed(p: Node3D) -> bool:
	var home := _home()
	home.enter_home(true)
	if not home.inside: return false
	if not home.living.tuck_in(p):
		home.leave_home(true)
		return false
	_good_night(p)
	return true

func _good_night(p: Node3D):
	content.main.msg = ""
	await get_tree().create_timer(1.3).timeout
	var home := _home()
	if home.inside and is_instance_valid(p) and home.living.in_bed(p): home.nights.sleep()
