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

# lifestyle.shop: the store opened, so the errand is done. Returns the ride to show first ("" for the Gear shelf).
static func visited(content) -> String:
	if not due(content): return ""
	var r := "" if gear_first(content) or _powerup_first(content) else ride(content)
	content.st().erase(KEY)
	return r

# Her first visit, after Mike's chapter, is about gear (Bennett). Later ones start with the ride she has just been given.
static func gear_first(content) -> bool:
	return str(content.st().get(KEY, {}).get("quest", "")) == "q_mike_pizza"

# Steve recommends a power-up. Whoever has not bought one yet finds the Gear shelf open after his chapter too.
static func _powerup_first(content) -> bool:
	return str(content.st().get(KEY, {}).get("quest", "")) == "q_steve_concert" and not content.powerup_purchased()

static func _what(content) -> String:
	if gear_first(content): return "pick your first Rabbit gear"
	if _powerup_first(content): return "pick Ears, Tails or Legs"
	return "see your new %s" % ride_name(content) if ride(content) != "" else "spend your reward"

static func objective(content) -> String:
	return "Open Pause → Reedy Rides · Shop to %s." % _what(content)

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
	return "Reedy Rides · " + _what(content)
