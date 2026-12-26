# Local vector map. Geometry is indexed once; only nearby cells redraw at 10 Hz.
extends Control

const ART = preload("res://ui/hud_art.gd")
const QUIET = preload("res://world/quiet.gd")
const COLORS = preload("res://coop/seat_limits.gd").COLORS
const CELL := 256.0
const RANGE := 220.0
const RADIUS := 74.0
const CENTER := Vector2(86, 86)
var main: Node
var rotate_map := false
var enabled := true
var grid := {}
var waters := []
var landmarks := []
var treasure := Vector2.INF
var _at := Vector2.ZERO
var _yaw := 0.0
var _tick := 0.0
var _circle := PackedVector2Array()
var rider: Node3D                       # set on each split view, otherwise follow main.me()
var partner: Node3D
var goal := Vector2.INF
var pane := 0

func _init(m: Node = null, index := 0):
	main = m
	pane = index
	name = "Minimap"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size = Vector2(172, 168)
	size = custom_minimum_size
	for i in 64:
		_circle.append(CENTER + Vector2.from_angle(TAU * i / 64.0) * RADIUS)

func _ready():
	if main == null:
		return
	if pane:
		# All seats look up nearby streets in the same immutable index. Never
		# rebuild the city when someone drops in or a shared camera divides.
		var hud := main.get_node_or_null("HUD")
		var source: Control = hud.get("minimap") if hud else null
		if source:
			grid = source.grid
			waters = source.waters
			landmarks = source.landmarks
		_tick = -0.02 * (pane % 5)
		return
	for road in main.wj.get("roads", []):
		_index(road.pts, Color("c2b58d"), 1.6)
	for trail in main.wj.get("trail", []):
		_index(trail, ART.JADE, 3.5)
	for river in main.wj.get("river", []):
		_index(river, ART.WATER, 5.5)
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
	var interval := 0.2 if pane and scale.x < 0.5 else 0.1
	if not QUIET.due(interval - _tick):
		return
	_tick = 0.0
	var player: Node3D = rider if pane else main.me()
	if is_instance_valid(player):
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
	draw_circle(CENTER + Vector2(0, 4), RADIUS + 7, Color(ART.PINE, 0.24), true, -1, true)
	draw_circle(CENTER, RADIUS + 6, ART.PAPER, true, -1, true)
	draw_circle(CENTER, RADIUS, Color("eee7c8"), true, -1, true)
	var view := Rect2(_at - Vector2.ONE * RANGE, Vector2.ONE * RANGE * 2.0)
	for water in waters:
		if not view.intersects(water[1]): continue
		var pts := PackedVector2Array()
		for q in water[0]: pts.append(point(q))
		for clipped in Geometry2D.intersect_polygons(pts, _circle):
			# A water edge tangent to the circular frame sometimes leaves a
			# zero-area sliver which the canvas cannot triangulate.
			if clipped.size()>=3 and not Geometry2D.triangulate_polygon(clipped).is_empty():
				draw_colored_polygon(clipped, ART.WATER)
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
			draw_circle(pos, 4, ART.PINE, true, -1, true)
			draw_circle(pos, 2.5, ART.HONEY, true, -1, true)
	if treasure.is_finite():
		# Keep the ear silhouette clear of the rider's arrow at close range.
		var delta := point(treasure) - CENTER
		var spot := CENTER + delta.normalized() * clampf(delta.length(),24.,RADIUS-22.)
		if not delta.is_zero_approx():
			draw_circle(spot,10.5,ART.PINE,true,-1.,true)
			draw_circle(spot,9.,ART.HONEY,true,-1.,true)
			draw_circle(spot+Vector2(0.,2.),4.2,ART.PINE,true,-1.,true)
			for s in [-1.,1.]:
				draw_line(spot+Vector2(s*1.1,.8),spot+Vector2(s*2.83,-4.52),ART.PINE,2.6,true)
				draw_circle(spot+Vector2(s*2.83,-4.52),1.3,ART.PINE,true,-1.,true)
	if pane:
		_draw_rim()
		_draw_party()
		return
	if main and main.get("target") is Vector3:
		var target: Vector3 = main.target
		var pos := point(Vector2(target.x, target.z))
		pos = CENTER + (pos - CENTER).limit_length(RADIUS - 8)
		ART.destination(self, pos, 6)
	for r in get_tree().get_nodes_in_group("coop_riders"):  # b48: local co-op riders (coop/coop.gd), in their colours
		var rp := point(Vector2(r.global_position.x, r.global_position.z))
		rp = CENTER + (rp - CENTER).limit_length(RADIUS - 6)
		draw_circle(rp, 5.5, ART.PINE)
		draw_circle(rp, 4.0, r.get_meta("coop_color", ART.PAPER))
	if main and main.get("players"):  # b51: online friends too
		for r in main.players.get_children():
			if r == main.me() or not (r is Node3D): continue
			var op := point(Vector2(r.global_position.x, r.global_position.z))
			op = CENTER + (op - CENTER).limit_length(RADIUS - 6)
			draw_circle(op, 5.5, ART.PINE)
			draw_circle(op, 4.0, Color("#5FB3E0"))
	ART.rider(self, CENTER, 0.0 if rotate_map else -_yaw, 0.86)
	_draw_rim()

