extends CanvasLayer
# What Santa says, in the same cream card the neighbors speak in: over his head, or at the edge of the picture while he is out
# of it. One line at a time, and every rider on this screen can read it in her own part of the picture.
const CARD = preload("res://ui/speech_card.gd")
const STAY := 3.6           # s, longer for long lines
const HEAD := Vector3(0, 2.36, 0)
var who: Node3D             # whose head it is
var speaker := "Santa"      # and the name on the card
var christmas: Node
var _lines: Array = []
var _left := 0.0
var _pause := 0.0
var _cards := {}            # rider -> card
var _words := ""

func _ready():
	name = "SantaVoice"
	layer = 1                   # over the split screens, under the HUD

func say(words: String, at_once := false):
	if at_once:
		_lines.clear()
		_left = minf(_left, .25)
	if _lines.size() < 3: _lines.append(words)

func quiet() -> bool:
	return _lines.is_empty() and _left <= 0.0

func _process(dt: float):
	_left -= dt
	if _left <= 0.0:
		_pause -= dt
		if _pause <= 0.0 and not _lines.is_empty():
			_words = _lines.pop_front()
			_left = STAY + maxf(0.0, _words.length() - 34) * .045
			_pause = .7
			for card: Control in _cards.values(): card.put(speaker, _words)
	if _left <= 0.0 and _cards.is_empty(): return
	var riders: Array = christmas.ev.main().local_riders()
	for r in _cards.keys():                  # without a type: at the title screen the rider is gone already
		if is_instance_valid(r) and r in riders: continue
		_cards[r].queue_free()
		_cards.erase(r)
	for r: Node3D in riders:
		if not _cards.has(r):
			_cards[r] = CARD.new()
			add_child(_cards[r])
			_cards[r].put(speaker, _words)
		_follow(r, _cards[r], dt)

func _follow(r: Node3D, card: Control, dt: float):
	var hears := _left > 0.0 and is_instance_valid(who) and r.global_position.distance_squared_to(who.global_position) < 2500.0
	card.modulate.a = move_toward(card.modulate.a, 1.0 if hears else 0.0, dt * 6.0)
	if card.modulate.a <= 0.0 or not is_instance_valid(who): return
	var rect: Rect2 = christmas.room_of(r)
	var coop: Node = christmas.ev.main().get("coop")
	var cam: Camera3D = r.get("cam") if coop and coop.split_active() else get_viewport().get_camera_3d()
	if coop and coop.split_active() and r == christmas.ev.main().me(): cam = coop.p1_view().get("cam")
	if not is_instance_valid(cam): return
	var head: Vector3 = who.global_transform * HEAD
	var room := rect.grow_individual(-18, -86, -18 - minf(236.0, rect.size.x * .3), -150)      # the map and the notices stay free
	if cam.is_position_behind(head):
		var right: bool = cam.global_basis.x.dot(head - cam.global_position) > 0.0
		card.place(Vector2(room.end.x if right else room.position.x, room.position.y + room.size.y * .42), room, true)
		return
	var tip: Vector2 = rect.position + cam.unproject_position(head) * rect.size / cam.get_viewport().get_visible_rect().size
	card.place(tip, room, not rect.has_point(tip))
