extends RefCounted
# Skate School: Mike's skates are hers for the lesson, and hers to keep after it.
const QUEST := "q_skate_school"

# main._apply_play: from the park on, until the lesson is over.
static func skates(save: Dictionary) -> bool:
	var quests = save.get("quests", {})
	var qs = quests.get(QUEST) if quests is Dictionary else null
	return qs is Dictionary and int(qs.get("step", 0)) >= 1

# content._step_begin: they are on her feet as the lesson starts.
static func began(content, id: String):
	if id != QUEST or content.step(id).get("type", "") != "ride_mode_distance": return
	var p: Node3D = content.main.me()
	if p == null: return
	content.main._apply_play(p)
	if "skates" not in p.allowed and skates(content.st()): p.allowed.append("skates")
	if p.mode != "skates" and (p.can_select_vehicle() or content.main.get("travel_pending")): p.mode = "skates"
