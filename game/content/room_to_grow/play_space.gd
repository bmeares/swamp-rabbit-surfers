extends RefCounted
# The new play space: where everything of opening day stands. The rider faces the line of children (`face`); the lens looks at
# both from the side, and behind them, away from it (`back`), stand the table with the toys, the tower, the sand and the rest.
# Looks for the direction with the most room once, a little every tick, and keeps it in the save: the place stays as it was.
const RULES = preload("res://content/room_to_grow/rules.gd")
const PROPS = preload("res://content/room_to_grow/props.gd")
const CANOPY = preload("res://camera/canopy.gd")
const WAYS := 12
# Every place here: x along `face` from where she stands, y along `back`. [model, place, room it needs]
const THINGS := [["table", Vector2(.75, 1.2), .9], ["sandbox", Vector2(-2.3, 5.2), 1.4], ["play", Vector2(4.6, 6.6), 1.4], ["craft", Vector2(8.0, 5.4), 1.2],
	["stumps", Vector2(1.2, 7.6), .8], ["garden", Vector2(8.2, 9.2), 1.1], ["bunting", Vector2(1.6, 9.6), .6], ["sign", Vector2(-4.6, 8.2), .8]]
const TOYS := {"ball": -.95, "blocks": -.32, "paint": .32, "books": .95}   # along the table
const TABLE_TOP := .64
const TINA := Vector2(.75, 2.0)
const BIKE := Vector2(-3.7, 2.4)
const LINE := Vector2(1.6, 0)          # the child whose turn it is; the others behind
const LINE_GAP := 1.0
const AWAY := Vector2(2.75, 1.5)       # past the table's end into the play area
const ROUND_TINA := Vector2(1.9, 3.3)  # to the sand they go behind her, not through her
# Where a child plays with what it was given: the ball on the grass, blocks at the sand, paint at the little table, books on the stumps.
const PLAY := {"ball": [Vector2(4.2, 3.4), Vector2(2.6, 3.9), Vector2(5.6, 2.9)], "blocks": [Vector2(-1.4, 3.4), Vector2(-2.3, 3.3), Vector2(-.2, 4.7)],
	"paint": [Vector2(6.6, 4.7), Vector2(7.7, 3.9), Vector2(6.8, 6.4)], "books": [Vector2(.4, 6.7), Vector2(1.7, 6.6), Vector2(2.8, 7.0)]}
const LENS := Vector2(1.5, -6.4)
const LENS_UP := 2.1
const AIM := Vector2(1.5, 1.0)
const AIM_UP := 1.4
const FOV := 40.0
var mission: Node3D
var site: Vector2
var face := Vector2(0, 1)
var back := Vector2(1, 0)
var left_out: Array = []       # things with no room of their own
var _k := 0
var _best := INF
var _trees: Array = []
var _trees_ready := false

func _init(owner: Node3D, at: Vector2):
	mission = owner; site = at
	var kept = mission.record().get("space")
	if kept is Array and kept.size() == 4 and Vector2(float(kept[2]), float(kept[3])).distance_to(site) < 1.0:      # another place, another choice
		_take(int(kept[0]), int(kept[1]))
		_k = WAYS * 2

func spot(at: Vector2) -> Vector2:
	return site + face * at.x + back * at.y

func ground(at: Vector2) -> Vector3:
	return mission.ground(spot(at))

func in_line(i: int) -> Vector2:
	return LINE + Vector2(LINE_GAP * i, .045 * i * i)

func yaw_to(from: Vector2, to: Vector2) -> float:
	var d := spot(to) - spot(from)
	return atan2(-d.x, -d.y)

# Things show their front to the lens.
func front() -> float:
	return atan2(back.x, back.y)

# Whether the child's line runs to the right in the picture.
func runs_right() -> bool:
	return face.dot(Vector2(-back.y, back.x)) > 0.0

func _take(way: int, side: int):
	face = Vector2.from_angle(TAU * way / WAYS)
	back = face.orthogonal() * side

# One direction a call; true once all have been looked at.
func think() -> bool:
	if _k >= WAYS * 2: return true
	var was := [face, back]
	var way := _k / 2; var side := 1 if _k % 2 == 0 else -1
	_take(way, side)
	var bad := _cost()
	if bad < _best:
		_best = bad
		mission.record().space = [way, side, site.x, site.y]
	else: face = was[0]; back = was[1]
	_k += 1
	return _k >= WAYS * 2

func _cost() -> float:
	var bad := 0.0
	var level: float = mission.ground(site).y
	for thing in THINGS:
		if not roomy(spot(thing[1]), thing[2]): bad += 2.0
		bad += absf(ground(thing[1]).y - level) * .7
	for i in 6:
		if not roomy(spot(in_line(i)), .4): bad += 2.0
		bad += absf(ground(in_line(i)).y - level)
	if not roomy(site, .5): bad += 2.0
	var eye := lens()
	if not roomy(spot(LENS), .8) or eye.y < ground(LENS).y + 1.0: bad += 4.0
	if CANOPY.in_crown(eye): bad += 2.0
	for to: Vector2 in [Vector2.ZERO, LINE, in_line(2), Vector2(4.6, 6.6)]:
		if trunk_near(spot(LENS), spot(to)) < .9: bad += 3.0
		if walled(spot(LENS), spot(to)): bad += 12.0
	return bad + shut_in() * .6

