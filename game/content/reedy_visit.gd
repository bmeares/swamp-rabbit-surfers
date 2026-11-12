extends RefCounted
# b93 (Bennett): after each story mission the player goes to Reedy Rides by default; the reward panel's old "ride it
# now" choice is gone. Finishing a story chapter the first time leaves one errand in the save, "reedy_visit"
# {quest, ride}. Until the rider opens the Reedy Rides store, the guidance between chapters (mission text, the guide's
# card, beacon and route, the map card, the slot summary) points at the store's Washington Street door instead of the
# next chapter's giver. Every way into the store counts: the reward panel's "Go to Reedy Rides" button (it opens the
# store menu in place, on the Gear tab; no trip), walking in at the door, the map's travel, or Pause → Reedy Rides ·
# Shop. Since the reward panel's only button opens the store, the door guidance is seen only when a save is loaded
# with the errand still pending. An active mission or accepted gig still comes first, and the next chapter can be started at any time (its
# completion simply leaves the next errand). Older saves have no errand and keep pointing at the next chapter.
const KEY := "reedy_visit"
const ID := "reedy_rides"
const TITLE := "Visit Reedy Rides"
const NEAR_ACTION := "Enter Reedy Rides"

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
	var r := ride(content)
	var what: String = ("to see your new %s" % ride_name(content)) if r != "" else "to spend your reward on gear and rides"
	return "Head to Reedy Rides on Washington Street %s. %s at the door to go in, or open it from Pause." % [what, load("res://ui/input_prompts.gd").action("use")]

static func ride_name(content) -> String:
	var r := ride(content)
	return str(content.VEHICLE_NAMES.get(r, r.replace("_", " "))).to_lower()

# content.mission_text: heading line, then the objective.
static func text(content) -> String:
	return TITLE + "\n" + objective(content)

# content.story_marks: the store's door ({} if the store entry is missing).
static func mark(content) -> Dictionary:
	var life = content.main.get("lifestyle")
	var v: Dictionary = life.store_entry() if life else {}
	if v.is_empty(): return {}
	var at := Vector2(float(v.x), float(v.z))
	return {"xz": at, "position": content.main.ground(at), "label": "Reedy Rides", "near_action": NEAR_ACTION}

# content.active_mission_summary (the map card, slot summary, co-op snapshot): the same keys as a mission's summary.
static func summary(content) -> Dictionary:
	return {"id": ID, "title": TITLE, "giver": "", "objective": objective(content), "step_text": "After the chapter", "progress": -1.0,
		"progress_label": "", "state": "next", "chapter": 0, "final": false, "gig": false}

# content.victory_entry: the card's "Next" line.
static func next_line(content) -> String:
	return "Reedy Rides · " + ("see your new %s" % ride_name(content) if ride(content) != "" else "spend your reward")
