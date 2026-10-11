# Local vector map. Geometry is indexed once; only nearby cells redraw at 10 Hz.
extends Control

const MENUS = preload("res://ui/menus.gd")
const CELL := 256.0
const RANGE := 220.0
const RADIUS := 88.0
const CENTER := Vector2(100, 100)
var main: Node
var rotate_map := false
var enabled := true
var grid := {}
var waters := []
var landmarks := []
var _at := Vector2.ZERO
var _yaw := 0.0
var _tick := 0.0
var _circle := PackedVector2Array()

func _init(m: Node = null):
	main = m
	name = "Minimap"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size = Vector2(200, 214)
	size = custom_minimum_size
	for i in 64:
		_circle.append(CENTER + Vector2.from_angle(TAU * i / 64.0) * RADIUS)

func _ready():
	if main == null:
		return
	for road in main.wj.get("roads", []):
		_index(road.pts, Color("#B8A78C"), 1.2)
	for trail in main.wj.get("trail", []):
		_index(trail, MENUS.GOLD, 2.5)
	for river in main.wj.get("river", []):
		_index(river, Color("#79B5C1"), 4.5)
	for poly in main.wj.get("water", []):
		var points := PackedVector2Array()
		for q in poly:
			points.append(Vector2(q[0], q[1]))
		if points.size() >= 3:
			var bounds := Rect2(points[0], Vector2.ZERO)
			for q in points: bounds = bounds.expand(q)
			waters.append([points, bounds])
	var world := main.get_node_or_null("World")
	if world:
		for id in world.landmarks_xz:
			landmarks.append(world.landmarks_xz[id])

func _index(line: Array, color: Color, width: float):
	for i in range(1, line.size()):
		var a := Vector2(line[i - 1][0], line[i - 1][1])
		var b := Vector2(line[i][0], line[i][1])
		var lo := Vector2i((a.min(b) / CELL).floor())
		var hi := Vector2i((a.max(b) / CELL).floor())
		var edge := [a, b, color, width]
		for x in range(lo.x, hi.x + 1):
			for y in range(lo.y, hi.y + 1):
				var key := Vector2i(x, y)
				if not grid.has(key): grid[key] = []
				grid[key].append(edge)

func point(q: Vector2) -> Vector2:
	return CENTER + ((q - _at).rotated(_yaw) if rotate_map else q - _at) * (RADIUS / RANGE)

func _process(dt: float):
	var _pt := Time.get_ticks_usec()
	_process_body(dt)
	PerfTelemetry.add(&"minimap", Time.get_ticks_usec() - _pt)

func _process_body(dt: float):
	if not enabled or not is_visible_in_tree() or main == null:
		return
	_tick += dt
	if _tick < 0.1:
		return
	_tick = 0.0
	var player: Node3D = main.me()
	if player:
		_at = Vector2(player.global_position.x, player.global_position.z)
		_yaw = player.rotation.y
		queue_redraw()

# Clip every line to the round face, including long roads crossing its edge.
func _line(a: Vector2, b: Vector2, color: Color, width: float):
	var d := b - a
	var p := a - CENTER
	var aa := d.length_squared()
	if aa < 0.0001: return
	var bb := 2.0 * p.dot(d)
	var cc := p.length_squared() - RADIUS * RADIUS
	var discriminant := bb * bb - 4.0 * aa * cc
	if discriminant < 0.0: return
	var root := sqrt(discriminant)
	var start := maxf(0.0, (-bb - root) / (2.0 * aa))
	var end := minf(1.0, (-bb + root) / (2.0 * aa))
	if end > start:
		draw_line(a + d * start, a + d * end, color, width, true)

func _draw():
	draw_circle(CENTER, RADIUS + 6, Color(MENUS.INK, 0.9))
	draw_circle(CENTER, RADIUS, Color("#424A37"))
	var view := Rect2(_at - Vector2.ONE * RANGE, Vector2.ONE * RANGE * 2.0)
	for water in waters:
		if not view.intersects(water[1]): continue
		var pts := PackedVector2Array()
		for q in water[0]: pts.append(point(q))
		for clipped in Geometry2D.intersect_polygons(pts, _circle):
			draw_colored_polygon(clipped, Color("#628E99"))
	var seen := {}
	var lo := Vector2i((view.position / CELL).floor())
	var hi := Vector2i((view.end / CELL).floor())
	for x in range(lo.x, hi.x + 1):
		for y in range(lo.y, hi.y + 1):
			for edge in grid.get(Vector2i(x, y), []):
				var key := hash(edge)
				if seen.has(key): continue
				seen[key] = true
				_line(point(edge[0]), point(edge[1]), edge[2], edge[3])
	_draw_route()
	for q in landmarks:
		var pos := point(q)
		if pos.distance_to(CENTER) < RADIUS - 4:
			draw_circle(pos, 3, MENUS.GOLD)
	if main and main.get("target") is Vector3:
		var target: Vector3 = main.target
		var pos := point(Vector2(target.x, target.z))
		pos = CENTER + (pos - CENTER).limit_length(RADIUS - 8)
		draw_arc(pos, 5, 0, TAU, 16, Color("#F0AE88"), 2, true)
	for r in get_tree().get_nodes_in_group("coop_riders"):  # b48: local co-op riders (coop/coop.gd), in their colours
		var rp := point(Vector2(r.global_position.x, r.global_position.z))
		rp = CENTER + (rp - CENTER).limit_length(RADIUS - 6)
		draw_circle(rp, 5.5, Color(MENUS.INK, 0.9))
		draw_circle(rp, 4.0, r.get_meta("coop_color", MENUS.TEXT))
	if main and main.get("players"):  # b51: online friends too
		for r in main.players.get_children():
			if r == main.me() or not (r is Node3D): continue
			var op := point(Vector2(r.global_position.x, r.global_position.z))
			op = CENTER + (op - CENTER).limit_length(RADIUS - 6)
			draw_circle(op, 5.5, Color(MENUS.INK, 0.9))
			draw_circle(op, 4.0, Color("#5FB3E0"))
	var arrow := PackedVector2Array()
	for q in [Vector2(0, -8), Vector2(5, 6), Vector2(0, 3), Vector2(-5, 6)]:
		arrow.append(CENTER + q.rotated(0.0 if rotate_map else -_yaw))
	draw_colored_polygon(arrow, MENUS.TEXT)
	draw_arc(CENTER, RADIUS + 2, 0, TAU, 64, Color(MENUS.ACCENT, 0.8), 1.5, true)
	var north := Vector2(0, -RADIUS + 12).rotated(_yaw if rotate_map else 0.0)
	draw_string(get_theme_default_font(), CENTER + north + Vector2(-4, 4), "N", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, MENUS.TEXT)

# b47 (Bennett): the wayfinding route, as on the full map (mission_guide.gd _draw_route): a dark-edged teal line,
# only while the guide shows one (not in Free Play, not with guidance hidden).
const ROUTE := Color("62e1ee")
const ROUTE_EDGE := Color("123e47")
func _draw_route():
	var life = main.get("lifestyle") if main else null
	var guide = life.get("guide") if life else null
	if guide == null or not is_instance_valid(guide) or main.free_play() or main.save.get("mission_guidance_hidden", false):
		return
	var road = guide.road
	if not road.ready or road.path.size() < 2:
		return
	var pts := PackedVector2Array()
	for q in road.path: pts.append(point(q))
	for pass_i in 2:
		for i in range(1, pts.size()):
			_line(pts[i - 1], pts[i], ROUTE_EDGE if pass_i == 0 else ROUTE, 5.0 if pass_i == 0 else 2.6)
