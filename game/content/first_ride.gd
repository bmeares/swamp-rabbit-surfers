extends RefCounted
# b93 (Bennett: "the tutorial at the start needs to teach the player how to switch vehicles (Y button or tab for PC), so
# have the Main Street Mike pizza mission start on foot to pick up the pizza, then have the player change vehicle to the
# bike"). Main St Mike's first shift (q_mike_pizza, its deliver step) now runs:
#   start    the rider (and any local co-op riders) is put on foot; Mike's bike is not lent yet
#   pickup   walking up to Mike hands over the pizza and lends his delivery bike (main._apply_play allows "bike" from
#            here on); a rider who got there on other wheels is put on foot to take it
#   lesson   the delivery waits until player 1 is on the bike, switched with Switch wheels (cycle_mode: Tab, Y, or the
#            touch Wheels button). ui/onboarding.gd shows the card with the device's own glyph, the mission text says
#            the same, and cycling onto another ride gets a nudge back to the bike. Never skippable, never parks the
#            rider; it waits through menus and comes back after them.
#   ride     qs.on_bike is saved; the delivery and the return to Mike continue as before.
# Saves: a shift saved before the pickup lends the bike at the pickup; one saved after it without on_bike asks for the
# switch (the bike is lent from the pickup on, so it is always there to switch to); the later steps never ask.
const QUEST := "q_mike_pizza"
const RIDE := "bike"
const DONE_KEY := "on_bike"
const PROMPTS = preload("res://ui/input_prompts.gd")

static var _nudged := ""  # the wrong ride last nudged about: one message per switch, not one per frame

static func _state(save: Dictionary) -> Dictionary:
	var quests = save.get("quests", {})
	var qs = quests.get(QUEST) if quests is Dictionary else null
	return qs if qs is Dictionary else {}

# main._apply_play: the pizza is aboard (or the shift is past its delivery), so Mike's bike is lent.
static func bike_lent(save: Dictionary) -> bool:
	var qs := _state(save)
	return not qs.is_empty() and (int(qs.get("step", 0)) > 0 or float(qs.get("n", 0.0)) >= 1.0 or int(qs.get("cargo", 0)) > 0)

# The switch lesson is under way: the pizza is picked up and player 1 has not been on the bike since.
static func pending(content) -> bool:
	if content == null or content.main == null or content.main.free_play() or not content.data.get("quests", {}).has(QUEST): return false
	var story_coop: Node = content.main.get_node_or_null("StoryCoop")
	if story_coop and story_coop.guest() and story_coop.shared(): return false  # helping the host's story: its own shift waits
	var qs := _state(content.st())
	return not qs.is_empty() and content.step(QUEST).get("type", "") == "deliver" and float(qs.get("n", 0.0)) >= 1.0 and not qs.get(DONE_KEY, false)

# content._step_begin: Mike's shift (a new start, or a retry back at Mike) begins on foot.
static func step_began(content, id: String) -> void:
	if id != QUEST or content.step(QUEST).get("type", "") != "deliver" or float(content.st().quests[QUEST].get("n", 0.0)) > 0.0: return
	_on_foot(content)

# content._quest_tick, right after the pickup: Mike lends the bike and the pizza is taken on foot.
static func picked_up(content, id: String) -> void:
	if id != QUEST: return
	_on_foot(content)
	content.main.msg = "Mike lends you his delivery bike. " + instruction(content.main)

# content._quest_tick, deliver step: true while the delivery waits for the switch (the caller skips the step).
static func holds(content, id: String, mode: String) -> bool:
	if id != QUEST or not pending(content): return false
	if mode == RIDE:
		content.st().quests[QUEST][DONE_KEY] = true
		_nudged = ""
		content._objective_jingle()
		content.commit("")
		content.main.msg = "That's it, you're riding Mike's bike! Now follow the gold guide to deliver the pizza."
		return false
	if mode not in ["walk", "bus"] and mode != _nudged:
		_nudged = mode
		content.main.msg = wrong_ride(mode)
	return true

# Every local rider on foot, with the vehicles the save allows right now.
static func _on_foot(content) -> void:
	_nudged = ""
	var riders: Array = []
	if content.main.me(): riders.append(content.main.me())
	for r in content.get_tree().get_nodes_in_group("coop_riders"):
		if r not in riders: riders.append(r)
	for p in riders:
		if p.mode != "walk": p.mode = "walk"
		content.main._apply_play(p)

# "press Tab" / "press Y" (the player's own binding) / "tap the Wheels button".
static func how() -> String:
	return "tap the Wheels button" if PROMPTS.device() == "touch" else "press " + PROMPTS.key("cycle_mode")

static func _how_cap() -> String:
	var t := how()
	return t.left(1).to_upper() + t.substr(1)

static func wrong_ride(mode: String) -> String:
	return "That's the %s. %s again until you're on the bike." % [load("res://content/mission_briefing.gd").mode_names([mode]), _how_cap()]

# The mission text while the lesson is pending (mission_briefing.gd, the guide's card and objective line).
static func instruction(main: Node) -> String:
	var p = main.me()
	if p and p.mode not in ["walk", RIDE]: return wrong_ride(p.mode)
	return "Switch to the bike: %s." % how()

# ui/onboarding.gd's card while the lesson is pending ({} otherwise): kicker, title, body and the action whose glyph shows.
static func lesson(main: Node) -> Dictionary:
	if main == null or main.get("content") == null or not pending(main.content): return {}
	var p = main.me()
	var wrong: bool = p != null and p.mode not in ["walk", RIDE]
	return {"kicker": "NEW SKILL  ·  SWITCH WHEELS", "title": "Hop on Mike's bike", "glyph": "cycle_mode",
		"body": wrong_ride(p.mode) if wrong else "%s to switch to the bike. Hold it to pick from all your rides." % _how_cap()}
