extends "res://content/trail_network/task.gd"
# GOLD LINE · First ride on the city link. From the South Hudson Street trailhead (where the trishaw ride ends), ride
# the city's link back along the west bank to the board. Pairs of lamps stand along it, dark, and each pair switches
# on as you pass. No opponent, no clock, nothing to fail: arriving where the link meets the county's trail, with Ty and
# Calin standing there, finishes it (any lamps you went around light up then).
const SIDE_M := 3.1
const START_AHEAD_M := 80.0     # joining the link this close to its start also begins the ride
const GONE_M := 120.0           # the lamps stay lit until she is this far from the link
var length := 0.0
var spots: Array = []
var gates: Array = []           # per spot: [left lamp, right lamp]
var _s := 0.0
var _lit := 0

func begin():
	length = ROUTES.length(ROUTES.GOLD)
	spots = RULES.lamp_spots(length)
	if not saved.has("started"): saved.started = false
	if not saved.has("s"): saved.s = 0.0
	_s = float(saved.s)
	root.add_child(PROPS.dashes(ROUTES.GOLD, PROPS.COLORS.gold, ground, 5.0, length - 4.0))
	var first: Vector2 = ROUTES.tangent(ROUTES.GOLD, 3.0)
	add(PROPS.arch("gold", "CITY LINK", 4.4), ROUTES.at(ROUTES.GOLD, 3.0), atan2(first.x, first.y))
	for s in spots:
		var along: Vector2 = ROUTES.tangent(ROUTES.GOLD, s)
		var pair: Array = []
		for side in [-1.0, 1.0]:
			var out: Vector2 = along.orthogonal() * side
			pair.append(add(PROPS.lamp(), ROUTES.at(ROUTES.GOLD, s) + out * SIDE_M, atan2(out.x, out.y)))  # the arm reaches over the path
		gates.append(pair)
	_lit = 0
	_light(RULES.lamps_lit(spots, _s), false)

func _light(count: int, fresh: bool):
	while _lit < mini(count, gates.size()):
		for lamp in gates[_lit]: PROPS.set_lamp(lamp, true)
		_lit += 1
		if fresh:
			mission.sound("party_ring", null, -6.0, 1.0 + .05 * _lit)
			mission.hud.pulse_meter(PROPS.COLORS.gold)
			if _lit == 4: mission.say("Ty", "The county's trail and the city's links work best as one network.", 5.0)
			if _lit == 8: mission.say("Calin", "Neither of us could do this alone. Nearly there.", 4.5)

func tick(dt: float):
	var here := rider_xz()
	if not bool(saved.started):
		var hit: Dictionary = ROUTES.project(ROUTES.GOLD, here, 0.0, START_AHEAD_M)
		if here.distance_to(ROUTES.GOLD[0]) < RULES.LINK_START_M or float(hit.off) < 12.0:
			saved.started = true
			if not mission.talking():   # straight from the trishaw Calin has just said so
				mission.say("Calin", "This is the city's link. Ride it back to the board; the lamps come on as you go.", 5.5)
		else: return
	clock(dt)
	if not flying():
		var hit: Dictionary = ROUTES.project(ROUTES.GOLD, here, maxf(0.0, _s - 30.0), _s + 40.0)
		if float(hit.off) < 18.0: _s = maxf(_s, float(hit.s))
		for i in range(_lit, spots.size()):
			if here.distance_to(ROUTES.at(ROUTES.GOLD, spots[i])) < RULES.LAMP_REACH: _s = maxf(_s, float(spots[i]))
		saved.s = _s
		_light(RULES.lamps_lit(spots, _s), true)
	if here.distance_to(ROUTES.GOLD[-1]) < RULES.LINK_ARRIVE_M and not flying():
		_finish()
		return
	# A relay rider can light the next dark pair. Waiting at the board alone
	# cannot skip the ride or light a whole row of intervening lamps.
	for p: Node3D in friends():
		var at := Vector2(p.global_position.x, p.global_position.z)
		if _lit == spots.size():
			if at.distance_to(ROUTES.GOLD[-1]) < RULES.LINK_ARRIVE_M and absf(p.global_position.y - ground(ROUTES.GOLD[-1]).y) < RULES.HEAR_HEIGHT:
				credit(p, "Brought the city link home")
				_finish()
				return
			continue
		var next := ROUTES.at(ROUTES.GOLD, spots[_lit])
		if at.distance_to(next) >= RULES.LAMP_REACH or absf(p.global_position.y - ground(next).y) >= RULES.HEAR_HEIGHT: continue
		_s = float(spots[_lit])
		saved.s = _s
		_light(_lit + 1, true)
		credit(p, "Lit lamp pair %d/%d" % [_lit, spots.size()])
		save_now()

func friend_guide(_p: Node3D) -> Dictionary:
	if not saved.started: return {}
	if _lit == spots.size(): return {"objective": "Finish at the board", "at": ground(ROUTES.GOLD[-1])}
	return {"objective": "Light lamp pair %d/%d" % [_lit + 1, spots.size()], "at": ground(ROUTES.at(ROUTES.GOLD, spots[_lit]))}

func _finish():
	var by_route := _lit
	_light(gates.size(), false)
	for id in ["ty_houck", "calin_owens"]:
		var person: Node3D = mission.npc(id)
		if person: mission.content._clip(person, "wave")
	mission.sound("party_cup")
	mission.complete({"lamps": by_route, "of": gates.size(), "seconds": float(saved.seconds)})
	mission.say("Calin", "Welcome to where our two lines meet.", 4.0, mission.npc("calin_owens"))
	mission.say("Ty", "Come and see the board with us.", 4.0, mission.npc("ty_houck"))

func afterglow(_dt: float) -> bool:
	return Engine.get_physics_frames() % 30 > 0 or float(ROUTES.project(ROUTES.GOLD, rider_xz()).off) < GONE_M

func instruction() -> String:
	if not bool(saved.started): return "Ride to the city link at Hudson Street"
	return "Ride the city link to the board"

func marks() -> Array:
	if not bool(saved.started): return [mark(ROUTES.GOLD[0], "City link start", "Ride through the arch")]
	if _lit < spots.size() and length - _s > 60.0: return [mark(ROUTES.at(ROUTES.GOLD, spots[_lit]), "Lamp %d of %d" % [_lit + 1, spots.size()], "Ride on through")]
	return [mark(ROUTES.GOLD[-1], "Ty and Calin", "Ride to the board")]

func progress() -> Dictionary:
	if not bool(saved.started): return {"visible": false}
	return {"visible": true, "value": _lit, "max": gates.size(), "label": "Lamps %d / %d" % [_lit, gates.size()]}
