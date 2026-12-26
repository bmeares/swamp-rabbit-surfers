extends Control
# What a friend's own buttons do at this moment: the same cream card and green buttons as player 1's prompt, in the friend's
# part of the picture. It is drawn again only when the words change.
const HUD := preload("res://ui/hud.gd")
const ART := preload("res://ui/hud_art.gd")
const P := preload("res://ui/palette.gd")
const PROMPTS := preload("res://ui/input_prompts.gd")
const PAD := {"use": "X", "cycle_mode": "Y", "jump": "A", "photo": "RB", "dive": "B"}
const TALL := 46.0
const PX := 20
const GAP := 18.0
var _items: Array = []
var _drawn: Array = []     # [[x, width of the button, button, words], ...]
var _guest := true
var _on := false

func _init():
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	modulate.a = 0.0
	visible = false

# items: [[action, words], ...]. guest: somebody on a second gamepad; player 1 may also sit at the keyboard.
func put(items: Array, guest := true):
	_on = not items.is_empty()
	if not _on or (items == _items and guest == _guest): return     # the words stay while the card goes
	_items = items
	_guest = guest
	_drawn.clear()
	var x := GAP
	for item: Array in items:
		var button := _button(item[0])
		var wide := maxf(30.0, ART.bold().get_string_size(button, HORIZONTAL_ALIGNMENT_LEFT, -1, 19).x + 16.0)
		_drawn.append([x, wide, button, item[1]])
		x += wide + 8.0 + ART.body().get_string_size(item[1], HORIZONTAL_ALIGNMENT_LEFT, -1, PX).x + GAP
	size = Vector2(x, TALL)
	queue_redraw()

func _button(action: String) -> String:
	if _guest or PROMPTS.device() == "pad": return PAD.get(action, "")
	return PROMPTS.key("interact" if action == "dive" else action)

func _process(dt: float):
	modulate.a = move_toward(modulate.a, 1.0 if _on else 0.0, dt * 6.0)
	visible = modulate.a > 0.0

# room: the part of the picture that is his. In a picture for everybody the card stands over his line at the lower left.
func place(room: Rect2, corner := Vector2.INF):
	if _drawn.is_empty(): return
	var k := minf(1.0, minf((room.size.x - 24.0) / size.x, room.size.y * .15 / TALL))
	scale = Vector2.ONE * k
	position = (corner if corner.is_finite() else Vector2(room.get_center().x - size.x * k * .5, room.end.y - 40.0 - TALL * k)).round()

func _draw():
	draw_style_box(ART.sign(P.PAPER, 23, 0, 0), Rect2(Vector2.ZERO, size))
	for d: Array in _drawn:
		draw_set_transform(Vector2(d[0], 0.0))
		HUD.key_glyph(self, Vector2(d[1] * .5, TALL * .5), "pad", d[2])
		draw_set_transform(Vector2.ZERO)
		draw_string(ART.body(), Vector2(d[0] + d[1] + 8.0, TALL * .5 + 7.0), d[3], HORIZONTAL_ALIGNMENT_LEFT, -1, PX, P.INK)
