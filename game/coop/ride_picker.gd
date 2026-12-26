extends CanvasLayer
# A friend's own little list of rides, in his own part of the picture: hold Y, choose with the D-pad, let go. While he rolls he
# rolls on and the stick keeps steering; standing, the stick chooses as well. player.gd asks it the same questions as the big
# list of player 1 (ui/vehicle_selector.gd), whose pictures and names it borrows.
const LIST := preload("res://ui/vehicle_selector.gd")
const ART := preload("res://ui/hud_art.gd")
const P := preload("res://ui/palette.gd")
const STEP := 62.0          # px between two pictures
const SEEN := 2             # on either side of the one in the middle
const CARD := Vector2(330.0, 118.0)
const AGAIN_S := .34        # s until a held stick goes on
var is_open := false        # true: the rider stands still for it
var coop: Node
var rider: Node3D
var _card := Control.new()
var _rides: Array = []
var _at := 0
var _slide := 0.0
var _up := false
var _stick := 0.0
var _pictures: CanvasLayer = LIST.new()        # draws the little bicycles, is never shown itself

func _init(of: Node, who: Node3D):
	coop = of
	rider = who
	name = "RidePicker"
	layer = 5

func _ready():
	_card.size = CARD
	_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_card.draw.connect(_draw_card)
	add_child(_card)
	visible = false
	set_process(false)

func _notification(what: int):
	if what == NOTIFICATION_PREDELETE: _pictures.free()

func open_selector(choices: Array):
	if _up: return
	_rides = choices.filter(func(c): return c.available and c.id != "plane").map(func(c): return c.id)
	_at = maxi(0, _rides.find(rider.mode))
	_slide = _at
	_stick = AGAIN_S
	_up = true
	is_open = absf(rider.speed) < .6
	visible = true
	set_process(true)

func hide_selector():
	_up = false
	is_open = false
	visible = false
	set_process(false)

func _input(e: InputEvent):
	if not _up or not is_instance_valid(rider): return
	var mine: String = rider.input_prefix
	if e.is_action_released(mine + "cycle_mode"):
		var id: String = _rides[_at]
		rider._mode_armed = false
		hide_selector()
		if id != rider.mode: rider.select_vehicle(id)
	elif e.is_action_pressed(mine + "dive"):
		rider._mode_armed = false
		hide_selector()
	elif e is InputEventJoypadButton and e.pressed and e.is_action(mine + "photo_frame"): _go(-1)        # D-pad left
	elif e is InputEventJoypadButton and e.pressed and e.is_action(mine + "read_book"): _go(1)         # D-pad right
	else: return
	get_viewport().set_input_as_handled()

func _go(way: int):
	_at = posmod(_at + way, _rides.size())
	_card.queue_redraw()

func _process(dt: float):
	if not is_instance_valid(rider): return
	if is_open:
		var x: float = rider._iax("move_left", "move_right")
		if absf(x) < .4: _stick = 0.0
		else:
			_stick -= dt
			if _stick <= 0.0:
				_stick = AGAIN_S
				_go(1 if x > 0.0 else -1)
	var gap := wrapf(_at - _slide, -_rides.size() * .5, _rides.size() * .5)
	if absf(gap) > .002:
		_slide += gap * minf(1.0, dt * 14.0)
		_card.queue_redraw()
	var room: Rect2 = coop.room_of(rider)
	var k := minf(1.0, (room.size.x - 20.0) / CARD.x)
	var bottom := 100.0
	if coop.split_active():
		k = minf(k, room.size.y * .30 / CARD.y)
		bottom = 9.0
	_card.scale = Vector2.ONE * k
	_card.position = (Vector2(room.get_center().x - CARD.x * k * .5, room.end.y - bottom - CARD.y * k)).round()

func _draw_card():
	_card.draw_style_box(ART.sign(P.PAPER, 24, 0, 0), Rect2(Vector2.ZERO, CARD))
	var middle := Vector2(CARD.x * .5, 48.0)
	var n := _rides.size()
	for i in n:
		var off := wrapf(i - _slide, -n * .5, n * .5)
		if absf(off) > SEEN + .5: continue
		var near := clampf(1.0 - absf(off), 0.0, 1.0)
		var at := middle + Vector2(off * STEP, 0.0)
		_card.draw_circle(at, 25.0 + 6.0 * near, P.WALNUT.lerp(coop.COLORS[rider.coop_index - 1].darkened(.35), near), true, -1, true)
		_card.draw_set_transform(at - Vector2(16.5, 14.0) * (.9 + .25 * near), 0.0, Vector2.ONE * (.9 + .25 * near))
		_pictures._draw_icon(_card, _rides[i])
		_card.draw_set_transform(Vector2.ZERO)
	for side: float in [-1.0, 1.0]:
		var tip := middle + Vector2(side * (CARD.x * .5 - 9.0), 0.0)
		_card.draw_colored_polygon(PackedVector2Array([tip, tip - Vector2(side * 8.0, 7.0), tip - Vector2(side * 8.0, -7.0)]), P.LEATHER)
	_card.draw_string(ART.bold(), Vector2(0.0, 105.0), LIST.NAMES.get(_rides[_at], _rides[_at]), HORIZONTAL_ALIGNMENT_CENTER, CARD.x, 21, P.INK)
