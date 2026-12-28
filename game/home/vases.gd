extends Node
# Flowers on her table: she carries a bunch home and puts it in the blue vase, on any table, chest or on the mantel. It
# stands there for four mornings; after that the vase is back in the cupboard. Kept in save.home.vase {on, x, z, kind, left}.
const FLOWERS = preload("res://home/flowers.gd")
const SOUNDS = preload("res://home/sounds.gd")
const ROOM = preload("res://home/room.gd")
const MORNINGS := 4

var home: Node
var _node: Node3D

func _ready():
	name = "Vases"

func vase() -> Dictionary:
	var v = home.state().get("vase", {})
	return v if v is Dictionary else {}

func _friends() -> Node:
	return get_tree().get_first_node_in_group("friends")

func carrying() -> bool:
	if not vase().is_empty() or home.placed_n(home.VASE.ID) > 0: return false
	var friends := _friends()
	return friends != null and int(friends.bag().get("wildflowers", 0)) > 0

# Every top with room for a vase: {on, middle, half}. The mantel always has some: its keepsakes are half a cell wide, so
# with the shelf full the vase stands between the two in the middle.
func tables() -> Array:
	var out: Array = []
	if not vase().is_empty() or home.placed_n(home.VASE.ID) > 0: return out
	var tops := [home.MANTEL]
	for r in home.state().placed:
		if home.is_surface(r): tops.append(int(r.uid))
	for on: int in tops:
		var cells: Array = home.surface_cells(on)
		if _free_cell(on, cells).x < 0 and on != home.MANTEL: continue
		var low := Vector2(99, 99)
		var high := Vector2(-99, -99)
		for c: Vector2i in cells:
			var at := ROOM.cell_center(c)
			low = low.min(Vector2(at.x, at.z))
			high = high.max(Vector2(at.x, at.z))
		out.append({"on": on, "middle": Vector3((low.x + high.x) * .5, 0, (low.y + high.y) * .5), "half": (high - low) * .5 + Vector2.ONE * ROOM.CELL * .5})
	return out

func _free_cell(on: int, cells: Array) -> Vector2i:
	var taken := {}
	for r in home.state().placed:
		if int(r.get("on", -1)) == on:
			for c in home.rec_cells(r): taken[c] = true
	var middle := Vector2.ZERO
	for c: Vector2i in cells: middle += Vector2(c) / maxi(1, cells.size())
	var best := Vector2i(-1, -1)
	var least := 99.0
	for c: Vector2i in cells:
		var d := middle.distance_to(Vector2(c))
		if not taken.has(c) and d < least:
			least = d
			best = c
	return best

func put(spot: Dictionary):
	var friends := _friends()
	if friends == null or not carrying(): return
	var bag: Dictionary = friends.bag()
	bag.wildflowers = int(bag.wildflowers) - 1
	if int(bag.wildflowers) <= 0: bag.erase("wildflowers")
	home.state().vase = {"on": spot.on, "x": -1, "z": -1, "kind": str(home.state().get("bunch", "")), "left": MORNINGS}
	draw()
	SOUNDS.play(self, "vase", -9.0)
	home.main.msg = "There. That brightens the whole room."
	home.living.survey()
	home.commit("")

func morning():
	var v := vase()
	if v.is_empty(): return
	v.left = int(v.get("left", 1)) - 1
	if int(v.left) <= 0: home.state().vase = {}
	draw()

# After every change in the room. A table that has gone gives the flowers back; one that has filled up makes room elsewhere on it.
func draw():
	if is_instance_valid(_node): _node.queue_free()
	_node = null
	var v := vase()
	if v.is_empty() or home.placed_n(home.VASE.ID) > 0 or not is_instance_valid(home.room): return
	var on := int(v.on)
	var cells: Array = home.surface_cells(on)
	var here := Vector2i(int(v.x), int(v.z))
	var taken := false
	for r in home.state().placed:
		if int(r.get("on", -1)) == on and here in home.rec_cells(r): taken = true
	if here not in cells or taken: here = _free_cell(on, cells)
	var between: bool = here.x < 0 and on == home.MANTEL
	if here.x < 0 and not between:
		var friends := _friends()
		if friends: friends.add_gift("wildflowers")
		home.state().vase = {}
		return
	v.x = here.x
	v.z = here.y
	_node = FLOWERS.bunch(str(v.get("kind", "")), true)
	var spot: Vector3 = (ROOM.cell_center(cells[cells.size() / 2 - 1]) + ROOM.cell_center(cells[cells.size() / 2])) * .5 if between else ROOM.cell_center(here)
	_node.position = spot + Vector3.UP * home.surface_top(on)
	_node.rotation.y = PI * .5 if on == home.MANTEL else 0.0
	_node.scale = Vector3.ONE * 1.25
	home.room.decor_root.add_child(_node)
