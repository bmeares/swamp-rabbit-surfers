extends Node3D
# The people along Main Street: the town's own figures, two and three deep where the parked cars usually are, children in
# front. Around the sleigh the nearest of them are full figures who turn to the riders and wave; they move on with it, the
# simple figure at their place steps aside meanwhile.
const LOD = preload("res://crowd/crowd_lod.gd")
const FEEL = preload("res://player/feel_prefs.gd")
const COATS := ["9e3b34", "c98a3c", "3f6b86", "5c7f52", "d9c9a0", "7d5a86", "2f4858", "b4545f", "4c6a63", "e0b35c"]
const ROWS := [6.15, 6.95, 7.75]       # m from the middle of the street
const CAST := {"Basic": 0, "Low": 8, "High": 16, "Ultra": 20}
const STEP_US := 2500                  # building time in one frame
var santa: Node3D
var _slots: Array = []                 # {s, side, row, child, at: Transform3D, on}
var _front: Array[int] = []            # the slots of the first row, along the street
var _mm := MultiMesh.new()
var _skin := ShaderMaterial.new()
var _made := 0
var _asked := Vector2.ZERO             # from .. to: this part of the street may fill
var _cast: Array = []                  # {node, anim, child, slot, wave}
var _cheer := 0.0
var _riders: Array = []
var _near := PackedVector3Array([Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO])

func _ready():
	name = "SantaStreet"
	_skin.shader = preload("res://events/christmas/crowd.gdshader")
	_skin.set_shader_parameter("still", 1.0 if FEEL.reduce_motion() else 0.0)
	_plan()
	_mm.transform_format = MultiMesh.TRANSFORM_3D
	_mm.use_colors = true
	_mm.use_custom_data = true
	_mm.mesh = LOD.kinds().walk[0]
	_mm.instance_count = _slots.size()
	_mm.visible_instance_count = 0
	var box := AABB(santa.point(santa.START), Vector3.ZERO)
	var s: float = santa.START - 30.0
	while s < santa.END + 30.0:
		box = box.expand(santa.point(s))
		s += 20.0
	_mm.custom_aabb = box.grow(14.0)
	var people := MultiMeshInstance3D.new()
	people.multimesh = _mm
	people.material_override = _skin
	people.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(people)

# Where they stand. Not in front of the cross streets, and not inside a lamp post or a tree.
func _plan():
	var rng := RandomNumberGenerator.new()
	rng.seed = 1224
	var tier: String = preload("res://world/env.gd").load_quality()
	var rows := 1 if tier == "Basic" else (2 if tier == "Low" else 3)
	var things: Array = santa.street_things()
	for row in rows:
		for side in [-1.0, 1.0]:
			var s: float = santa.START - 26.0 + row * .5
			while s < santa.END + 24.0:
				var quiet: bool = s > santa.BRIDGE        # a few families only: one can see the river
				if quiet: s += rng.randf_range(2.4, 6.5)
				else: s += rng.randf_range(1.15, 1.9) if row == 0 else rng.randf_range(1.0, 2.3)
				if santa.crossing(s) or (quiet and row > 0) or rng.randf() < .10 * row: continue
				var q: Vector2 = santa.spot(s, side * (ROWS[row] + rng.randf_range(-.14, .14)))
				if things.any(func(t: Vector2): return t.distance_squared_to(q) < .8): continue
				_slots.append({"s": s, "side": side, "child": row == 0 and rng.randf() < .38, "q": q, "turn": rng.randf_range(-.32, .32), "size": rng.randf_range(.82, .95), "row": row})
	_slots.sort_custom(func(a, b): return a.s < b.s)
	for i in _slots.size():
		if _slots[i].row == 0: _front.append(i)

# This part of the street fills, a few people each frame.
func gather(from: float, to: float):
	_asked = Vector2(from, to)

func _fill():
	var began := Time.get_ticks_usec()
	while _made < _slots.size() and Time.get_ticks_usec() - began < STEP_US:
		var slot: Dictionary = _slots[_made]
		if slot.s > _asked.y: return
		slot.at = _stand(slot)
		_mm.set_instance_transform(_made, slot.at)
		var rng := RandomNumberGenerator.new()
		rng.seed = _made * 977 + 12
		_mm.set_instance_color(_made, Color(COATS[rng.randi() % COATS.size()]))
		_mm.set_instance_custom_data(_made, Color(rng.randf() * 9.0, float(rng.randi() % 150), rng.randf(), float(rng.randi() % 8) - 3.0))
		_made += 1
		_mm.visible_instance_count = _made

