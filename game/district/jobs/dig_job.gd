extends "res://district/jobs/job.gd"
# ACT 2c · Dig the garage. The excavator works to a beat: Use scoops, Jump dumps into the truck. With the pulse each
# load digs a full share of the bay; off the beat still digs a little, so nobody gets stuck. Four bays, dug from the
# ramp on Calvin St outward; the pit visibly deepens, and when the last bay is dug the 1,250-space garage rises in
# slabs before the ground closes over it.
const MS := 1.6
var order: Array = []
var bi := 0
var excavator: Node3D
var arm: Node3D
var truck: Node3D
var t := 0.0
var full := false             # the bucket holds a scoop
var scoop_on := false
var _last_beat := -1
var _quarter := -1.0
var _rising := 0.0            # s left of the garage-rising finale

var _heading := 0.0
var _move: Tween
var _turn: Tween
var _swing: Tween

func _init():
	machine = true

func begin():
	saved.merge({"loads": 0, "on_beat": 0})
	var sections: Array = district.data.garage.sections
	for id in RULES.bay_order(sections, district.data.garage.get("links", {})):
		if float(state.dig.get(id, 0.0)) < 1.0: order.append(id)
	excavator = KIT.excavator(); excavator.scale = Vector3.ONE * MS; root.add_child(excavator)
	arm = excavator.get_node("arm")
	truck = KIT.dump_truck(); truck.scale = Vector3.ONE * 1.4; root.add_child(truck)
	PROPS.tag(truck, "%s's truck" % finale.npc_name("calin_owens"), 5.6)
	if order.is_empty(): return
	_place()
	say("", "%s scoops, %s dumps · on the beat" % [_key("use"), _key("jump")], 4.5)

func _key(action: String) -> String:
	return load("res://ui/input_prompts.gd").key(action)

func _section(id: String) -> Dictionary:
	for s in district.data.garage.sections:
		if str(s.id) == id: return s
	return {}

func _bay_xz() -> Vector2:
	var r: Array = _section(order[bi]).rect
	return uv(Vector2((r[0] + r[2]) * .5, (r[1] + r[3]) * .5))

func _place():
	var r: Array = _section(order[bi]).rect
	var edge := uv(Vector2(r[0] - 3.0 if r[2] > 125.0 else r[2] + 3.0, (r[1] + r[3]) * .5))
	var c := _bay_xz()
	if _turn: _turn.kill()
	if _move: _move.kill()
	_heading = atan2((c - edge).x, (c - edge).y)
	if bi == 0:
		excavator.global_position = ground(edge)
		excavator.rotation.y = _heading
	else:
		_move = excavator.create_tween().set_trans(Tween.TRANS_SINE)
		_move.tween_property(excavator, "global_position", ground(edge), .9)
		_turn = excavator.create_tween().set_trans(Tween.TRANS_SINE)
		_turn.tween_property(excavator, "rotation:y", lerp_angle(excavator.rotation.y, _heading, 1.0), .55)
	var side := (c - edge).normalized().orthogonal()
	var tx := edge + side * 9.0
	truck.global_position = ground(tx)
	truck.rotation.y = atan2(-(edge - tx).x, -(edge - tx).y)
	_quarter = floorf(float(state.dig.get(order[bi], 0.0)) * 4.0) / 4.0
	finale.crew_watch(edge + (edge - c).normalized() * 16.0 - side * 10.0, c)

func tick(dt: float):
	if _rising > 0.0:
		_rising -= dt
		view(ground(uv(Vector2(110, 40))) + Vector3.UP * 2.0, 0.6, 120.0, 46.0, dt)
		if _rising <= 0.0: done({"loads": int(saved.loads), "on_beat": int(saved.on_beat), "stars": RULES.dig_stars(int(saved.on_beat), int(saved.loads))})
		return
	if bi >= order.size():
		_garage_rises()
		return
	clock(dt)
	t += dt
	var beat: float = RULES.lv(level, RULES.BEAT_S)
	var n := int(floor(t / beat))
	if n != _last_beat:
		_last_beat = n
		sound("party_tick", excavator.global_position, -14.0)
		excavator.scale = Vector3.ONE * MS * 1.03
		excavator.create_tween().tween_property(excavator, "scale", Vector3.ONE * MS, .15)
	finale.hud.set_gauge("beat", fposmod(t, beat) / beat, float(RULES.lv(level, RULES.BEAT_WINDOW)) * 2.0 / beat)
	var c := _bay_xz()
	var ex := Vector2(excavator.global_position.x, excavator.global_position.z)
	view(ground(ex.lerp(c, .45)) + Vector3.UP * 1.0, _heading + PI + 0.7, 40.0, 38.0, dt)
	if Input.is_action_just_pressed("use"): _scoop()
	elif Input.is_action_just_pressed("jump"): _dump()

