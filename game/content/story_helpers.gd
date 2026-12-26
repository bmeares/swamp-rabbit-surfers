extends RefCounted
# A local helper plays the live chapter on this machine. Positions, the box
# carrier and seat feedback never enter a save or the online objective packet.

static func available(p: Node3D) -> bool:
	return is_instance_valid(p) and p.global_position.is_finite() and not p.parked and p.knock_t <= 0.0 \
		and not p.afloat and not p.indoors and not p.house_view and p.carried_by == null and p.mode not in ["plane", "jetpack"]

static func friends(main: Node) -> Array:
	var coop: Node = main.get("coop")
	if not coop or coop.members.is_empty() or main.get("travel_pending") or main.get("begin_pending"): return []
	if not main.multiplayer.multiplayer_peer is OfflineMultiplayerPeer: return []
	var out := []
	for m in coop.members:
		if not m.get("disconnected", false) and is_instance_valid(m.rider) and available(m.rider): out.append(m.rider)
	return out

static func credit(main: Node, p: Node3D, quest: String, words: String):
	if p == main.me(): return
	for m in main.coop.members:
		if m.rider != p: continue
		var helped: Dictionary = m.get_or_add("chapter_help", {})
		helped[quest] = int(helped.get(quest, 0)) + 1
		main.coop.say_to(p, words, 3.5)
		return

# The shared victory card covers the riders' own status lines. Thank the
# helpers there too, before StoryCoop settles and clears their chapter counts.
static func thanks(main: Node, quest: String) -> String:
	var coop: Node = main.get("coop")
	if not coop or not coop.get("members") is Array: return ""
	var seats := PackedStringArray()
	var total := 0
	for m in coop.members:
		var jobs := int(m.get("chapter_help", {}).get(quest, 0))
		if jobs <= 0: continue
		seats.append("P%d" % m.index)
		total += jobs
	if seats.is_empty(): return ""
	var who := " + ".join(seats) if seats.size() <= 3 else "%d teammates" % seats.size()
	return "★  %d %s from %s  ★" % [total, "assist" if total == 1 else "assists", who]

static func _task(content: Node, id: String):
	match id:
		"q_mike_pizza": return content.first_hour.door if content.first_hour else null
		"q_ty_trail_connections": return content.trail_network.task if content.trail_network else null
		"q_shannon_tour": return content.greenville_welcome.tour if content.greenville_welcome else null
		"q_tima_daycare": return content.room_to_grow.beat if content.room_to_grow else null
	return null

# The offer and the press ask the same question. Recheck at button time so
# that two pads reaching the same item on one frame cannot both take it.
static func action(main: Node, p: Node3D, press: bool) -> String:
	var c: Node = main.get("content")
	if not c or not c.has_method("st") or main.free_play() or p not in friends(main): return ""
	if not available(main.me()) or c.get("_mission_resetting") or c.talk.visible: return ""
	for id in c.st().get("quests", {}):
		var task = _task(c, id)
		if task and task.has_method("friend_action"):
			var words: String = task.friend_action(p, press)
			if words != "": return words
	return ""

# StoryCoop.guidance has already made this seat a private copy.
static func guide(main: Node, p: Node3D, state: Dictionary):
	if not is_instance_valid(p) or p == main.me() or not main.get("content"): return
	var id := str(state.get("id", ""))
	var c: Node = main.content
	if not c.has_method("st") or not c.st().get("quests", {}).has(id) or p not in friends(main): return
	var task = _task(c, id)
	if not task or not task.has_method("friend_guide"): return
	var role: Dictionary = task.friend_guide(p)
	if role.is_empty(): return
	state.can_help = true
	state.objective = role.objective
	state.hint = role.objective
	var at: Vector3 = role.get("at", Vector3.INF)
	if at.is_finite(): state.target = [at.x, at.y, at.z]
