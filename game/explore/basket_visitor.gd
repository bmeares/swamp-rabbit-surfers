extends Node3D
## Wait for a quiet stop. The butterfly glides up to the first sprig,
## but leaves the instant the bicycle starts moving again.
const FEEL = preload("res://player/feel_prefs.gd")
const REST := 2.5
const APPROACH := 2.65
const LEAVE := 1.85
var kind: String
var rider: Node3D
var _time := 0.
var _away := false
var _at: Vector3
var _player: AnimationPlayer
var _perch: Vector3
var _side: float

func wait_by(p: Node3D, season: String):
	rider = p
	name = "Visitor"
	kind = "butterfly_swallowtail" if season == "spring" else "butterfly_monarch"
	_side = 1. if season == "spring" else -1.
	physics_interpolation_mode = PHYSICS_INTERPOLATION_MODE_OFF
	hide()

func _arrive():
	var bunch: MeshInstance3D = get_parent().get_node_or_null("Bunch0")
	if not bunch:
		queue_free()
		return
	_perch = bunch.transform * Vector3(0, bunch.get_aabb().end.y, .028)
	var body: Node3D = load("res://assets/v2/wildlife/%s.glb" % kind).instantiate()
	for collider in body.find_children("*", "CollisionObject3D", true, false): collider.free()
	body.scale = Vector3.ONE * 1.7 # same size as the visitors to wildflower beds
	add_child(body)
	var players := body.find_children("*", "AnimationPlayer", true, false)
	if not players.is_empty():
		_player = players[0]
		for clip in ["flutter","rest"]:
			_player.get_animation(clip).loop_mode = Animation.LOOP_LINEAR
		_player.play("flutter")
	add_to_group("basket_visitors")
	show()

func depart():
	if _away or is_queued_for_deletion(): return
	if not visible or FEEL.reduce_motion():
		queue_free()
		return
	_away = true
	_time = 0.
	top_level = true
	_at = global_position
	if _player: _player.play("flutter", .12)

func _process(dt: float):
	if not is_instance_valid(rider):
		queue_free()
		return
	if not _away and absf(rider.speed) > .32: depart()
	if is_queued_for_deletion(): return
	_time += dt
	if _away:
		var f := minf(_time / LEAVE, 1.)
		var dir := Vector3(_side * 2.8, 2.2, -.9).rotated(Vector3.UP, rotation.y)
		global_position = _at + dir * f + Vector3(0., sin(f * PI * 5.) * .13, sin(f * PI * 2.) * .44)
		scale = Vector3.ONE * (1. - .999 * smoothstep(.65, 1., f))
		if f >= 1.: queue_free()
		return
	if _time < REST: return
	if not visible: _arrive()
	if not visible: return
	var calm := FEEL.reduce_motion()
	if _time >= REST + APPROACH or calm:
		position = _perch
		rotation.y = -.55 * _side
		if _player and _player.current_animation != "rest": _player.play("rest", .16)
		if _player: _player.speed_scale = 0. if calm else 1.
		return
	var t := _time - REST
	var glide := 1. - smoothstep(0., APPROACH, t)
	position = _perch + Vector3(_side * (2.2 + .39*sin(t*4.)), 1.1 + .21*sin(t*7.), .92 + .67*cos(t*3.)) * glide
	rotation.y = _side * lerpf(-.55, 1.02, glide)