func _draw_rim():
	draw_arc(CENTER, RADIUS + 1, 0, TAU, 96, ART.JADE, 2, true)
	var north := CENTER + Vector2(0, -RADIUS).rotated(_yaw if rotate_map else 0.0)
	draw_circle(north, 12, ART.PINE, true, -1, true)
	draw_string(ART.bold(), north + Vector2(-12, 6 if pane else 5), "N", HORIZONTAL_ALIGNMENT_CENTER, 24, 18 if pane else 15, ART.PAPER)

# Other guests are small dots. The partner and objective get distinct shapes
# and separate tracks on the rim even when both are far in the same direction.
func _draw_party():
	for r: Node3D in get_tree().get_nodes_in_group("coop_riders"):
		if r == rider or r == partner or r.is_queued_for_deletion(): continue
		var pos := CENTER + (point(Vector2(r.global_position.x, r.global_position.z)) - CENTER).limit_length(RADIUS - 8)
		draw_circle(pos, 7, ART.PINE, true, -1, true)
		draw_circle(pos, 5, r.get_meta("coop_color", ART.PAPER), true, -1, true)
	var partner_pos := Vector2.INF
	if is_instance_valid(partner):
		var p := partner.global_position
		var d := point(Vector2(p.x, p.z)) - CENTER
		partner_pos = CENTER + d.normalized() * clampf(d.length(), 26.0, RADIUS - 12)
		draw_circle(partner_pos, 10, ART.PINE, true, -1, true)
		draw_circle(partner_pos, 7, partner.get_meta("coop_color", COLORS[0]), true, -1, true)
	if goal.is_finite():
		var d := point(goal) - CENTER
		var pos := CENTER + d.normalized() * clampf(d.length(), 26.0, RADIUS - 12)
		if pos.distance_to(partner_pos) < 20:
			var offset := -20.0 if CENTER.distance_to(partner_pos) >= 46.0 else 20.0
			pos = CENTER + d.normalized() * (CENTER.distance_to(partner_pos) + offset)
		ART.destination(self, pos, 8)
	ART.rider(self, CENTER, 0.0 if rotate_map else -_yaw, 1.0, COLORS[pane - 1])

# The same edged route and destination as the full map.
func _draw_route():
	var trial = main.get("park_trial") if main else null
	if is_instance_valid(trial) and trial.route.size()>1:
		_draw_path(trial.route,ART.HONEY)
		return
	var life = main.get("lifestyle") if main else null
	var guide = life.get("guide") if life else null
	if guide == null or not is_instance_valid(guide): return
	if not guide.visiting() and (main.free_play() or main.save.get("mission_guidance_hidden", false)):
		return
	var road = guide.road
	if not road.ready or road.path.size() < 2:
		return
	# A rider can have a different job or no marker at all this step.
	if pane and (not goal.is_finite() or goal.distance_to(road.destination) > 5.0): return
	_draw_path(road.path,ART.ROUTE)

func _draw_path(path, color: Color):
	var pts := PackedVector2Array()
	for q in path: pts.append(point(q))
	for pass_i in 2:
		for i in range(1, pts.size()):
			_line(pts[i - 1], pts[i], ART.ROUTE_EDGE if pass_i == 0 else color, 6.0 if pass_i == 0 else 3.0)
	if not pane or not goal.is_finite():
		ART.destination(self, CENTER + (pts[-1] - CENTER).limit_length(RADIUS - 10), 6)
