extends "res://content/trail_network/task.gd"
# ORANGE LINE · Mind the gap. The player sketches a practice link from the trail
# toward a nearby neighborhood (an exercise, not a stated plan). At each of three decision posts the rider stops
# and picks the arrow that matches where the dashes go next; a wrong pick only
# wobbles. Planted blazes stay in the world (trail_network_mission.gd).
const END_REACH_M := 8.0
var turns: Array = []
var choosing := false
var length := 0.0
var _stakes: Array = []
var _started := false

func begin():
	turns = RULES.decisions(ROUTES.ORANGE)
	length = ROUTES.length(ROUTES.ORANGE)
	if not saved.has("planted"): saved.planted = 0
	if not saved.has("wrong"): saved.wrong = 0
	root.add_child(PROPS.dashed_line(ROUTES.ORANGE, PROPS.COLORS.orange, ground, 2.0, length))
	var first: Vector2 = ROUTES.tangent(ROUTES.ORANGE, 0.0)
	add(PROPS.arch("orange", "ORANGE · SKETCH A LINK", 4.2), ROUTES.at(ROUTES.ORANGE, 3.5), atan2(first.x, first.y))
	var last: Vector2 = ROUTES.tangent(ROUTES.ORANGE, length)
	add(PROPS.arch("orange", "NEIGHBORHOOD LINK", 4.2), ROUTES.at(ROUTES.ORANGE, length - 1.0), atan2(last.x, last.y))
	_refresh_stakes()

func _refresh_stakes():
	for stake in _stakes: if is_instance_valid(stake): stake.queue_free()
	_stakes.clear()
	for i in range(int(saved.planted), turns.size()):
		_stakes.append(add(PROPS.stake("orange"), ROUTES.ORANGE[i + 1]))
		# The next 14 m of the route, bold, so "which way" is clear from the saddle.
		var lead: MeshInstance3D = PROPS.chevrons(ROUTES.ORANGE[i + 1], ROUTES.ORANGE[i + 2], ground, PROPS.COLORS.orange)
		root.add_child(lead); _stakes.append(lead)

func tick(dt: float):
	var here := rider_xz()
	if not _started:
		_started = here.distance_to(ROUTES.ORANGE[0]) < 18.0 or float(ROUTES.project(ROUTES.ORANGE, here).off) < 10.0
		if not _started: return
	clock(dt)
	if choosing:
		rider().velocity = Vector3.ZERO
		return
	var planted := int(saved.planted)
	if planted < turns.size():
		if here.distance_to(ROUTES.ORANGE[planted + 1]) < RULES.BLAZE_REACH: _open_choice()
	elif here.distance_to(ROUTES.ORANGE[-1]) < END_REACH_M:
		_finish()

func _open_choice():
	choosing = true
	var p := rider()
	p.parked = true; p.velocity = Vector3.ZERO; p.speed = 0.0
	_lift_camera(p)
	mission.hud.choose("Which way do the orange dashes go?", [
		{"id": "left", "key": "left", "glyph": "◀", "label": "Left"},
		{"id": "straight", "key": "straight", "glyph": "▲", "label": "Straight"},
		{"id": "right", "key": "right", "glyph": "▶", "label": "Right"}])

# While choosing (the rider is parked, so the chase camera holds still), lift the
# camera up behind the stake so all three ways and the chevrons leaving it are in
# view. It looks straight along the approach: it never pans toward the answer.
const LIFT_BACK := 6.5
const LIFT_UP := 6.0
func _lift_camera(p: Node3D):
	var cam: Camera3D = p.get("cam")
	if cam == null: return
	var stake: Vector3 = ground(ROUTES.ORANGE[int(saved.planted) + 1])
	var back := Vector3(p.global_position.x - stake.x, 0, p.global_position.z - stake.z).normalized()
	var to := Transform3D(Basis(), stake + back * LIFT_BACK + Vector3.UP * LIFT_UP).looking_at(stake - back * 4.0, Vector3.UP)
	cam.create_tween().tween_property(cam, "global_transform", to, .5).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)

func _close_choice():
	choosing = false
	mission.hud.close_choice()
	var p := rider()
	if is_instance_valid(p):
		p.parked = false  # the chase camera eases back from the lifted view on its own

func on_choice(id: String):
	if not choosing: return
	var planted := int(saved.planted)
	if id != str(turns[planted]):
		saved.wrong = int(saved.wrong) + 1
		mission.hud.wobble()
		mission.sound("party_bump", null, -4.0)
		mission.say("", "Not quite: look where the dashes go past the post.", 2.5)
		return
	saved.planted = planted + 1
	_close_choice()
	mission.sound("party_pop")
	var at: Vector2 = ROUTES.ORANGE[planted + 1]
	PROPS.pop_text(root, ground(at) + Vector3.UP * 2.4, "Blazed! %d/3" % int(saved.planted), PROPS.COLORS.orange, 60)
	mission.pop_post(planted + 1)
	_refresh_stakes()
	save_now()

func on_blocked(blocked: bool):
	if blocked and choosing: _close_choice()

func _finish():
	mission.complete({"planted": int(saved.planted), "wrong": int(saved.wrong), "seconds": float(saved.seconds)})
	mission.say("Ty", "Three blazes, one clear sketch. That's the county's half on the board!", 5.0)
	mission.say("Calin", "The city's half starts at the board. Our neighbor is waiting by the trishaw.", 5.5)

func instruction() -> String:
	if not _started: return "Follow the orange dashes off the trail"
	if int(saved.planted) < turns.size(): return "Stop at the post, pick the arrow"
	return "Ride to the end of your sketch"

func marks() -> Array:
	var planted := int(saved.planted)
	if not _started and planted == 0: return [mark(ROUTES.ORANGE[0], "Orange Line spur", "Follow the dashes")]
	if planted < turns.size(): return [mark(ROUTES.ORANGE[planted + 1], "Blaze %d of 3" % (planted + 1), "Stop at the post")]
	return [mark(ROUTES.ORANGE[-1], "End of your sketch", "Ride through the arch")]

func progress() -> Dictionary:
	return {"visible": true, "value": int(saved.planted), "max": turns.size(), "label": "Blazes %d/%d" % [int(saved.planted), turns.size()]}

func end():
	if choosing: _close_choice()