func _scoop():
	if full:
		pop(excavator.global_position + Vector3.UP * 7.0, "DUMP IT!", PROPS.CREAM, .6)
		return
	full = true
	scoop_on = RULES.on_beat(t, level)
	if _swing: _swing.kill()
	_swing = arm.create_tween()
	_swing.tween_property(arm, "rotation:x", .45, .12); _swing.tween_property(arm, "rotation:x", -.2, .18)
	dust(ground(_bay_xz()) + Vector3.UP, 12, 2.0)
	sound("step_gravel_%d" % (1 + _last_beat % 4), excavator.global_position)
	finale.hud.flash_gauge(PROPS.GOLD if scoop_on else Color("b8c4c8"))

func _dump():
	if not full:
		pop(excavator.global_position + Vector3.UP * 7.0, "SCOOP FIRST", PROPS.CREAM, .6)
		return
	full = false
	var dump_on := RULES.on_beat(t, level)
	var share := RULES.load_share(scoop_on, dump_on, level)
	saved.loads = int(saved.loads) + 1
	if scoop_on and dump_on: saved.on_beat = int(saved.on_beat) + 1
	if _swing: _swing.kill()
	_swing = arm.create_tween()
	if _turn: _turn.kill()
	_turn = excavator.create_tween().set_trans(Tween.TRANS_SINE)
	var home := lerp_angle(excavator.rotation.y, _heading, 1.0)
	_turn.tween_property(excavator, "rotation:y", home + .95, .18)
	_turn.tween_property(excavator, "rotation:y", home, .29)
	_swing.tween_property(arm, "rotation:x", -.5, .15); _swing.tween_property(arm, "rotation:x", 0.0, .2)
	var top := truck.global_position + Vector3.UP * 4.0
	if scoop_on and dump_on:
		pop(top, "ON THE BEAT!", PROPS.GOLD, .8)
	else:
		PROPS.pop_text(root, top, "+dirt", PROPS.CREAM)
	sound("demo_dump_truck_dump", truck.global_position, -6.0)
	finale.hud.flash_gauge(PROPS.GOLD if dump_on else Color("b8c4c8"))
	var id: String = order[bi]
	var f := minf(1.0, float(state.dig.get(id, 0.0)) + share)
	state.dig[id] = f
	var q := floorf(f * 4.0) / 4.0
	if q != _quarter or f >= 1.0:
		_quarter = q
		var old := view_item(id)
		if old: old.queue_free()
		var nn: Node3D = district.view.dig_node(_section(id), q if f < 1.0 else 1.0)
		district.view.add_child(nn); district.view.items[id] = nn
		dust(ground(_bay_xz()) + Vector3.UP * 1.0, 24, 6.0)
		commit()
	if f >= 1.0:
		pop(ground(_bay_xz()) + Vector3.UP * 6.0, "BAY DUG!", PROPS.GREEN, 1.1)
		finale.cheer("Woo!")
		finale.hud.pulse(PROPS.GREEN)
		bi += 1
		if bi < order.size(): _place()

# The garage's decks rise in slabs from the dug bays, then the site closes over them.
func _garage_rises():
	_rising = 2.8
	finale.hud.set_gauge("")
	for s in district.data.garage.sections:
		var r: Array = s.rect
		for k in 3:
			var st := KIT.begin()
			var size := Vector3(float(r[2]) - float(r[0]) - 2.0, .6, float(r[3]) - float(r[1]) - 2.0)
			KIT.box(st, Vector3.ZERO, size, Color("9d9a94").darkened(.08 * k))
			var deck := KIT.mesh_node(st, KIT.vc_mat(), "deck", false)
			root.add_child(deck)
			var c := uv(Vector2((r[0] + r[2]) * .5, (r[1] + r[3]) * .5))
			deck.global_transform = Transform3D(district.frame.basis, ground(c) + Vector3.UP * (-9.0 + k * .2))
			var tw := deck.create_tween()
			tw.tween_interval(.25 * k + .1 * district.data.garage.sections.find(s))
			tw.tween_property(deck, "global_position:y", gy(c) + .9 + k * 2.6, .7).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
			tw.tween_interval(.52)
			tw.tween_property(deck, "global_position:y", gy(c) - 9.0, .6)
	pop(ground(uv(Vector2(110, 40))) + Vector3.UP * 14.0, "%s SPACES!" % preload("res://ui/units.gd").comma(int(district.data.garage.spaces)), PROPS.GOLD, 1.6)
	say("Knox", "The cars go below. The people get the riverfront.", 3.0)
	sound("quest_complete")

func marks() -> Array:
	return [mark(_bay_xz(), "Garage bay", "Dig on the beat")] if bi < order.size() else []

func instruction() -> String:
	return "Dig the garage on the beat"

func readout() -> String:
	if bi >= order.size(): return "Garage dug · 1,250 spaces"
	return "Bay %d of %d · %d%%" % [district.data.garage.sections.size() - order.size() + bi + 1, district.data.garage.sections.size(), roundi(float(state.dig.get(order[bi], 0.0)) * 100.0)]
