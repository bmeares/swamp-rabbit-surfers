extends CanvasLayer
## Phones and tablets: a stick under the left thumb, buttons under the right one. The seat with device TOUCH reads `down` and `stick`.
const KIT := preload("res://games/kit.gd")
const BUTTON := preload("res://games/button.gd")
static var stick := Vector2.ZERO
static var down := {}
var show_node: Node
var _pad: Control
var _stick_id := -1
var _from := Vector2.ZERO
var _at := Vector2.ZERO
var _held := {}          # finger -> button
var _spots := {}         # button -> [middle, radius]
var _set := ""

static func wanted() -> bool: return OS.has_feature("mobile") or OS.has_feature("web_android") or OS.has_feature("web_ios") or "--touch" in OS.get_cmdline_user_args()

func _ready():
	layer = 45
	process_mode = Node.PROCESS_MODE_ALWAYS
	_pad = Control.new()
	_pad.set_anchors_preset(Control.PRESET_FULL_RECT)
	_pad.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_pad.draw.connect(_paint)
	add_child(_pad)

func _buttons() -> Array:
	if show_node.phase == "lobby": return ["a", "b", "x", "y"]
	if show_node.phase in ["play", "count"] and not get_tree().paused:
		var out := ["a", "x", "start"]
		if show_node.game.begins_with("cup"): out = ["rt", "lt", "rb", "x", "start"]
		return out
	return ["a", "b", "start"]

func _layout():
	var v := _pad.get_viewport_rect().size
	var u := v.y / 100.0
	var places := {"a": Vector2(-15, -17), "x": Vector2(-34, -13), "b": Vector2(-15, -37), "y": Vector2(-34, -33), "rt": Vector2(-15, -17), "rb": Vector2(-36, -14), "lt": Vector2(-15, -40), "start": Vector2(-7, 8)}
	_spots.clear()
	for b in _buttons():
		var p: Vector2 = places[b] * u
		_spots[b] = [Vector2(v.x + p.x, p.y if b == "start" else v.y + p.y), (5.0 if b == "start" else 9.0) * u]

func _process(_dt: float):
	var now := "".join(_buttons()) + str(_pad.size)
	if now != _set:
		_set = now
		_held.clear()
		_layout()
	var d := (_at - _from) / (_pad.size.y * .11) if _stick_id >= 0 else Vector2.ZERO
	stick = d.limit_length(1.0) if d.length() > .15 else Vector2.ZERO
	down = {}
	for f in _held: down[_held[f]] = true
	_pad.queue_redraw()

func _input(e: InputEvent):
	if e is InputEventScreenTouch:
		if not e.pressed:
			if e.index == _stick_id: _stick_id = -1
			_held.erase(e.index)
			return
		for b in _spots:
			if e.position.distance_to(_spots[b][0]) < _spots[b][1] * 1.3:
				_held[e.index] = b
				return
		if e.position.x < _pad.size.x * .5 and _stick_id < 0:
			_stick_id = e.index
			_from = e.position; _at = e.position
	elif e is InputEventScreenDrag and e.index == _stick_id:
		_at = e.position
		var far := _at - _from
		var r := _pad.size.y * .11
		if far.length() > r * 1.4: _from = _at - far.normalized() * r * 1.4      # the stick follows the thumb

func _paint():
	if show_node.curtain.closed and show_node.phase != "card": return
	var r := _pad.size.y * .11
	var c := _from if _stick_id >= 0 else Vector2(r * 1.7, _pad.size.y - r * 1.7)
	_pad.draw_circle(c, r, Color(KIT.INK, .28))
	_pad.draw_arc(c, r, 0, TAU, 48, Color(KIT.PAPER, .6), 3, true)
	_pad.draw_circle(c + stick * r, r * .42, Color(KIT.PAPER, .75))
	var f := KIT.text_font(800)
	for b in _spots:
		var on: bool = b in down
		var p: Vector2 = _spots[b][0]
		var q: float = _spots[b][1]
		_pad.draw_circle(p, q, Color(BUTTON.FACE.get(b, KIT.PLUM), .95 if on else .62))
		_pad.draw_arc(p, q, 0, TAU, 40, Color(KIT.PAPER, .85), 3, true)
		var t: String = {"start": "II", "rt": "Go", "lt": "Stop", "rb": "Hop"}.get(b, b.to_upper())
		var px := int(q * (.95 if t.length() < 3 else .6))
		_pad.draw_string(f, p + Vector2(-f.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x * .5, px * .35), t, HORIZONTAL_ALIGNMENT_LEFT, -1, px, KIT.PAPER)
