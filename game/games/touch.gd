extends CanvasLayer
## Phones and tablets: a stick under the left thumb, buttons under the right one. The seat with device TOUCH reads `down` and `stick`.
signal area_changed(area: Rect2)
const KIT := preload("res://games/kit.gd")
const BUTTON := preload("res://games/button.gd")
# The shorter safe edge is 800 units. Two 68-radius faces plus their thumb margins fit a 180-unit pitch.
const REACH := 1.3
const STICK := 88.0
static var stick := Vector2.ZERO
static var down := {}
var show_node: Node
var area := Rect2()
var _k := 1.0
var _pad: Control
var _stick_id := -1
var _from := Vector2.ZERO
var _at := Vector2.ZERO
var _held := {}          # finger -> button
var _taps := {}          # completed taps between physics ticks
var _spots := {}         # button -> [middle, radius]
var _buttons_now := []

# A menu keeps its own design width as the device turns. The connection belongs to
# the menu's frame so closing the menu also removes its resize callback.
class Frame extends Control:
	func fit(rect: Rect2, width: float, footer: float):
		var k := minf(rect.size.x / width, rect.size.y / 800.0)
		position = rect.position
		scale = Vector2.ONE * k
		size = rect.size / k
		# Center above A/B when the buttons don't fit on either side of the menu.
		if size.x < width + 400: size.y -= footer

func frame(parent: Node, width := 800.0, footer := 0.0) -> Control:
	var f := Frame.new()
	f.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(f)
	area_changed.connect(f.fit.bind(width, footer))
	f.fit(area, width, footer)
	return f

# The shared games frame the whole group. On a tall screen their camera reaches
# its distance limit before the outer players fit. Keep at least the 4:3 field width.
func frame_game(cam: Camera3D):
	var fov := cam.fov
	var fit := func(_area: Rect2):
		var aspect := cam.get_viewport().get_visible_rect().size.aspect()
		var widen := (4.0 / 3.0) / aspect
		cam.fov = fov if widen <= 1.0 else rad_to_deg(2 * atan(tan(deg_to_rad(fov * .5)) * widen))
	area_changed.connect(fit)
	cam.tree_exiting.connect(area_changed.disconnect.bind(fit))
	fit.call(area)

static func wanted() -> bool: return OS.has_feature("mobile") or OS.has_feature("web_android") or OS.has_feature("web_ios") or "--touch" in OS.get_cmdline_user_args()

static func scale_for(rect: Rect2) -> float:
	return minf(rect.size.x, rect.size.y) / 800.0

func _ready():
	layer = 45
	process_mode = Node.PROCESS_MODE_ALWAYS
	process_physics_priority = -1 # publish input before Show reads each seat
	_pad = Control.new()
	_pad.set_anchors_preset(Control.PRESET_FULL_RECT)
	_pad.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_pad.draw.connect(_paint)
	add_child(_pad)
	get_viewport().size_changed.connect(_fit)
	_fit()

func _fit():
	var rect := get_viewport().get_visible_rect()
	var ins: Array = load("res://ui/hud.gd").safe_insets(get_viewport())
	var safe := rect.grow_individual(-ins[0], -ins[1], -ins[2], -ins[3])
	if safe != area: _layout(safe)

func _buttons() -> Array:
	if show_node.phase == "card": return ["a"]
	if show_node.curtain.closed: return []
	if show_node.phase == "lobby":
		return show_node.place.touch_buttons() if show_node.place else []
	if get_tree().paused or (show_node.get("pause") and show_node.pause._box): return ["a", "b", "start"]
	if show_node.phase in ["play", "count"] and show_node.game.begins_with("cup"):
		return ["rt", "lt", "rb", "x", "start"]
	if show_node.phase in ["play", "count", "podium"]: return ["a", "x", "start"]
	if show_node.phase == "trail": return ["a", "start"]
	if show_node.phase == "places": return ["a", "b"] if show_node.plan.mode == "one" else ["a"]
	return []

func _uses_stick() -> bool:
	return show_node.phase in ["lobby", "play", "count"] or ("b" in _spots and "start" in _spots)

