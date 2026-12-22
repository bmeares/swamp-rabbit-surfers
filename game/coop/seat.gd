extends Node3D
# Somebody rides along in the seat of a friend's trishaw (player/carry.gd puts them there). Whoever pedals has only the road;
# the passenger has both hands free: the bell, a wave that is returned, flowers from the edge of the path, a picture of the
# two, a look around with the right stick, and the way out at any time.
const POSES := preload("res://coop/seat_poses.gd")
const ROADSIDE := preload("res://coop/roadside.gd")
const SOUNDS := preload("res://home/sounds.gd")
const FULL := 7          # flowers in a bunch
const HAND := Vector3(.005, .80, -.315)
const FIRST_S := 9.0     # s the card with the buttons stays at first
const STILL_S := 3.0     # s of standing until it comes back
const ALL := [["use", "Bell"], ["cycle_mode", "Wave"], ["photo", "Photo"], ["dive", "Hop out"]]
const PICK := [["jump", "Pick"]]
var hands: Node          # coop/hands.gd
var rider: Node3D
var host: Node3D
var words: Array = ALL
var _show := FIRST_S
var _still := 0.0
var _clip := ""
var _busy := 0.0
var _want := 0.0         # s: he has asked for a flower, a little early or as soon as he saw it coming
var _roadside: Node3D
var _bunch := Node3D.new()
var _coming := {}        # the flower on its way into the hand: {node, from, t, wait, kind}
var _tied := 0.0

func _init(of: Node, who: Node3D):
	hands = of
	rider = who
	host = who.carried_by

func _ready():
	rider.add_child(_bunch)
	_bunch.position = HAND
	_roadside = ROADSIDE.new()
	add_child(_roadside)
	_roadside.start(str(hands.coop.main.env.season))
	hands.coop.name_tags(rider, host, false)     # P1 and P2 would hang one in front of the other

func tick(dt: float, free: bool):
	if POSES.install(rider):
		_busy = maxf(0.0, _busy - dt)
		var clip := _clip if _busy > 0.0 else "seat/hold" if _bunch.get_child_count() > 0 else "seat/ride"
		if rider.hold_clip != clip: rider.hold_clip = clip
	_roadside.tick(host, dt, free and hands.room_for_flowers())
	while _bunch.get_child_count() < hands.picked.size() and _coming.is_empty() and _tied <= 0.0:     # picked before he got off the last time
		if _roadside.stem(hands.picked[_bunch.get_child_count()]) == null: break
		_add_stem(hands.picked[_bunch.get_child_count()])
	_carry_flower(dt)
	_still = _still + dt if absf(host.speed) < .4 else 0.0
	_show = maxf(0.0, _show - dt)
	if not free:
		words = []
		return
	if hands.coop.effective_shared(): hands.coop.look_along(Vector2(rider._iax("look_left", "look_right"), rider._iax("look_up", "look_down")), dt)
	if rider._ijp("use"): ring()
	elif rider._ijp("cycle_mode"): wave()
	elif rider._ijp("photo"): picture()
	elif rider._ijp("jump"): _want = 1.4
	var seat: Vector3 = rider.global_position
	var spot: Dictionary = _roadside.nearest(seat, -host.global_basis.z, _still <= 0.0) if _coming.is_empty() and _tied <= 0.0 else {}
	if spot.is_empty(): _want = maxf(0.0, _want - dt)      # while one is coming he keeps his hand out for it
	if _want > 0.0 and spot.get("near", false): _take(spot)
	words = PICK if not spot.is_empty() else ALL if _show > 0.0 or _still > STILL_S else []

func _do(clip: String, secs: float):
	_clip = "seat/" + clip
	_busy = secs

func _side_of(at: Vector3) -> int:
	return 1 if rider.to_local(at).x >= 0.0 else -1

func ring():
	var audio := get_node_or_null("/root/Audio")
	if audio and audio.ring_bell(host):
		rider.rumble.give("bell")
		hands.answer(rider, hands.HAIL_RIDING)

func wave():
	var who: Node3D = hands.answer(rider, hands.HAIL_RIDING)
	_do("wave%d" % (_side_of(who.global_position) if who else 1), 1.8)

func picture():
	if hands.snapshot.busy: return
	_do("photo" if _bunch.get_child_count() == 0 else "show", 1.7)
	hands.picture(rider, host)

# --- flowers ----------------------------------------------------------------------------------------------------------------------
func _take(spot: Dictionary):
	_want = 0.0
	_do("pick%d" % _side_of(spot.at), 1.0)
	var node := MeshInstance3D.new()
	node.mesh = _roadside.stem(spot.kind)
	node.visible = false
	rider.add_child(node)
	_coming = {"node": node, "spot": spot, "t": 0.0, "wait": .38, "kind": spot.kind}
	SOUNDS.play(self, "snip", -12.0, 1.0 + .04 * hands.picked.size())

func _carry_flower(dt: float):
	if _tied > 0.0:
		_tied -= dt
		_bunch.scale = Vector3.ONE * clampf(_tied * 3.0, .02, 1.0)
		if _tied <= 0.0: _clear_bunch()
	if _coming.is_empty(): return
	if _coming.wait > 0.0:
		_coming.wait -= dt
		if _coming.wait > 0.0: return
		_coming.from = rider.to_local(_coming.spot.at + Vector3.UP * .3) if is_instance_valid(_coming.spot.node) else HAND + Vector3(.6, -.3, 0)
		if is_instance_valid(_coming.spot.node): _roadside.cut(_coming.spot)
		_coming.node.visible = true
	_coming.t = minf(1.0, _coming.t + dt * 3.2)
	var t := smoothstep(0.0, 1.0, _coming.t)
	_coming.node.position = (_coming.from as Vector3).lerp(HAND, t) + Vector3.UP * sin(t * PI) * .35
	_coming.node.rotation = Vector3(0, t * 3.0, (1.0 - t) * .8)
	if _coming.t < 1.0: return
	_coming.node.queue_free()
	hands.picked.append(_coming.kind)
	_add_stem(_coming.kind)
	_coming = {}
	rider.rumble.give("find")
	if hands.picked.size() >= FULL: _tie()

# Seven stems lean apart like the bunch in her hands at home (home/flowers.gd).
func _add_stem(kind: String):
	var i := _bunch.get_child_count()
	var turn := i * 2.4
	var wide := 0.0 if i == 0 else .40
	var way := Vector3(cos(turn) * wide, 1.0, sin(turn) * wide).normalized()
	var node := MeshInstance3D.new()
	node.mesh = _roadside.stem(kind)
	node.basis = Basis(Quaternion(Vector3.UP, way)) * Basis(Vector3.UP, turn)
	_bunch.add_child(node)

func _tie():
	hands.keep_bunch()
	_tied = 1.6

func _clear_bunch():
	for stem in _bunch.get_children():
		_bunch.remove_child(stem)
		stem.queue_free()
	_bunch.scale = Vector3.ONE

func leave():
	if hands.picked.size() >= 3: hands.keep_bunch()
	hands.coop.name_tags(rider, host, true)
	if not _coming.is_empty() and is_instance_valid(_coming.node): _coming.node.queue_free()
	if is_instance_valid(_bunch): _bunch.queue_free()
	_roadside.reparent(get_parent())
	_roadside.fade()
	queue_free()
