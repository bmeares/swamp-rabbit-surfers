extends CanvasLayer
# Words over people's heads in the story chapters, in the cream card every neighbor in town speaks in (ui/speech_card.gd).
# Every speaker has a card of their own. It keeps its size, waits at the edge of the picture once she has ridden past, and
# never covers or wipes somebody else's. On a divided screen every rider reads it in her own part.
const CARD = preload("res://ui/speech_card.gd")
const TOP := .25             # of the picture: the mission card and the score under it stay free
const RIGHT := 236.0         # px: the map and the notices
const FOOT := 150.0          # px: captions and prompts
const EDGE := 18.0
const GAP := 8.0
const FADE := 6.0            # per second
var main: Node
var calls: Node              # a chapter's captions (say, caption, clear_captions): words of somebody who is not there
var held := false            # a menu or a scene is up: nobody speaks, and no word is lost
var _talk: Array = []        # {node, who, words, left: s, up: m over the feet, a: how clear, cards: {rider's instance id: card}}
var _lines: Array = []       # [who, words, seconds, over whose head (null: a call), up], waiting for their turn

func _init(owner_main: Node):
	main = owner_main
	name = "Voices"
	layer = 1                # over the divided screens, under the signs

# One after the other: nobody talks over anybody. With `by` the words stand over that head; without, they are a call.
func turn(who: String, words: String, seconds: float, by: Node3D = null, up := 2.0):
	_lines.append([who, words, seconds, by, up])
	_next()

func _next():
	if _lines.is_empty() or calls.caption.visible or not quiet(): return
	var line: Array = _lines.pop_front()
	if line[3] == null: calls.say(line[0], line[1], line[2])
	elif is_instance_valid(line[3]): say(line[3], line[0], line[1], line[2], line[4])

# Whether somebody is speaking or about to.
func talking() -> bool:
	return not _lines.is_empty() or not quiet() or calls.caption.visible

# Over `node`, `up` metres above its feet, at once. Whoever says a second thing takes back the first.
func say(node: Node3D, who: String, words: String, seconds: float, up := 2.0):
	var row := _row(node)
	if row.is_empty():
		row = {"node": node, "a": 0.0, "cards": {}}
		_talk.append(row)
	row.merge({"who": who, "words": words, "left": seconds, "up": up}, true)
	for card: Control in row.cards.values(): card.put(who, words)

func speaking(node: Node3D) -> bool:
	return float(_row(node).get("left", 0.0)) > 0.0

func quiet() -> bool:
	for row: Dictionary in _talk: if row.left > 0.0: return false
	return true

# What is up now goes at the latest in so many seconds: she has ridden on, or somebody else has the word.
func hurry(node: Node3D, seconds := 0.0):
	var row := _row(node)
	if not row.is_empty(): row.left = minf(row.left, seconds)

# Something new begins: older words give way.
func hush():
	_lines.clear()
	if calls: calls.clear_captions()
	for row: Dictionary in _talk: row.left = 0.0

func _row(node: Node3D) -> Dictionary:
	for row: Dictionary in _talk: if row.node == node: return row
	return {}

func _process(dt: float):
	if not held and not _lines.is_empty(): _next()
	if not held and (not _talk.is_empty() or (calls and calls.caption.visible)): main.content.notes_wait()   # a note in the corner would lie over their words
	if _talk.is_empty(): return
	visible = not held
	if held: return
	var riders: Array = main.local_riders()
	for row: Dictionary in _talk.duplicate():
		var here := is_instance_valid(row.node)
		row.left = row.left - dt if here else 0.0
		row.a = move_toward(row.a, 1.0 if row.left > 0.0 else 0.0, dt * FADE)
		var over: bool = not here or (row.left <= 0.0 and row.a <= 0.0)
		if over: _talk.erase(row)
		for id: int in row.cards.keys():
			if not over and riders.any(func(r): return r.get_instance_id() == id): continue
			row.cards[id].queue_free()
			row.cards.erase(id)
	for rider: Node3D in riders: _show(rider)

func _show(rider: Node3D):
	var view := _view(rider)
	var id := rider.get_instance_id()
	if view.is_empty():
		for row: Dictionary in _talk: if row.cards.has(id): row.cards[id].modulate.a = 0.0
		return
	var rect: Rect2 = view.rect
	var lens: Camera3D = view.cam
	var eye := lens.get_global_transform_interpolated().orthonormalized().affine_inverse()
	var half := tan(deg_to_rad(lens.fov) * .5)
	var room := Rect2(rect.position + Vector2(EDGE, rect.size.y * TOP), rect.size - Vector2(EDGE * 2.0 + minf(RIGHT, rect.size.x * .3), rect.size.y * TOP + FOOT))
	var taken: Array[Rect2] = []
	for pass_edge: bool in [false, true]:      # first the ones in the picture, then whoever waits at its edge
		for row: Dictionary in _talk:
			var head: Vector3 = eye * (row.node.get_global_transform_interpolated().origin + Vector3.UP * row.up)
			var behind := head.z > -.4
			var tip := rect.position + Vector2(rect.size.x * (0.0 if head.x < 0.0 else 1.0), rect.size.y * .45)
			if not behind: tip = rect.get_center() + Vector2(head.x, -head.y) / (-head.z * half) * rect.size.y * .5
			var out := behind or tip.x < rect.position.x or tip.x > rect.end.x
			if out != pass_edge: continue
			if not row.cards.has(id):
				row.cards[id] = CARD.new()
				add_child(row.cards[id])
				row.cards[id].put(row.who, row.words)
			var card: Control = row.cards[id]
			card.modulate.a = row.a
			card.place(tip, room, out)
			for other in taken:
				if other.intersects(Rect2(card.position, card.size)): card.position.y = other.end.y + GAP
			taken.append(Rect2(card.position, card.size))

# {cam, rect}: the camera and the part of the screen that belong to this rider; empty when somebody else's picture shows her too.
func _view(rider: Node3D) -> Dictionary:
	var coop: Node = main.get("coop")
	if coop and coop.split_active():
		if rider == main.me(): return coop.p1_view()
		var own = rider.get("cam")
		if not is_instance_valid(own): return {}
		var box: Control = own.get_viewport().get_parent().get_parent()
		return {"cam": own, "rect": Rect2(box.position, box.size)}
	var cam := get_viewport().get_camera_3d()
	if rider != main.me() or not is_instance_valid(cam): return {}
	return {"cam": cam, "rect": Rect2(Vector2.ZERO, get_viewport().get_visible_rect().size)}
