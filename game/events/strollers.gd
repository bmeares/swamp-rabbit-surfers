# The people of a closed street who walk close enough for her to stand beside. A festival's crowd is one batch of simple
# figures (crowd_lod.gd); whoever comes within TAKE metres of her or of the camera is played by a dressed neighbor who walks
# on in the same place at the same pace, and goes back into the batch past LEAVE. Whoever has been a neighbor once keeps
# that neighbor's coat afterwards.
extends Node3D

const TAKE := 17.0
const LEAVE := 21.0
const CAST := {"Basic": 4, "Low": 12, "High": 18, "Ultra": 22}
const STEP_US := 2000          # dressing takes this long in a frame at most (one neighbor at least)
const STRIDE := 1.2            # m/s that the walk clip was made for
const CLOTHES := ["cardigan", "henley", "casual", "hoodie", "runner", "casual", "vest_top"]   # as many as share no factor with COATS
const COATS := ["#C85B45", "#D6A15E", "#4F7B8E", "#779762", "#E8D6AE", "#8A6B95"]

var events: Node
var _cast: Array[Dictionary] = []    # node, anim, coat; id and index of whom it plays (id "": free)
var _wanted := 0

static func cap() -> int:
	return CAST.get(preload("res://world/env.gd").load_quality(), 12)

func plays(id: String, index: int) -> bool:
	return events.festival_walkers[id].agents[index].has("cast")

# After the batch has moved (four times a second): who is close now.
func look():
	var camera := get_viewport().get_camera_3d()
	if camera == null: return
	var eye := camera.global_position
	var me: Node3D = events.main().me() if events.main() else null
	var her: Vector3 = me.global_position if me and me.global_position.distance_squared_to(eye) < 400.0 else eye
	var near := []
	for id: String in events.festival_walkers:
		var spots: Array = events.festival_crowd_xforms[id]
		for i in spots.size():
			var at: Vector3 = spots[i].origin
			var d := minf(at.distance_squared_to(her), at.distance_squared_to(eye))
			if d < LEAVE * LEAVE: near.append([d, id, i])
	near.sort_custom(func(a, b): return a[0] < b[0])
	_wanted = mini(near.size(), cap())
	var kept := {}
	for k in near.size():
		if k < _wanted + 3: kept[near[k][1] + str(near[k][2])] = true    # a few more, so that two do not swap to and fro
	for c in _cast:
		if c.id != "" and not kept.has(c.id + str(c.index)): _release(c)
	for k in _wanted:
		if near[k][0] > TAKE * TAKE: break
		if not plays(near[k][1], near[k][2]): _take(near[k][1], near[k][2])

func _take(id: String, index: int):
	var agent: Dictionary = events.festival_walkers[id].agents[index]
	var best := {}
	for c in _cast:
		if c.id != "": continue
		if agent.has("last_actor") and c.coat != agent.last_actor.coat: continue
		if best.is_empty(): best = c
		if is_same(c, agent.get("last_actor")):
			best = c
			break
	if best.is_empty(): return
	best.id = id
	best.index = index
	agent.cast = best
	agent.last_actor = best
	var mm: MultiMesh = events.festival_crowds[id].multimesh
	mm.set_instance_color(index, Color(COATS[best.coat]))
	mm.set_instance_transform(index, hidden(events.festival_crowd_xforms[id][index]))
	mm.reset_instance_physics_interpolation(index)       # at once: it would shrink for a moment
	best.node.global_transform = _now(best)
	best.node.visible = true
	if best.anim:
		best.anim.active = true
		best.anim.play("walk")
		best.anim.seek(float(index % 7) / 7.0 * best.anim.current_animation_length, true)
		best.anim.speed_scale = clampf(float(agent.speed) / STRIDE, .7, 1.1)

func _release(c: Dictionary):
	if events.festival_walkers.has(c.id):
		var agent: Dictionary = events.festival_walkers[c.id].agents[c.index]
		agent.erase("cast")
		if events.festival_crowds.has(c.id) and events.festival_crowd_xforms.has(c.id):
			events.festival_crowds[c.id].multimesh.set_instance_transform(c.index, events.festival_crowd_xforms[c.id][c.index])
			events.festival_crowds[c.id].multimesh.reset_instance_physics_interpolation(c.index)
	c.id = ""
	c.node.visible = false
	if c.anim: c.anim.active = false

# The event is over.
func drop(id: String):
	for c in _cast:
		if c.id == id: _release(c)

static func hidden(at: Transform3D) -> Transform3D:
	return Transform3D(Basis.from_scale(Vector3.ONE * .001), at.origin)

# Where the batch would draw this walker this moment.
func _now(c: Dictionary) -> Transform3D:
	var at: Transform3D = events.festival_crowd_xforms[c.id][c.index]
	var agent: Dictionary = events.festival_walkers[c.id].agents[c.index]
	at.origin -= at.basis.z * float(agent.speed) * clampf(events._clock - float(agent.stamp), 0.0, .9)
	return at

func _process(dt: float):
	if events.festival_walkers.is_empty():
		_wanted = 0
		if not _cast.is_empty():
			for c in _cast: c.node.queue_free()
			_cast.clear()
		return
	var ease_ := 1.0 - exp(-dt * 12.0)
	for c in _cast:
		if c.id == "": continue
		if not events.festival_walkers.has(c.id) or not events.festival_crowd_xforms.has(c.id):
			_release(c)
			continue
		var want := _now(c)
		var node: Node3D = c.node
		var was := node.global_transform
		var turned := was.basis.get_rotation_quaternion().slerp(want.basis.get_rotation_quaternion(), ease_)
		var step := want.origin
		step.y = lerpf(was.origin.y, want.origin.y, ease_)
		node.global_transform = Transform3D(Basis(turned), step)
	if _cast.size() < _wanted: _hire()

func _hire():
	var began := Time.get_ticks_usec()
	while _cast.size() < cap() and Time.get_ticks_usec() - began < STEP_US:
		var i := _cast.size()
		var node := Node3D.new()
		node.name = "Stroller_%02d" % i
		var body: Node3D = events._light_cast({"id": "festival_stroller_%02d" % i, "body_type": ["average", "slim", "athletic", "sturdy"][i % 4],
			"sex": "female" if i % 2 == 0 else "male", "age_band": "senior" if i % 9 == 5 else "adult", "outfit_style": CLOTHES[i % CLOTHES.size()],
			"outfit": "festival_stroller_%d" % i, "outfit_colour": COATS[i % COATS.size()]}, 120.0, true)
		node.add_child(body)
		node.visible = false
		add_child(node)
		var players := body.find_children("*", "AnimationPlayer", true, false)
		var anim: AnimationPlayer = players[0] if not players.is_empty() else null
		if anim: anim.active = false
		_cast.append({"node": node, "anim": anim, "coat": i % COATS.size(), "id": "", "index": -1})
