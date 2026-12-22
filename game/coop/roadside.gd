extends Node3D
# Wildflowers at the edge of the path, for as long as somebody sits in a trishaw's seat with a hand free for them. They come up
# far ahead and small, only beside a trail and only where grass is, and those that were passed stand further on again.
const FLOWERS := preload("res://home/flowers.gd")
const KIT := preload("res://home/decor_kit.gd")
const WILD := {"spring": ["daffodil", "cosmos", "pansy"], "summer": ["susan", "coneflower", "cosmos"], "fall": ["susan", "zinnia", "cosmos"], "winter": ["pansy", "daffodil"]}
const LOOK_S := .3
const FAR := 38.0        # m ahead where the next ones come up
const APART := 13.0      # m between two
const EDGE := 3.05       # m from the middle of the trail, on the grass right behind its shoulder (_free_spot keeps 3 m clear)
const REACH := 3.7       # m from the seat
const SOON := 8.0        # m ahead: the button is offered, as long as they roll
const PASSED := 9.0
const MOST := 6
var spots: Array = []    # {node, kind, at, cut}
var _season := ""
var _t := 0.0
var _side := 1.0
static var _drawn := {}          # kind -> [in flower, cut, one stem]
static var _drawing := {}        # the shape that is being drawn right now: {kind, i, kit, task}

func start(season: String):
	_season = season

# The flowers of the season, one shape after the other. A tuft has some ten thousand corners, so a thread does the drawing. True
# once they are all there. hands.gd begins with it as soon as a friend has joined, long before anybody sits here.
static func draw(season: String) -> bool:
	if not _drawing.is_empty():
		if WorkerThreadPool.is_task_completed(_drawing.task): settle()
		return false
	for kind: String in WILD.get(season, WILD.summer):
		var row: Array = _drawn.get_or_add(kind, [null, null, null])
		var i := row.find(null)
		if i < 0: continue
		KIT.materials()          # shared by everybody, so not on the thread
		var kit := KIT.new()
		_drawing = {"kind": kind, "i": i, "kit": kit, "task": WorkerThreadPool.add_task(_shape.bind(kit, kind, i), false, "wildflowers")}
		return false
	return true

static func settle():
	if _drawing.is_empty(): return
	WorkerThreadPool.wait_for_task_completion(_drawing.task)
	var made: Node3D = _drawing.kit.finish()
	_drawn[_drawing.kind][_drawing.i] = made.get_node("Mesh").mesh
	made.free()
	_drawing = {}

static func _shape(kit: RefCounted, kind: String, which: int):
	if which == 2:
		kit.cyl(Vector3(0, .11, 0), .0065, .22, FLOWERS.DEEP, 5)
		FLOWERS._leaf(kit, Vector3(0, .05, 0), Vector3(.6, 1, .2).normalized(), .14, .05, FLOWERS.GREEN)
		FLOWERS.blossom(kit, kind, Vector3(0, .22, 0), Vector3(0, 1, .35).normalized(), 0, 0.0, 1.0)
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(kind)
	for i in 5:
		var turn := i * TAU / 4.0 + .4
		FLOWERS._plant(kit, kind, Vector3(cos(turn), 0, sin(turn)) * (.23 if i < 4 else 0.0), rng, which == 0, i)

func stem(kind: String) -> Mesh:
	return _drawn[kind][2] if _drawn.has(kind) else null

func tick(host: Node3D, dt: float, wanted: bool):
	_t -= dt
	if _t > 0.0: return
	if not draw(_season): return
	_t = LOOK_S
	var front := -host.global_basis.z
	for s: Dictionary in spots.duplicate():
		var way: Vector3 = s.at - host.global_position
		if way.dot(front) < -PASSED or way.length_squared() > 8100.0:
			s.node.queue_free()
			spots.erase(s)
	if wanted and spots.size() < MOST: _plant(host, Vector2(front.x, front.z).normalized())

