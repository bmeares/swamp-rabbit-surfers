extends "res://district/jobs/job.gd"
# ACT 1 · Rally the crew (b95: the pre-2.61 round-up restored; Bennett: "the player just visits the NPCs at their
# locations ... do not have the NPCs following along on bikes"). Each friend stays where they stand in town (their own
# resident, at their home place); a gold ring marks them. Ride there and stop in the ring for a moment: they say they're
# coming and the ring goes. Visit everyone in any order (the marker suggests routes.gd's order), then ride back to Knox
# at the district gate. Nobody rides along; nothing fails and there is no timer. Saved: progress.visited (ids). A
# 2.61/2.62 save mid-convoy kept progress.joined (the parade); those friends count as visited.
const ROUTES = preload("res://district/jobs/routes.gd")
var rings := {}               # id -> ring node at the friend's feet (unvisited only)
var _hold := 0.0              # s stopped inside the current friend's ring
var _holding := ""
var _place_t := 0.0
var _missing_said := false

func begin():
	var visited: Array = saved.get("visited", []) if saved.get("visited") is Array else []
	for id in (saved.get("joined", []) if saved.get("joined") is Array else []):  # 2.61/2.62: the parade's joiners
		if id not in visited and ROUTES.VISITS.any(func(e): return e.id == id): visited.append(id)
	saved.visited = visited
	for k in ["joined", "bells", "pizza"]: saved.erase(k)
	var home := add(PROPS.ring(5.0), ROUTES.HOME)
	home.add_child(PROPS.beacon())
	for entry in ROUTES.VISITS:
		if entry.id not in saved.visited:
			rings[entry.id] = PROPS.ring(RULES.VISIT_R * .6); root.add_child(rings[entry.id])
			rings[entry.id].global_position = friend_at(entry.id)
	_crew_chips()
	if saved.visited.is_empty():
		say("Knox", "Visit each friend where they are, then come back here.", 4.0)

# Where a friend stands: their resident in town, else the story meeting spot at their home place (Mary's is on the
# trail under the S Main St bridge: the resident's own height, not the deck's, is the one to compare).
func friend_at(id: String) -> Vector3:
	var n = finale.content.npcs.get(id)
	if is_instance_valid(n): return n.global_position
	var spot: Vector3 = finale.content.story_meeting(id)
	return spot if spot.is_finite() else ground(ROUTES.HOME)

func friend_xz(id: String) -> Vector2:
	var at := friend_at(id)
	return Vector2(at.x, at.z)

func tick(dt: float):
	clock(dt)
	var here := rider_xz()
	_place_t -= dt
	if _place_t <= 0.0:  # residents respawn as the hour changes: keep each ring under its friend
		_place_t = 1.0
		for id in rings:
			if is_instance_valid(rings[id]): rings[id].global_position = friend_at(id)
	var inside := ""
	for id in rings:
		var at := friend_at(id)
		if here.distance_to(Vector2(at.x, at.z)) < RULES.VISIT_R and absf(rider().global_position.y - at.y) < 4.0 and on_ground_ride():
			inside = id; break
	if inside != _holding: _hold = 0.0
	_holding = inside
	if inside != "" and flat_speed() < RULES.VISIT_STOP_SPEED:
		_hold += dt
		if _hold >= RULES.VISIT_HOLD: _visit(inside)
	else:
		_hold = 0.0
	var everyone: bool = rings.is_empty()
	var at_home := here.distance_to(ROUTES.HOME) < RULES.ARRIVE_R
	if everyone and at_home:
		_arrive()
	elif not everyone and at_home and not _missing_said and float(saved.seconds) > 5.0:
		_missing_said = true
		say("Knox", "Still to visit: %s." % ", ".join(rings.keys().map(func(i): return finale.npc_name(i))), 4.0)
	elif not at_home:
		_missing_said = false

func _visit(id: String):
	var ring = rings.get(id)
	rings.erase(id)
	_hold = 0.0; _holding = ""
	if is_instance_valid(ring): ring.queue_free()
	saved.visited.append(id)
	var top := friend_at(id) + Vector3.UP * 2.8
	PROPS.pop_text(root, top, "+" + finale.npc_name(id), PROPS.GOLD)
	sound("party_pickup", top)
	finale.hud.pulse(PROPS.GOLD)
	var n = finale.content.npcs.get(id)
	if is_instance_valid(n): finale.content._clip(n, "wave")
	for entry in ROUTES.VISITS:
		if entry.id == id: say(finale.npc_name(id), str(entry.line), 3.2)
	_crew_chips()
	finale.content.commit("")

func _arrive():
	pop(ground(ROUTES.HOME) + Vector3.UP * 4.0, "THE WHOLE CREW!", PROPS.GOLD, 1.4)
	PROPS.confetti(root, ground(ROUTES.HOME) + Vector3.UP * 3.0, 90)
	sound("parade_crowd_cheer", null, -2.0)
	done({"visited": saved.visited.size()})

func _crew_chips():
	finale.hud.set_crew(ROUTES.VISITS.map(func(e): return finale.npc_name(e.id)), ROUTES.VISITS.map(func(e): return e.id in saved.visited))

func end():
	finale.hud.set_crew([], [])

func next_friend() -> String:
	for entry in ROUTES.VISITS:
		if entry.id not in saved.visited: return entry.id
	return ""

func marks() -> Array:
	var id := next_friend()
	if id != "": return [{"position": friend_at(id), "label": finale.npc_name(id), "near_action": "Stop here to invite them"}]
	return [mark(ROUTES.HOME, "Knox at the site", "Ride back to Knox")]

func instruction() -> String:
	var id := next_friend()
	return "Visit %s" % finale.npc_name(id) if id != "" else "Ride back to Knox"  # one line per friend: the card stays short

func readout() -> String:
	var n: int = saved.visited.size()
	var text := "Crew %d/%d" % [n, ROUTES.VISITS.size()]
	if _holding != "" and _hold > 0.0: text += " · inviting %s" % finale.npc_name(_holding)
	return text