func lens() -> Vector3:
	var e := spot(LENS)
	return Vector3(e.x, mission.ground(site).y + LENS_UP, e.y)

func aim() -> Vector3:
	var a := spot(AIM)
	return Vector3(a.x, mission.ground(site).y + AIM_UP, a.y)

# The lens once she is there and every tree stands: a step to the side or closer when a trunk or a wall is in the way.
func best_lens(skip: Array[RID]) -> Vector3:
	var goal := aim()
	var space := mission.get_world_3d().direct_space_state
	var best := lens(); var least := INF
	for closer: float in [0.0, .8, 1.6]:
		for aside: float in [0.0, -.8, .8, -1.6, 1.6]:
			for higher: float in [0.0, .6]:
				var at := spot(LENS + Vector2(aside, closer))
				var eye := Vector3(at.x, maxf(mission.ground(site).y + LENS_UP + higher, mission.ground(at).y + 1.2), at.y)
				var bad := closer * .4 + absf(aside) * .4 + higher * .5
				for to: Vector2 in [Vector2.ZERO, LINE, in_line(1)]:
					if trunk_near(at, spot(to)) < .7: bad += 5.0
					var ray := PhysicsRayQueryParameters3D.create(eye, ground(to) + Vector3.UP * .9)
					ray.exclude = skip
					if not space.intersect_ray(ray).is_empty(): bad += 5.0
					if walled(at, spot(to)): bad += 20.0      # from inside a house a ray meets no wall
				for edge: Vector2 in [Vector2(-3.4, -.5), Vector2(-1.9, -3.0), Vector2(4.6, -3.0), Vector2(6.2, -.5)]:      # a porch at the picture's edge
					var past := PhysicsRayQueryParameters3D.create(eye, ground(edge) + Vector3.UP * 1.2)
					past.exclude = skip
					if not space.intersect_ray(past).is_empty(): bad += 1.6
				if CANOPY.in_crown(eye): bad += 1.0
				if bad < least: least = bad; best = eye
	if best.distance_to(goal) < 1.0: return lens()
	return best

# How much of the picture houses take, their porches counted in: the nearer the lens, the more.
const PORCH := 2.4
func shut_in() -> float:
	var w: Node = mission.content.main.get_node_or_null("World")
	if w == null: return 0.0
	var much := 0.0
	for k in range(-3, 4):
		var way := Vector2(sin(k * .175), cos(k * .175))
		for far: float in [0.0, 1.5, 3.0, 4.5, 6.0, 8.0, 10.0]:
			var at := spot(LENS + way * far)
			var hit: bool = not w._poly_at(at).is_empty()
			for d: Vector2 in [Vector2(PORCH, 0), Vector2(-PORCH, 0), Vector2(0, PORCH), Vector2(0, -PORCH)]:
				if not hit: hit = not w._poly_at(at + d).is_empty()
			if hit:
				much += 3.0 - far * .2
				break
	return much

# A house between the two, or round one of them.
func walled(from: Vector2, to: Vector2) -> bool:
	var w: Node = mission.content.main.get_node_or_null("World")
	if w == null: return false
	for i in 13: if not w._poly_at(from.lerp(to, i / 12.0)).is_empty(): return true
	return false

func trunk_near(from: Vector2, to: Vector2) -> float:
	var clear := 99.0
	for t: Vector2 in trees(): clear = minf(clear, Geometry2D.get_closest_point_to_segment(t, from, to).distance_to(t))
	return clear

func roomy(at: Vector2, room: float) -> bool:
	var w: Node = mission.content.main.get_node_or_null("World")
	if w and (not w._poly_at(at).is_empty() or w._wet_at(at) or w.in_carriageway(at, room)): return false
	for t: Vector2 in trees(): if t.distance_to(at) < room + .35: return false
	return true

# Trunks around the site: scattered trees, the lazy forest and planted trees.
func trees() -> Array:
	if _trees_ready: return _trees
	_trees_ready = true
	var w: Node = mission.content.main.get_node_or_null("World")
	if w == null: return _trees
	for i in w.trees_near(site, 14.0): _trees.append(w.tree_spots[i])
	for batch: Dictionary in [w.forest_data(site, 14.0), w.nature]:
		for id in batch:
			for xf in batch[id]:
				if not xf is Transform3D: continue
				var t := Vector2(xf.origin.x, xf.origin.z)
				if t.distance_to(site) < 14.0: _trees.append(t)
	return _trees

func look_again():
	_trees_ready = false; _trees.clear()

# Everything that stays. Things without room are left out.
func stand(parent: Node) -> Node3D:
	while not think(): pass
	var all := Node3D.new(); all.name = "PlaySpace"
	parent.add_child(all)
	left_out.clear()
	for thing in THINGS:
		if thing[0] != "table" and not roomy(spot(thing[1]), thing[2] * .8):
			left_out.append(thing[0])
			continue
		var node: Node3D = PROPS.model(thing[0])
		all.add_child(node)
		node.global_position = ground(thing[1])
		node.rotation.y = front()
	var table: Node3D = all.get_node("table")
	for kind in TOYS:
		var toy: Node3D = PROPS.toy(kind); toy.name = kind
		table.add_child(toy); toy.position = Vector3(TOYS[kind], TABLE_TOP, 0)
	return all
