extends CanvasLayer
# The hour when the light turns. When the last bike is in its stand, the picture glides once along the full rack while
# the afternoon passes: the sun goes down to gold, the bulbs come on, and one picture of the rack goes into her
# postcards. Any button goes on at once. On a couch with a split picture everybody keeps their own view.
const PICTURE = preload("res://content/handwork/picture.gd")
const FONTS = preload("res://ui/ui_fonts.gd")
const GOLD_DEG := 9.5        # how high the sun stands then
const GLIDE_S := 8.5
const BACK_S := 1.1          # and back over her shoulder
const PICTURE_AT := .93
const SHOW_S := 5.2
# along, height over the trail, toward; where the picture comes from and what it looks at
const EYE := [Vector3(8.6, 1.75, 3.9), Vector3(1.2, 1.95, 6.6), Vector3(-6.6, 2.05, 5.4)]
const PICTURE_FROM := Vector3(-1.5, 2.7, 5.4)
const LOOK := [Vector3(2.6, .75, -2.4), Vector3(.2, .95, -2.9), Vector3(-1.2, 1.0, -2.6)]
var desk: Node3D
var lens: Camera3D
var amount := 0.0
var _t := -1.0
var _from := 0.0
var _to := 0.0
var _start := Transform3D()
var _start_fov := 60.0
var _took := false
var _was_parked := {}
var _quarter := 0
var _sky_t := 0.0
var _veil: ColorRect
var _card: Control

func _init():
	name = "ValetEvening"
	layer = 40

func _process(dt: float):
	# the bulbs follow slowly, on whatever day it is
	var want := 0.0
	if desk.act in ["gold", "back", "done"]: want = 1.0
	elif desk.act == "come" or _open(): want = clampf(.4 + float(desk.content.main.env.night) * 1.2, 0.0, 1.0)      # somebody is here
	if not is_equal_approx(amount, want):
		amount = move_toward(amount, want, dt / 5.0)
		var stand: Node3D = desk.wheel_stands()
		if stand: stand.set_evening(amount)
		desk.stage.dim(smoothstep(.5, 1.0, amount))

func _open() -> bool:
	var stand: Node3D = desk.wheel_stands()
	return stand != null and is_instance_valid(stand.board) and stand.board.visible

# When the light is right: worked out from the season's own sun, so it is gold in June as in December.
func golden_hour(env: Node) -> float:
	var h: float = env.NOON[env.season]
	while h < 22.0 and env.solar(h).x > GOLD_DEG: h += .05
	return h

func hour_after(env: Node) -> float:
	var h: float = env.hour
	var gold := golden_hour(env)
	if env.still() or h >= gold or h < 5.0: return h
	return gold if h >= 11.5 else minf(h + 2.0, gold)

# --- the glide ---------------------------------------------------------------------------------------------------
func start():
	var env: Node = desk.content.main.env
	_t = 0.0
	_took = false
	_from = env.hour
	_to = hour_after(env)
	_quarter = int(_from * 4.0)
	var p: Node3D = desk.rider()
	for q in desk.riders():
		_was_parked[q] = q.parked
		q.parked = true
		q.speed = 0.0
	if _single_view() and p.get("cam") is Camera3D:
		_start = p.cam.global_transform
		_start_fov = p.cam.fov
		lens = Camera3D.new()
		lens.far = p.cam.far
		lens.near = p.cam.near
		desk.add_child(lens)
		lens.global_transform = _start
		lens.fov = _start_fov
		lens.make_current()
		_signs(false)
	desk.sound("evening")

func _single_view() -> bool:
	var coop = desk.content.main.get("coop")
	return coop == null or not coop.split_active()

# While the picture glides there is nothing written over it. Notices may still come up.
func _signs(on: bool):
	if on: get_tree().root.remove_meta("srs_capture")
	else: get_tree().root.set_meta("srs_capture", true)      # ui/hud.gd stands back while this is set (ui/slot_info.gd)
	var guide = desk.life.get("guide") if desk.life else null
	if is_instance_valid(guide): guide.visible = on

func gliding() -> bool: return _t >= 0.0

func skip():
	if _t > .8 and _t < GLIDE_S: _t = GLIDE_S

# True once it is over.
func tick(dt: float) -> bool:
	if _t < 0.0: return true
	_t += dt
	var u := clampf(_t / GLIDE_S, 0.0, 1.0)
	_pass_time(lerpf(_from, _to, smoothstep(.06, .92, u)), dt)
	if u > .42 and not _took: desk.stage.pose(_spot(PICTURE_FROM), dt, u > .74)
	if u >= PICTURE_AT and not _took:
		_took = true
		_take_picture()
	if is_instance_valid(lens):
		if _t <= GLIDE_S:
			var path := _view(u)
			var blend := smoothstep(0.0, .20, u)
			lens.global_transform = _start.interpolate_with(path, blend)
			lens.fov = lerpf(_start_fov, 52.0, blend)
		else:
			var p: Node3D = desk.rider()
			var home: Transform3D = p.cam.global_transform
			lens.global_transform = _view(1.0).interpolate_with(home, smoothstep(0.0, 1.0, (_t - GLIDE_S) / BACK_S))
			lens.fov = lerpf(52.0, p.cam.fov, smoothstep(0.0, 1.0, (_t - GLIDE_S) / BACK_S))
	if _t < GLIDE_S + (BACK_S if is_instance_valid(lens) else 0.0): return false
	_finish()
	return true

