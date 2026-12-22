extends RefCounted
# Plays a day at Mary's bike valet as fast as the machine can: the real mission, neighbors, bikes and hands of
# game/content/valet/, only the walking in between is left out (the rider is set down where the screen would send them).
# mod_rhythm.gd uses it inside the smoke suite.
const DT := 1.0 / 30.0
const LIMIT_S := 1500.0      # of game time
var valet: Node3D
var me: Node3D
var s                        # smoke.gd
var refused := 0
var presses := 0
var lines := {}              # every prompt that was answered

func _init(suite, mission: Node3D, rider: Node3D):
	s = suite
	valet = mission
	me = rider

func tick(secs := DT):
	var n := maxi(1, int(round(secs / DT)))
	for i in n:
		valet._physics_process(DT)
		valet.evening._process(DT)

# Until `done` says so; false when the day got stuck.
func play(done: Callable, wrong_first := false) -> bool:
	valet.set_physics_process(false)
	valet.evening.set_process(false)
	var t := 0.0
	var turns := 0
	while t < LIMIT_S and not done.call():
		turns += 1
		if turns % 40 == 0: await s.frames(1)      # queue_free and tweens want a frame now and then
		var want := _want(wrong_first and refused == 0)
		if want.is_empty():
			tick(.2)
			t += .2
			continue
		me.global_position = want.at
		me.rotation.y = atan2(-(want.look.x - want.at.x), -(want.look.z - want.at.z))
		me.reset_physics_interpolation()
		valet.look_again()
		tick()
		t += DT
		var target: Dictionary = valet._targets.get(me, {})
		var busy: bool = valet.jobs.busy(me)
		if busy or target.get("kind", "") == want.kind and (want.get("guest") == null or target.guest == want.guest):
			var line: String = valet.prompt()
			if line != "": lines[line] = true
			if want.kind == "give" and valet.hands[me].bike != target.guest.bike: refused += 1
			valet._pressed.clear()
			valet.use(me)
			presses += 1
			tick(.3)
			t += .3
		else:
			tick(.1)
			t += .1
	valet.set_physics_process(true)
	valet.evening.set_process(true)
	return done.call()

# What there is to do now, and where one stands for it: {kind, at, look, guest}.
func _want(wrong: bool) -> Dictionary:
	if valet.act in ["", "gold", "done"] or valet.blocked(): return {}
	var waiting: Array = valet.guests.values().filter(func(g): return g.at == valet.At.WAITING)
	if valet.jobs.busy(me): return {"kind": "job", "at": me.global_position, "look": me.global_position + Vector3.FORWARD}
	if valet.hands.has(me):
		var g = valet.guests.get(valet.hands[me].bike.owner_id)
		if valet.act == "back" and not waiting.is_empty() and (g in waiting or wrong):
			var to = g if g in waiting else waiting[0]
			return {"kind": "give", "guest": to, "at": _at(to.who.global_position + Vector3(.9, 0, 0)), "look": to.who.global_position}
		var slot: int = valet._free_slots()[0]
		var pose: Transform3D = valet.site.stand.slots[slot]
		return {"kind": "park", "at": _at(pose * Vector3(0, 0, 1.6)), "look": pose.origin}
	if valet.act == "come":
		if int(valet.day.own) < 0 and not valet._held(valet.own): return _beside("take", valet.own, null)
		for g in valet.guests.values():
			if g.at == valet.At.ASKING: return _beside("cut", g.bike, g)
			if g.bike_waits(): return _beside("pump" if g.row.job == "soft" else "wipe" if g.row.job == "wet" else "take", g.bike, g)
	elif not waiting.is_empty():
		var g = waiting[0]
		if wrong:
			var others: Array = valet.guests.values().filter(func(o): return o.row.at == "parked" and o != g)
			if not others.is_empty(): g = others[0]
		if g.row.at == "parked" and not valet._held(g.bike): return {"kind": "take", "guest": g, "at": _at(g.bike.global_transform * Vector3(0, 0, 1.25)), "look": g.bike.global_position}
	return {}

func _beside(kind: String, bike: Node3D, guest) -> Dictionary:
	return {"kind": kind, "guest": guest, "at": _at(bike.global_transform * Vector3(.72, 0, .1)), "look": bike.global_position}

func _at(spot: Vector3) -> Vector3:
	return valet.site.point(Vector2(spot.x, spot.z))
