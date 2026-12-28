extends "res://district/jobs/job.gd"
# After the credits · the victory lap (optional). Eight gold rings go once round the finished district; ride them in
# order with Knox and the whole crew behind you and come back to the gate. One missed ring (a cut corner, a nudge, a
# fall) is forgiven. Riding far off the loop abandons the lap out loud ("Lap abandoned") and the gate offers it again.
const FOLLOWERS = preload("res://district/jobs/followers.gd")
const RIDERS := ["knox_white", "ty_houck", "calin_owens", "mary_mcgowan", "steve_eager", "shannon_lavrine", "main_st_mike", "tima_belge"]
var route: Array = []
var length := 0.0
var start := Vector2.ZERO
var rings: Array = []         # [{xz, node, passed}]
var next := 0                 # the next ring to look for
var passed := 0
var parade: RefCounted
var _pending: Array = []
var abandoned := false

func begin():
	var loop: Array = RULES.smooth(RULES.offset_ring(Array(district.ring), RULES.LAP_OFFSET), 2)
	# start the loop at the point nearest the rider, and close it
	var k := 0
	for i in loop.size():
		if (loop[i] as Vector2).distance_to(rider_xz()) < (loop[k] as Vector2).distance_to(rider_xz()): k = i
	route = loop.slice(k) + loop.slice(0, k + 1)
	start = route[0]
	length = RULES.length(route)
	PROPS.dashed_pieces(root, route, PROPS.GOLD, func(xz: Vector2): return ground(xz))
	for i in RULES.LAP_RINGS:
		var xz := RULES.at(route, length * float(i + 1) / float(RULES.LAP_RINGS + 1))
		var node := add(PROPS.ring(RULES.LAP_RING_R * .55), xz)
		rings.append({"xz": xz, "node": node, "passed": false})
	parade = FOLLOWERS.new(func(xz: Vector2): return ground(xz))
	parade.record(rider_xz())
	_pending = RIDERS.duplicate()
	finale.hud.say("Knox", "Once around, everybody! Take it slow and wave.", 3.6)
	sound("parade_crowd_cheer", null, -6.0)

func tick(dt: float):
	clock(dt)
	if not _pending.is_empty():
		var id: String = _pending.pop_front()
		var rig: Node3D = PROPS.rider(finale.content.npc_body(finale.npc_row(id)), finale.npc_name(id))
		root.add_child(rig); rig.global_position = ground(rider_xz()) + Vector3(0, 0, 2)
		parade.add(rig, id, rig.global_position)
	var here := rider_xz()
	parade.record(here); parade.step(dt)
	for j in range(next, rings.size()):  # a ring further on also counts: the ones skipped are missed, not fatal
		if here.distance_to(rings[j].xz) < RULES.LAP_RING_R:
			for m in range(next, j): rings[m].node.visible = false
			rings[j].passed = true; rings[j].node.visible = false
			passed += 1
			next = RULES.lap_pass(next, j)
			PROPS.pop_text(root, ground(rings[j].xz) + Vector3.UP * 3.0, "Lap %d/%d" % [passed, RULES.LAP_RINGS], PROPS.GOLD)
			sound("party_ring", ground(rings[j].xz), -4.0)
			break
	if next >= rings.size() and here.distance_to(start) < RULES.LAP_GATE_R + 4.0:
		if RULES.lap_complete(passed):
			pop(ground(here) + Vector3.UP * 4.0, "WHAT A DAY!", PROPS.GOLD, 1.4)
			PROPS.confetti(finale, ground(here) + Vector3.UP * 3.0, 100)
			sound("victory_chime")   # b95: a happy chime, never a fireworks bang
			done({"lap": true, "rings": passed})
			return
		_abandon("Too many rings missed: ride the gold ring at the gate to go again.")
		return
	var near := RULES.at(route, RULES.project(route, here)).distance_to(here)
	if near > RULES.LAP_LEAVE_M or flying():
		_abandon("Lap abandoned: ride the gold ring at the gate to go again.")

func flying() -> bool:
	return str(rider().mode) in ["plane", "jetpack"]

func _abandon(why: String):
	abandoned = true
	finale.hud.show_card("LAP ABANDONED", 2.0)
	finale.abort_free()                      # the end of a job clears its captions, so the reason comes after it
	finale.hud.say("Knox", why, 4.0)

func end():
	if parade: parade.clear()

func marks() -> Array:
	if next < rings.size(): return [mark(rings[next].xz, "Victory lap", "Ride through the gold ring")]
	return [mark(start, "The gate", "Finish the lap")]

func instruction() -> String:
	return "Victory lap with the whole crew"

func readout() -> String:
	return "Lap %d/%d" % [passed, RULES.LAP_RINGS] if next < rings.size() else "Back to the gate"