func _view(u: float) -> Transform3D:
	var e := smoothstep(0.0, 1.0, u)
	var at: Vector3 = _bend(EYE, e)
	var to: Vector3 = _bend(LOOK, e)
	return Transform3D(Basis(), _spot(at)).looking_at(_spot(to), Vector3.UP)

func _bend(p: Array, u: float) -> Vector3:
	var middle: Vector3 = p[1] * 2.0 - (p[0] + p[2]) * .5      # through the middle point, not past it
	return (p[0] as Vector3).lerp(middle, u).lerp(middle.lerp(p[2], u), u)

func _spot(v: Vector3) -> Vector3:
	var q: Vector2 = desk.site.at(Vector2(v.x, v.z))
	var trail: float = desk.site.height(desk.site.at(Vector2(0, 2.2)))
	return Vector3(q.x, trail + v.y, q.y)

func _pass_time(h: float, dt: float):
	var env: Node = desk.content.main.env
	if is_equal_approx(_from, _to): return
	_sky_t += dt
	if int(h * 4.0) != _quarter:
		_quarter = int(h * 4.0)
		env.set_hour(h)
	elif _sky_t > .1:
		_sky_t = 0.0
		env.hour = h
		env._update()

func _finish():
	_t = -1.0
	var env: Node = desk.content.main.env
	if not is_equal_approx(_from, _to): env.set_hour(_to)
	for q in _was_parked: if is_instance_valid(q): q.parked = _was_parked[q]
	_was_parked.clear()
	var p: Node3D = desk.rider()
	if is_instance_valid(lens):
		if lens.current and p and p.get("cam") is Camera3D: p.cam.make_current()
		lens.queue_free()
		_signs(true)
	lens = null

# The whole row from across the trail, from just high enough that nobody's head hides the sign.
func _take_picture():
	desk.sound("photo_shutter", null, -4.0)
	var today: Dictionary = desk.day
	var row: Dictionary = await PICTURE.take(desk, _spot(PICTURE_FROM), _spot(Vector3(.15, .95, -2.6)), 52.0, "Mary's bike valet", {"valet": true})
	desk.stage.pose(Vector3.INF)
	if is_same(today, desk.day): today["picture"] = str(row.get("file", ""))

# --- a print of it, for a moment at the end -------------------------------------------------------------------------
func show_picture(file: String) -> bool:
	if file == "" or not FileAccess.file_exists(file): return false
	var img := Image.load_from_file(file)
	if img == null or img.is_empty(): return false
	if is_instance_valid(_card): _card.queue_free()
	var view := get_viewport().get_visible_rect().size
	var tall := clampf(view.y * .46, 240.0, 620.0)
	var wide := tall * 1.42
	_card = Control.new()
	_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_card)
	var paper := Panel.new()
	var skin := StyleBoxFlat.new()
	skin.bg_color = Color("fbf4e4")
	skin.set_corner_radius_all(int(tall * .018))
	skin.shadow_color = Color(.12, .07, .03, .38)
	skin.shadow_size = int(tall * .045)
	skin.shadow_offset = Vector2(0, tall * .018)
	paper.add_theme_stylebox_override("panel", skin)
	paper.size = Vector2(wide, tall)
	paper.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_card.add_child(paper)
	var photo := TextureRect.new()
	photo.texture = ImageTexture.create_from_image(img)
	photo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	photo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	photo.position = Vector2.ONE * tall * .045
	photo.size = Vector2(wide - tall * .09, tall * .80)
	photo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	paper.add_child(photo)
	var words := Label.new()
	words.text = "A full rack at Mary's stand"
	words.add_theme_font_override("font", FONTS.bold())
	words.add_theme_font_size_override("font_size", int(tall * .066))
	words.add_theme_color_override("font_color", Color("5a3a22"))
	words.position = Vector2(tall * .06, tall * .865)
	paper.add_child(words)
	_card.position = Vector2(view.x - wide - view.x * .045, view.y * .215)      # under the mission card
	_card.pivot_offset = Vector2(wide, tall) * .5
	_card.rotation = .16
	_card.scale = Vector2.ONE * .7
	_card.modulate.a = 0.0
	var show := _card.create_tween()
	show.set_parallel(true)
	show.tween_property(_card, "rotation", .035, .5).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	show.tween_property(_card, "scale", Vector2.ONE, .5).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	show.tween_property(_card, "modulate:a", 1.0, .25)
	show.chain().tween_interval(SHOW_S - 1.0)
	show.chain().tween_property(_card, "modulate:a", 0.0, .45)
	show.tween_property(_card, "position:x", view.x, .45).set_ease(Tween.EASE_IN)
	show.chain().tween_callback(_card.queue_free)
	return true

# --- a short veil, when a day at the stand begins at another hour ------------------------------------------------------
func veil(change: Callable):
	if is_instance_valid(_veil): return
	_veil = ColorRect.new()
	_veil.color = Color(.05, .035, .02, 0.0)
	_veil.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_veil)
	var cover := _veil.create_tween()
	cover.tween_property(_veil, "color:a", 1.0, .35)
	cover.tween_callback(change)
	cover.tween_interval(.35)
	cover.tween_property(_veil, "color:a", 0.0, .7)
	cover.tween_callback(_veil.queue_free)

func covering() -> bool:
	return is_instance_valid(_veil)

func veiled() -> bool:
	return is_instance_valid(_veil) and _veil.color.a > .5

func stop():
	if _t >= 0.0: _finish()
	if is_instance_valid(_card): _card.queue_free()
	if is_instance_valid(_veil): _veil.queue_free()
	_veil = null