func _layout(rect: Rect2):
	if not rect.has_area(): return
	_release()
	_buttons_now = _buttons()
	_spots.clear()
	if area != rect:
		area = rect
		_k = scale_for(area)
		area_changed.emit(area)
	var bottom := area.end - Vector2(108, 146) * _k
	if show_node.phase in ["card", "trail", "places"]: bottom.y += 38 * _k
	var left := Vector2.LEFT * 180 * _k
	var up := Vector2.UP * 180 * _k
	var corner := Vector2(area.end.x, area.position.y) + Vector2(-72, 72) * _k
	for b in _buttons_now:
		var p := bottom
		match b:
			"start": p = corner
			"b": p += left if _buttons_now == ["a", "b"] else up
			"lt": p += up
			"rb": p = bottom + left if "rt" in _buttons_now else corner
			"x": p += left + (up if "rt" in _buttons_now else Vector2.ZERO)
			"y": p += left + up
		_spots[b] = [p, (48.0 if p == corner else 68.0) * _k]
	_pad.queue_redraw()

func _release():
	_stick_id = -1
	_held.clear()
	_taps.clear()
	stick = Vector2.ZERO
	down = {}

func _exit_tree(): _release()

func _notification(what: int):
	if what in [NOTIFICATION_APPLICATION_FOCUS_OUT, NOTIFICATION_APPLICATION_PAUSED]: _release()
	if what == NOTIFICATION_APPLICATION_FOCUS_IN and is_inside_tree() and _pad: _fit()

func _physics_process(_dt: float):
	if _buttons_now != _buttons(): _layout(area)
	var d := (_at - _from) / (STICK * _k) if _stick_id >= 0 else Vector2.ZERO
	stick = d.limit_length(1.0) if d.length() > .15 else Vector2.ZERO
	down = _taps
	_taps = {}
	for f in _held: down[_held[f]] = true
	_pad.queue_redraw()

func _input(e: InputEvent):
	if e is InputEventScreenTouch:
		if not e.pressed or e.canceled:
			if e.index == _stick_id: _stick_id = -1
			var button: String = _held.get(e.index, "")
			if not e.canceled and button != "" and button not in down: _taps[button] = true
			_held.erase(e.index)
			return
		if _spots.is_empty() or not area.has_point(e.position): return
		for b in _spots:
			if e.position.distance_to(_spots[b][0]) <= _spots[b][1] * REACH:
				_held[e.index] = b
				return
		if _uses_stick() and e.position.x < area.get_center().x and _stick_id < 0:
			_stick_id = e.index
			_from = e.position; _at = e.position
	elif e is InputEventScreenDrag and e.index == _stick_id:
		_at = e.position
		var far := _at - _from
		var r := STICK * _k
		if far.length() > r * 1.4: _from = _at - far.normalized() * r * 1.4      # the stick follows the thumb

func _paint():
	if _spots.is_empty(): return
	if _uses_stick():
		var r := STICK * _k
		var c := _from if _stick_id >= 0 else Vector2(area.position.x, area.end.y) + Vector2(148, -164) * _k
		_pad.draw_circle(c, r, Color(KIT.INK, .28))
		_pad.draw_arc(c, r, 0, TAU, 48, Color(KIT.PAPER, .6), 3 * _k, true)
		_pad.draw_circle(c + stick * r, r * .42, Color(KIT.PAPER, .75))
	var f := KIT.text_font(800)
	for b in _spots:
		var on: bool = b in down
		var p: Vector2 = _spots[b][0]
		var q: float = _spots[b][1]
		_pad.draw_circle(p, q, Color(BUTTON.FACE.get(b, KIT.PLUM), .95 if on else .62))
		_pad.draw_arc(p, q, 0, TAU, 40, Color(KIT.PAPER, .85), 3 * _k, true)
		var t: String = "II" if b == "start" else b.to_upper()
		if "rt" in _spots: t = BUTTON.DRIVING.get(b, t)
		var px := int(q * (.95 if t.length() < 3 else .6))
		_pad.draw_string(f, p + Vector2(-f.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x * .5, px * .35), t, HORIZONTAL_ALIGNMENT_LEFT, -1, px, KIT.PAPER)
