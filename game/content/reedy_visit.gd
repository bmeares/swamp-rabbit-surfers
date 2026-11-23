extends RefCounted
# Finishing a story chapter leaves a shop visit in the save. The reward panel and pause shortcut open the shop in
# place, and opening it from any entry clears the visit. Active missions take precedence over the shop reminder.
const KEY := "reedy_visit"
const ID := "reedy_rides"
const TITLE := "Visit Reedy Rides"

# content.advance, on a chapter's first completion (prize: its vehicle_reward, or "").
static func begin(content, quest_id: String, ride: String) -> void:
	content.st()[KEY] = {"quest": quest_id, "ride": ride}

static func due(content) -> bool:
	return content != null and content.main != null and not content.main.free_play() and content.st().get(KEY) is Dictionary

static func ride(content) -> String:
	return str(content.st().get(KEY, {}).get("ride", "")) if due(content) else ""

# lifestyle.shop: the store opened, so the errand is done. Returns the ride to show first ("" for none).
static func visited(content) -> String:
	if not due(content): return ""
	var r := ride(content)
	content.st().erase(KEY)
	return r

static func objective(content) -> String:
	var what := "see your new %s" % ride_name(content) if ride(content) != "" else "spend your reward"
	return "Open Pause → Reedy Rides · Shop to %s." % what

static func ride_name(content) -> String:
	var r := ride(content)
	return str(content.VEHICLE_NAMES.get(r, r.replace("_", " "))).to_lower()

# content.mission_text: heading line, then the objective.
static func text(content) -> String:
	return TITLE + "\n" + objective(content)

# content.active_mission_summary (the map card, slot summary, co-op snapshot): the same keys as a mission's summary.
static func summary(content) -> Dictionary:
	return {"id": ID, "title": TITLE, "giver": "", "objective": objective(content), "step_text": "After the chapter", "progress": -1.0,
		"progress_label": "", "state": "next", "chapter": 0, "final": false, "gig": false}

# content.victory_entry: the card's "Next" line.
static func next_line(content) -> String:
	return "Reedy Rides · " + ("see your new %s" % ride_name(content) if ride(content) != "" else "spend your reward")