func _plant(host: Node3D, front: Vector2):
	var main: Node = get_node_or_null("/root/Main")
	var world: Node = main.get_node_or_null("World") if main else null
	if world == null: return
	world.trail_index(main.wj)
	var at := _ahead(world, Vector2(host.global_position.x, host.global_position.z), front, FAR + randf() * 6.0)
	if at.is_empty(): return
	var middle: Vector2 = at[0]
	_side = -_side if randf() < .7 else _side
	var q: Vector2 = middle + (at[1] as Vector2).orthogonal() * _side * EDGE
	for s: Dictionary in spots:
		if Vector2(s.at.x, s.at.z).distance_squared_to(q) < APART * APART: return
	if not _grass(world, middle, q): return
	var y: float = world.ground_y(q, true)
	var kind: String = WILD.get(_season, WILD.summer).pick_random()
	var node := MeshInstance3D.new()
	node.mesh = _drawn[kind][0]
	node.visibility_range_end = 80.0
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)
	node.global_transform = Transform3D(Basis(Vector3.UP, randf() * TAU), Vector3(q.x, y - .02, q.y))
	var full := Vector3.ONE * randf_range(1.5, 1.8)      # to be seen from a rolling seat
	node.scale = full * .05
	create_tween().tween_property(node, "scale", full, .7).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	spots.append({"node": node, "kind": kind, "at": node.global_position, "cut": false})

# Grass beside the trail: no bridge, no river, no street, no parking lot and nobody's yard.
func _grass(world: Node, middle: Vector2, q: Vector2) -> bool:
	if world._on_bridge(middle, 8.0) >= 0 or world._on_span(middle, 6.0) or world._in_river_water(q, .8) or not world._free_spot(q): return false
	return absf(world.ground_y(q, true) - world.ground_y(middle, true)) < .45

# [the middle of the trail so many metres ahead, its direction there], or nothing: not on a trail, or it ends before that.
func _ahead(world: Node, here: Vector2, front: Vector2, far: float) -> Array:
	var best := 3.4
	var point := Vector2.ZERO
	var joint := Vector2.ZERO
	for line: Array in world._trail_segs.get(world._cell(here), []):
		var along: float = (line[0] as Vector2).direction_to(line[1]).dot(front)
		if absf(along) < .6: continue
		var on := Geometry2D.get_closest_point_to_segment(here, line[0], line[1])
		if on.distance_to(here) >= best: continue
		best = on.distance_to(here)
		point = on
		joint = line[1] if along > 0.0 else line[0]
	if best >= 3.4: return []
	for i in 24:
		var way := point.direction_to(joint)
		var run := point.distance_to(joint)
		if run >= far: return [point + way * far, way]
		far -= run
		var next := joint
		var straight := -.2
		for line: Array in world._trail_segs.get(world._cell(joint), []):
			var on: Vector2 = line[1] if joint.is_equal_approx(line[0]) else line[0] if joint.is_equal_approx(line[1]) else joint
			if on == joint or joint.direction_to(on).dot(way) <= straight: continue
			straight = joint.direction_to(on).dot(way)
			next = on
		if next == joint: return []
		point = joint
		joint = next
	return []

# The next flowers for a hand at `seat`: {} or the spot, with "near" for those that can be reached now. Only those that come
# within reach on this course: the button promises nothing that stands on the far side of the path.
func nearest(seat: Vector3, front: Vector3, rolling: bool) -> Dictionary:
	var best := {}
	var least := INF
	for s: Dictionary in spots:
		if s.cut: continue
		var way: Vector3 = s.at - seat
		var ahead := way.dot(front)
		var d := Vector2(way.x, way.z).length()
		if ahead < -REACH or ahead > (SOON if rolling else REACH) or absf(way.cross(front).y) > REACH - .15 or d >= least: continue
		least = d
		best = s
		s.near = d <= REACH
	return best

func cut(s: Dictionary):
	s.cut = true
	var node: MeshInstance3D = s.node
	node.mesh = _drawn[s.kind][1]
	var full := node.scale
	node.scale = full * Vector3(1.12, .7, 1.12)
	create_tween().tween_property(node, "scale", full, .5).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)

# Nobody sits there any longer: they go as quietly as they came.
func fade():
	for s: Dictionary in spots:
		if is_instance_valid(s.node): create_tween().tween_property(s.node, "scale", Vector3.ONE * .02, .5).set_ease(Tween.EASE_IN)
	get_tree().create_timer(.55).timeout.connect(queue_free)