func _stand(slot: Dictionary) -> Transform3D:
	var at: Vector3 = santa.floor_at(slot.q)
	var way: Vector2 = santa.across(slot.s) * -slot.side
	way = way.rotated(slot.turn)
	return Transform3D(Basis(Vector3.UP, atan2(-way.x, -way.y)).scaled(Vector3.ONE * slot.size * (.66 if slot.child else 1.0)), at)

# --- the near ones ----------------------------------------------------------------------------------------------------
func _hire():
	var cap: int = CAST.get(preload("res://world/env.gd").load_quality(), 8)
	if _cast.size() >= cap: return
	var i := _cast.size()
	var child := i % 5 in [1, 3]
	var data := {"id": "santa_street_%02d" % i, "body_type": ["average", "slim", "athletic", "sturdy"][i % 4], "sex": "female" if i % 2 == 0 else "male",
		"age_band": "child" if child else ("senior" if i % 7 == 4 else "adult"), "outfit_style": "casual", "outfit": "winter_street_%d" % i, "outfit_colour": "#" + COATS[(i * 3) % COATS.size()]}
	var body: Node3D = get_node("/root/Events")._light_cast(data, 70.0)
	body.visible = false
	add_child(body)
	_cast.append({"node": body, "anim": body.get_meta("anim") if body.has_meta("anim") else null, "child": child, "slot": -1, "clip": "", "until": 0.0})

func _place():
	for c: Dictionary in _cast:
		if c.slot >= 0 and _slots[c.slot].s < santa.s - 12.0: _release(c)
	for i in _front:
		if i >= _made or _slots[i].s > santa.s + 30.0: return
		if _slots[i].s < santa.s - 11.0 or _slots[i].get("held", false): continue
		for c: Dictionary in _cast:
			if c.slot >= 0 or c.child != _slots[i].child: continue
			c.slot = i
			_slots[i].held = true
			_mm.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ONE * .001), (_slots[i].at as Transform3D).origin))
			c.node.global_transform = Transform3D((_slots[i].at as Transform3D).basis.orthonormalized(), (_slots[i].at as Transform3D).origin)
			c.node.visible = true
			_clip(c, "idle")
			break

func _release(c: Dictionary):
	_slots[c.slot].held = false
	_mm.set_instance_transform(c.slot, _slots[c.slot].at)
	c.slot = -1
	c.node.visible = false

func _clip(c: Dictionary, clip: String):
	if c.clip == clip or c.anim == null or not c.anim.has_animation(clip): return
	c.clip = clip
	c.anim.play(clip, .25)
	c.anim.seek(randf() * c.anim.current_animation_length, true)

# Everybody around here is delighted.
func cheer(much := 1.0):
	_cheer = maxf(_cheer, much)

# Four times a second.
func look(riders: Array):
	_riders = riders
	_fill_near()
	_place()
	for c: Dictionary in _cast:
		if c.slot < 0: continue
		var at: Vector3 = c.node.global_position
		var near := INF
		var who := santa.global_position as Vector3
		for r: Node3D in riders:
			var d := at.distance_to(r.global_position)
			if d < near:
				near = d
				if d < 13.0: who = r.global_position
		var d_santa: float = at.distance_to(santa.global_position)
		c.face = atan2(-(who.x - at.x), -(who.z - at.z))
		_clip(c, "wave" if minf(near, d_santa) < (13.0 if _cheer > .1 else 9.5) and (santa.rolling() or c.child) else "idle")

func _fill_near():
	if santa.rolling() or _made > 0: _hire()

func _process(dt: float):
	_fill()
	_cheer = move_toward(_cheer, 0.0, dt * .55)
	_skin.set_shader_parameter("passing", santa.global_position)
	_skin.set_shader_parameter("cheer", _cheer)
	for i in _near.size():
		_near[i] = _riders[i].global_position if i < _riders.size() and is_instance_valid(_riders[i]) else Vector3(0, -9999, 0)
	_skin.set_shader_parameter("riders", _near)
	for c: Dictionary in _cast:
		if c.slot < 0 or not c.has("face"): continue
		c.node.rotation.y = lerp_angle(c.node.rotation.y, c.face, minf(1.0, dt * 3.0))
		var aside := Vector3.ZERO              # they make room, like the others
		for at in _near:
			var way: Vector3 = ((_slots[c.slot].at as Transform3D).origin - at).slide(Vector3.UP)
			if way.length_squared() < 2.9: aside += way.normalized() * (1.7 - way.length()) * .7
		c.node.global_position = c.node.global_position.lerp((_slots[c.slot].at as Transform3D).origin + aside, minf(1.0, dt * 7.0))
