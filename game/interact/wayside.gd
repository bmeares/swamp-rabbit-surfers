extends RefCounted
# Trail boards, signs and travel points share the Use button with the bell. The prompt and the press both ask here, so the
# button does what the pill says. On wheels above walking pace she is only passing: Use stays the bell and nothing flashes
# up. A sign she has not read yet comes before fast travel.
const PASSING := 3.5     # m/s, the pace at which doors and e-bike docks stop offering too (content.npc_prompt)
const LOOK_MS := 250     # looks round four times a second

var _until := 0
var _board := []
var _travel := false

static func passing(p: Node3D) -> bool:
	return p.mode != "walk" and absf(p.speed) > PASSING

func _look(main: Node, p: Node3D) -> void:
	var now := Time.get_ticks_msec()
	if now < _until: return
	_until = now + LOOK_MS
	_board = []
	_travel = false
	if passing(p): return
	_board = main.get_node("World").near_kiosk(p.global_position)
	if main.content and main.content.in_a_task(): return   # a relay runs past travel points: no offers in the middle of it
	_travel = _board.is_empty() and main.near_travel_point(p.global_position) and not _unread(main, p) and main._travel_allowed(main.multiplayer.get_unique_id())

# The trail board in reach: [read point, board xz, trailhead], or [].
func board(main: Node, p: Node3D) -> Array:
	_look(main, p)
	return _board

func travel(main: Node, p: Node3D) -> bool:
	_look(main, p)
	return _travel

func _unread(main: Node, p: Node3D) -> bool:
	var lore := main.get_node_or_null("/root/Events/Lore")
	if lore == null: return false
	var here := Vector2(p.global_position.x, p.global_position.z)
	var found: Array = main.save.get("found", [])
	for spot in lore.spots:
		if here.distance_to(spot[0]) < spot[1]:
			return spot[2].any(func(c): return "lore:" + str(c.id) not in found)
	return false
