extends Control
# One rider's readout. The map follows the player's map settings. The two
# arrows always answer "which way do I turn from this camera?"
const ART = preload("res://ui/hud_art.gd")
const UNITS = preload("res://ui/units.gd")
const WORDS = preload("res://ui/hud_words.gd")
const COLORS = preload("res://coop/seat_limits.gd").COLORS
const MAP = preload("res://ui/minimap.gd")
const REGROUP_M := 75.0
var minimap: Control
var note := Label.new()
var who := Label.new()
var friend := Label.new()
var task := Label.new()
var partner_direction := Vector2.ZERO
var goal_direction := Vector2.ZERO
var _friend_color := Color.WHITE
var _panel := ART.sign(Color(ART.PINE, 0.90), 12, 0, 0)
var _row := 24.0
var _cam: Camera3D
var _apart_since := -1

func install(box: Control, main: Node, index: int):
	name = "Pill"
	process_priority = 101 # just after the mirror cameras
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.shadow_size = 2
	box.add_child(self)
	for label: Label in [who, friend, task, note]:
		ART.type(label, ART.bold(), 16, ART.PAPER)
		label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		label.clip_text = true
		label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		label.max_lines_visible = 1
		if label != note: add_child(label)
	who.name = "Text"
	who.add_theme_color_override("font_color", COLORS[index - 1])
	note.name = "Note"
	note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	note.add_theme_color_override("font_outline_color", ART.PINE)
	note.add_theme_constant_override("outline_size", 6)
	box.add_child(note)
	minimap = MAP.new(main, index)
	box.add_child(minimap)

func _direction(delta: Vector2, yaw: float) -> Vector2:
	return Vector2.ZERO if delta.length_squared() < 1.0 else delta.rotated(yaw).normalized()

# Turn with the camera even between the slower text and map refreshes.
func _process(_dt: float):
	if is_visible_in_tree() and is_instance_valid(_cam) and is_instance_valid(minimap.rider) and is_instance_valid(minimap.partner):
		if minimap.pane > 1: note.visible = not (minimap.rider.selector and minimap.rider.selector.visible)
		_turn()

func _turn():
	var back := _cam.global_basis.z
	var yaw := atan2(back.x, back.z)
	var at: Vector3 = minimap.rider.global_position
	var delta: Vector3 = minimap.partner.global_position - at
	var follow := _direction(Vector2(delta.x, delta.z), yaw)
	var aim := _direction(minimap.goal - Vector2(at.x, at.z), yaw) if minimap.goal.is_finite() else Vector2.ZERO
	if follow.distance_squared_to(partner_direction) + aim.distance_squared_to(goal_direction) > .0003:
		partner_direction = follow
		goal_direction = aim
		queue_redraw()

func update_view(rider: Node3D, cam: Camera3D, other: Node3D, objective: Dictionary, message: String, bucks: int, k: float):
	var room: Vector2 = get_parent().size
	var index: int = minimap.pane
	var hud: Node = minimap.main.get_node_or_null("HUD")
	var source: Control = hud.get("minimap") if hud else null
	minimap.visible = source == null or source.enabled
	minimap.rotate_map = source != null and source.rotate_map
	_cam = cam
	minimap.rider = rider
	minimap.partner = other
	minimap.goal = objective.get("point", Vector2.INF)
	_turn()
	if index == 1 and source: minimap.treasure = source.treasure
	var edge := 6.0 if room.x < 400 or room.y < 280 else 10.0
	var diameter := minf(172.0 * k, minf(room.x * 0.26, room.y * 0.32))
	minimap.scale = Vector2.ONE * (diameter / minimap.size.x)
	minimap.position = Vector2(room.x - edge - diameter, edge)
	var available := room.x - 2.0 * edge - (diameter + 4.0 if minimap.visible else 0.0)
	var px := maxi(15, roundi(18 * k))
	_row = px + 9.0
	var here := Vector2(rider.global_position.x, rider.global_position.z)
	var other_id := maxi(1, int(other.coop_index))
	var delta := Vector2(other.global_position.x, other.global_position.z) - here
	_friend_color = COLORS[other_id - 1]
	friend.text = "P%d" % other_id
	if available >= 150.0: friend.text += " · " + UNITS.distance(delta.length())
	who.text = "P%d" % index
	if bucks >= 0 and available >= 250.0: who.text += " · %d Bucks" % bucks
	var words := WORDS.goal(str(objective.get("objective", "")))
	var has_goal: bool = minimap.goal.is_finite()
	task.visible = has_goal or words != ""
	if has_goal:
		var to: Vector2 = minimap.goal - here
		if words.is_empty() or available < 200.0: words = "Goal"
		words = UNITS.distance(to.length()) + " · " + words
	task.text = words
	var font := ART.bold()
	var identity := font.get_string_size(who.text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x + 4.0
	var first := identity + font.get_string_size(friend.text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x + 44.0
	var second := font.get_string_size(words, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x + 38.0
	var width := minf(available, maxf(first, minf(second, 440.0)))
	position = Vector2.ONE * edge
	size = Vector2(width, _row * (2 if task.visible else 1) + 4.0)
	for label: Label in [who, friend, task, note]:
		if label.get_theme_font_size("font_size") != px: label.add_theme_font_size_override("font_size", px)
	who.position = Vector2(9, 2)
	who.size = Vector2(identity, _row)
	friend.position = Vector2(identity + 34.0, 2)
	friend.size = Vector2(maxf(0, width - friend.position.x - 6), _row)
	task.position = Vector2(29 if has_goal else 9, 2 + _row)
	task.size = Vector2(maxf(0, width - task.position.x - 8), _row)
	# A brief reminder on separation, not a permanent footer in every pane.
	var now := Time.get_ticks_msec()
	if _apart_since < 0 and delta.length() >= REGROUP_M: _apart_since = now
	elif delta.length() < REGROUP_M * .8: _apart_since = -1
	if message.is_empty() and index != 1 and _apart_since >= 0 and (now - _apart_since) % 45000 < 7000:
		message = "Pause › Friends › Regroup"
	note.text = message.replace("\n", " · ")
	note.position = Vector2(edge, room.y - _row - 6.0)
	note.size = Vector2(room.x - 2.0 * edge, _row)
	queue_redraw()

func _draw():
	draw_style_box(_panel, Rect2(Vector2.ZERO, size))
	_arrow(Vector2(friend.position.x - 14, 2 + _row * 0.5), partner_direction, _friend_color)
	if minimap.goal.is_finite(): _arrow(Vector2(16, 2 + _row * 1.5), goal_direction, ART.CORAL)

func _arrow(at: Vector2, direction: Vector2, tint: Color):
	if direction == Vector2.ZERO:
		draw_circle(at, 5, tint, true, -1, true)
		return
	var side := direction.orthogonal()
	var points := PackedVector2Array([at + direction * 9, at - direction * 6 + side * 7, at - direction * 3, at - direction * 6 - side * 7])
	draw_colored_polygon(points, tint)
	draw_polyline(points + PackedVector2Array([points[0]]), tint, 1.2, true)
