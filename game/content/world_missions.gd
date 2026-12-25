extends Node
# Native side stories. Existing quest state owns advancement/rewards; this node
# supplies the board, optional practice, and purposeful service activities.
# All callbacks validate the exact quest step and panel that opened them.
const TRACKED := "tracked_world_mission"
const ROUTE_KEY := "world_route"
const WORK_KEY := "world_activity"
const ACTIVITIES := ["echo", "route", "timed_route", "batting", "hop", "tricks"]  # b93: Knox's district steps became district/jobs/
const PHOTO_M := 14.0   # m from the spot: here the button takes the picture
const PRACTICE_ACTIVITIES := ["timed_route", "batting", "hop", "tricks"]  # b93: Tina's grid build became content/room_to_grow/
const BRIEFING = preload("res://content/mission_briefing.gd")
const DIFF = preload("res://content/difficulty.gd")  # b39 story difficulty
var main: Node
var session: Dictionary = {}
var session_panel: Control
var chime: AudioStreamPlayer
var _tones: Dictionary = {}
var _last_route := ""
var _last_position := Vector3.INF
const TRAVEL_JUMP_M := 40.0  # farther than this in one frame was fast travel; main.recover_stuck lifts her off a wall by up to 32 m
var trial_practice: Dictionary = {}
var arena  # content/mission_arena.gd: in-world hop / tricks / build rounds
var hands: Node3D  # content/handwork/workshop.gd: the "plan" and "stencil" steps, done by hand in the world
var stops: Node3D  # content/stops/stops.gd: what stands at a route's stops, and what she does there
var batting_game: Node3D
var _observation: Node3D
var _observation_key := ""
var _observation_species := ""
var _observation_animal: Node3D

func _ready():
	arena = preload("res://content/mission_arena.gd").new(self)
	name = "WorldMissions"
	hands = preload("res://content/handwork/workshop.gd").new()
	hands.wm = self
	add_child(hands)
	stops = preload("res://content/stops/stops.gd").new()
	stops.wm = self
	add_child(stops)
	chime = AudioStreamPlayer.new()
	chime.bus = "SFX" if AudioServer.get_bus_index("SFX") >= 0 else "Master"
	chime.volume_db = -13.0
	add_child(chime)

func state() -> Dictionary:
	return main.content.st() if main.content else main.save

func _quest_data(id: String) -> Dictionary:
	if main.content: return main.content.data.quests.get(id, {})
	var raw: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/content/quests.json"))
	for q in raw.quests:
		if q.id == id: return q
	return {}

func missions() -> Array:
	return main.content.data.quests.values().filter(func(q): return q.get("world_mission", false))

func completed(id: String) -> bool:
	var s := state()
	return id in s.get("story_completed", []) or id in s.get("done", [])

func available(q: Dictionary) -> bool:
	return main.content.quest_prerequisites(q)

func on_started(q: Dictionary):
	if q.get("story", false): state()[TRACKED] = q.id

func record_completion(q: Dictionary):
	for unlock in q.get("reward_unlocks", []):
		if unlock not in state().owned: state().owned.append(unlock)
	if not q.get("world_mission", false): return
	var s := state()
	var keepsake: String = q.get("souvenir", {}).get("id", "")
	var collected: Array = s.get_or_add("world_souvenirs", [])
	if not keepsake.is_empty() and keepsake not in collected: collected.append(keepsake)
	if s.get(TRACKED, "") == q.id: s[TRACKED] = ""
	_last_route = ""
	_last_position = Vector3.INF

func _repair_keepsakes():
	# Old saves and interrupted reward screens still derive the earned collection
	# from completed quests. Never replay the currency/friendship reward here.
	for q in main.content.data.quests.values():
		if completed(q.id): record_completion(q)

func tracked_id() -> String:
	var id: String = state().get(TRACKED, "")
	var q: Dictionary = main.content.data.quests.get(id, {})
	if id.is_empty(): return ""
	if q.is_empty() or not q.get("story", false) or completed(id) or not available(q):
		state()[TRACKED] = ""
		return ""
	return id

func _scene_owns_guidance() -> bool:
	if main.free_play(): return true
	var life = main.lifestyle
	return life != null and (not life.concert_return.is_empty() or is_instance_valid(life.director.panel))

# b39: a step's goals at the current difficulty (time limits a little tighter, score targets a little higher on
# Medium / Hard; optional medal times never change). Easy returns the step itself.
func time_limit(sp: Dictionary) -> float:
	return DIFF.time_limit(main, float(sp.get("time_limit", 240.0)))

func tiered(sp: Dictionary) -> Dictionary:
	var out := sp.duplicate(true)
	if sp.has("time_limit") and sp.get("activity", "") in ["timed_route", "tricks"]: out.time_limit = time_limit(sp)
	if sp.has("target") and sp.get("activity", "") == "tricks": out.target = DIFF.score_target(main, int(sp.target))
	if sp.get("activity", "") == "hop" and not sp.get("oak", false) and sp.has("course") and not sp.course.is_empty():
		var origin: Array = sp.course[0]
		var gap := DIFF.hop_spacing(main)
		for rows in [out.course, out.get("collect", [])]:
			for row in rows:
				row[0] = float(origin[0]) + (float(row[0]) - float(origin[0])) * gap
				row[2] = float(origin[2]) + (float(row[2]) - float(origin[2])) * gap
				row[1] = float(origin[1]) + (float(row[1]) - float(origin[1])) * (1.0 + (gap - 1.0) * 0.35)
	if sp.get("activity", "") == "batting": out.contacts = DIFF.batting_contacts(main)
	return out

func _place(id: String) -> Vector3:
	if not main.content:
		var places: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/content/story_places.json"))
		var point: Dictionary = places.get(id.trim_prefix("story:"), {})
		return main.ground(Vector2(point.xz[0], point.xz[1])) if point.has("xz") else Vector3.INF
	var at = main.content.place(id)
	return at if at is Vector3 else Vector3.INF

func _npc_position(id: String) -> Vector3:
	if main.content.npcs.has(id): return main.content.npcs[id].global_position
	return main.content.story_meeting(id)

func track(id: String, close := true):
	var q: Dictionary = main.content.data.quests.get(id, {})
	if q.is_empty() or completed(id) or not available(q): return
	state()[TRACKED] = id
	main.content.commit("Tracking: " + q.title)
	_last_route = ""
	_last_position = Vector3.INF
	if close: main.lifestyle.close_panel()

func tracked_text() -> String:
	if _scene_owns_guidance() or (arena != null and arena.active()): return ""
	var id := tracked_id()
	if id.is_empty():
		var fallback := _mission_id_for_help()
		if step_running(fallback): id = fallback
	if id.is_empty(): return ""
	var q: Dictionary = main.content.data.quests[id]
	if trial_practice.get("id", "") == id: return q.title + " · Practice\n" + route_status(id).instruction
	if not state().quests.has(id):
		return ("Chapter %d · %s\n%s" % [main.content.chapter_number(id), q.title, BRIEFING.instruction(main, id)]) if main.content.is_chapter(id) else "%s%s\n%s" % [q.title, "" if q.get("story", false) else " · World Mission", BRIEFING.instruction(main, id)]  # b39 UI: a story chapter is not a World Mission
	var qs: Dictionary = state().quests[id]
	var task: String = route_status(id).get("instruction", "") if step_running(id) else BRIEFING.instruction(main, id)
	return "%s · %d/%d\n%s" % [q.title, int(qs.step) + 1, q.steps.size(), task]

func guidance_progress() -> Dictionary:
	if _scene_owns_guidance() or (arena != null and arena.active()): return {"visible": false}
	var tracked := tracked_id()
	var chapter: bool = main.content != null and (tracked.is_empty() or main.content.is_chapter(tracked))  # b93: a tracked World Mission keeps its own readout
	var trail: Node = main.content.get("trail_network") if chapter else null
	if trail and trail.active(): return trail.guidance_progress()  # b93: wishes heard, comfort, lamps
	var yard: Node = main.content.get("room_to_grow") if chapter else null
	if yard and yard.active(): return yard.guidance_progress()  # b93: Tina's yard signals, kit stack, opening day
	var welcome: Node = main.content.get("greenville_welcome") if chapter else null
	if welcome and welcome.active(): return welcome.guidance_progress()  # b93: Shannon's tour shows its one group indicator itself
	var finale: Node = main.content.get("district_finale") if chapter else null
	if finale and finale.active(): return finale.guidance_progress()  # b93: Knox's finale shows its one readout itself
	var side: String = main.content.active_side_quest() if main.content and tracked.is_empty() else ""
	if side != "" and main.content.step(side).type == "ride_mode_distance":      # skating, climbing: how far along
		var far: float = main.content.step(side).meters
		var gone := clampf(float(main.content.st().quests[side].n), 0.0, far)
		return {"visible": true, "value": gone, "max": far, "label": "%s to go" % preload("res://ui/units.gd").distance(far - gone)}
	var id := _mission_id_for_help()
	if id.is_empty() or not step_running(id): return {"visible": false}
	var status := route_status(id)
	return {"visible": true, "value": float(status.index) + float(status.fraction), "max": float(status.total), "label": status.progress}

func _mission_id_for_help() -> String:
	if not trial_practice.is_empty(): return trial_practice.id
	var selected := tracked_id()
	if not selected.is_empty(): return selected
	for id in state().quests:
		if main.content.data.quests.get(id, {}).get("story", false): return id
	for q in main.content.data.quests.values():
		if q.get("story", false) and main.content.quest_available(q, false): return q.id
	return ""

func open_help(id := ""):
	_cancel_session()
	if arena != null and arena.active():
		var round_label: String = arena.run.spec.label
		main.lifestyle.show_panel("Help · " + round_label, BRIEFING.arena_controls(arena.run.spec))
		_button("End this round · no cost", func(): arena.cancel(); main.lifestyle.close_panel())
		_focus()
		return
	if id.is_empty(): id = _mission_id_for_help()
	var q: Dictionary = main.content.data.quests.get(id, {})
	if q.is_empty():
		main.lifestyle.show_panel("Mission help", "Meet a neighbor with a mission marker, or choose a story from World Missions.")
		_first_steps_button()
		_focus()
		return
	var detail := BRIEFING.help(main, id)
	if step_running(id): detail = route_status(id).instruction + "\n\n" + BRIEFING.activity_goal(tiered(_route_spec(id))) + ("\n\nRide through the gates in order. A ride change or fast travel sends you back to the last one." if _route_spec(id).activity == "timed_route" else "\n\nThe stops can wait, and you can get there any way you like.")
	main.lifestyle.show_panel("Help · " + q.title, detail)
	if step_running(id):
		var sp: Dictionary = _route_spec(id)
		var r: Dictionary = _route_state(id)[ROUTE_KEY]
		_label("Route stops", Color("efc77d"))
		for i in sp.checkpoints.size(): _label(("✓ " if i < int(r.index) else "→ " if i == int(r.index) else "○ ") + sp.checkpoints[i].label)
	if step_running(id) and _route_spec(id).activity == "timed_route":
		_button("Retry from the start · no cost", retry_trial.bind(id))
	_show_checklist(id)
	_first_steps_button()
	_focus()

# b32: the first-steps walkthrough can be replayed from any Help page.
func _first_steps_button():
	var guide = main.lifestyle.guide if main.lifestyle else null
	if guide and guide.get("onboarding"):
		_button("Replay the tutorial (sprint, jump, map, camera)", func(): main.lifestyle.close_panel(); guide.onboarding.start_tips())

func _show_checklist(id: String):
	var q: Dictionary = main.content.data.quests[id]
	var current := int(state().quests.get(id, {}).get("step", -1))
	_label("Mission steps", Color("efc77d"))
	for i in q.steps.size():
		var done: bool = completed(id) or (current >= 0 and i < current)
		var prefix := "✓ " if done else "→ " if i == current else "○ "
		_label(prefix + BRIEFING.step_label(main, q.steps[i]), Color("efc77d") if i == current else Color("b7c9bd") if done else Color("eae7dd"))

func tracked_marks() -> Array:
	if arena != null and arena.active(): return arena.mark()
	if _scene_owns_guidance(): return []
	var id := tracked_id()
	if id.is_empty():
		var fallback := _mission_id_for_help()
		if step_running(fallback): id = fallback
	if id.is_empty(): return []
	var q: Dictionary = main.content.data.quests[id]
	var at := Vector3.INF
	var label: String = q.title
	var near_action := "Meet here"
	if not state().quests.has(id) and trial_practice.get("id", "") != id:
		at = _npc_position(q.giver)
		label = "Meet " + main.content.npc(q.giver).name
	else:
		var qs: Dictionary = _route_state(id)
		var sp: Dictionary = q.steps[int(qs.step)]
		if hands.by_hand(sp): return hands.marks(id)
		if state().quests.has(id) and stops.stands(id): return stops.marks(id)
		if step_running(id):
			var r: Dictionary = qs[ROUTE_KEY]
			var stop_id: String = _route_origin(sp, r) if r.get("recovering", false) else sp.checkpoints[int(r.index)].place
			at = _place(stop_id) if r.get("recovering", false) else stops.spot(id, int(qs.step), int(r.index))
			label = "Resume this leg here" if r.get("recovering", false) else sp.checkpoints[int(r.index)].label
		elif sp.type == "talk_to": at = _npc_position(sp.npc)
		elif sp.type == "deliver":  # b39: pickup, waypoints, drop
			var to = main.content.deliver_point(id)
			if to != null: at = to
			var door: Node = main.content.first_hour.door
			if id == door.QUEST and door.due(): near_action = "Ring the bell"
		elif sp.has("place"): at = _place(sp.place)
	if not at.is_finite(): return []
	return [{"xz": Vector2(at.x, at.z), "position": at, "label": label, "near_action": near_action}]

func _label(text: String, color := Color("eae7dd")) -> Label:
	var l := Label.new()
	l.text = text
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.modulate = color
	main.lifestyle.column.add_child(l)
	return l

func _button(text: String, action: Callable) -> Button:
	main.lifestyle.button(text, action)
	return main.lifestyle.column.get_child(main.lifestyle.column.get_child_count() - 1) as Button

func _focus():
	if is_instance_valid(main.lifestyle.panel): ControllerUI.focus_screen(main.lifestyle.panel)

func open_board():
	if not main.content:
		main.lifestyle.show_panel("World Missions", "Character missions and their district workshops are available in the host's story session.")
		return
	_repair_keepsakes()
	_cancel_session()
	var life = main.lifestyle
	if main.free_play():
		_show_districts()
		return
	var finished := 0
	for q in missions():
		if completed(q.id): finished += 1
	life.show_panel("World Missions", "%d of %d neighborhood stories complete." % [finished, missions().size()])
	if not main.content.story_complete(): _label("They open after your first pizza shift with Main St Mike, between two chapters of the story.")
	for q in missions():
		var status := "Complete" if completed(q.id) else ("In progress" if state().quests.has(q.id) else ("Available" if available(q) else (("Between chapters" if main.content.gigs_open() else "After Mike's first shift") if main.content.gig_locked(q) else "More stories to finish")))
		if tracked_id() == q.id: status = "Tracking"
		_button("%s · %s\n%s · %s" % [status, q.title, q.region, q.duration], _show_mission.bind(q.id))
	_button("Field notes & keepsakes", _show_keepsakes)
	_button("District clubs & bonus activities", _show_districts)
	if not tracked_id().is_empty():
		_button("Return guidance to the main story", func(): state()[TRACKED] = ""; main.content.commit("Main story guidance restored."); life.close_panel())
	_focus()

func _show_mission(id: String):
	_cancel_session()
	var q: Dictionary = main.content.data.quests[id]
	var life = main.lifestyle
	var text: String = "%s · %s\n%s\n\nReward: %d Rabbit Bucks, friendship with %s, and %s." % [q.region, q.duration, DIFF.text(main, q.description), main.content.quest_reward(q.id), main.content.npc(q.giver).name, q.souvenir.name]
	if state().quests.has(id): text = "NOW · " + BRIEFING.instruction(main, id) + "\n\n" + text
	if completed(id): text = q.outro + "\n\nKeepsake: " + q.souvenir.name + "\n" + q.souvenir.description
	life.show_panel(q.title, text)
	var learned: Array = state().get("mission_lore", [])
	for i in q.steps.size():
		if "%s:%d" % [id, i] in learned and q.steps[i].has("lore"):
			_label("Greenville note · %s\n%s" % [q.steps[i].lore.title, q.steps[i].lore.text], Color("d8e2d4"))
	for record_line in _arena_records(id): _label(record_line)
	for i in q.steps.size():
		if q.steps[i].get("activity", "") == "timed_route":
			var record: Dictionary = state().get("world_mission_routes", {}).get("%s:%d" % [id, i], {})
			if float(record.get("best_seconds", 0.0)) > 0.0: _label("Personal best · %.1f s · %s" % [float(record.best_seconds), record.get("best_medal", record.get("medal", "Bronze"))])
	if completed(id):
		for i in q.steps.size():
			if q.steps[i].get("activity", "") in PRACTICE_ACTIVITIES and stops.TABLE.stand(id, i).is_empty():      # the ramps and the oak are always there
				_button("Practice · " + q.steps[i].label, _open_activity.bind(id, i, true))
	elif available(q):
		_button("Track this mission" if state().quests.has(id) else "Track · Meet " + main.content.npc(q.giver).name, track.bind(id))
		_button("Task instructions & checklist", open_help.bind(id))
	else:
		_label(main.content.quest_locked_reason(q))
	_button("Place notes & sources", _show_sources.bind(id))
	_button("Back to World Missions", open_board)
	_focus()

func _show_keepsakes():
	_cancel_session()
	_repair_keepsakes()
	main.lifestyle.show_panel("Field Notes & Keepsakes", "Small things that remember the people you helped.")
	for q in missions():
		_label(("★ " if completed(q.id) else "○ ") + q.souvenir.name, Color("efc77d") if completed(q.id) else Color("a1b0a5"))
		_label(q.souvenir.description if completed(q.id) else "Earned from " + q.title + " · " + main.content.npc(q.giver).name)
	_button("Back to World Missions", open_board)
	_focus()

func _show_districts():
	_cancel_session()
	_repair_keepsakes()
	main.lifestyle.show_panel("District clubs", "Pick an activity to visit its workshop. Come back as often as you like." if main.free_play() else "Each finished project opens a workshop. Come back as often as you like.")
	for q in main.content.data.quests.values():
		if not q.has("district_practice"): continue
		var district: Dictionary = q.district_practice
		var earned: bool = district_allowed(q.id)
		_label(("✓ " if earned else "○ ") + district.name, Color("efc77d"))
		_label(district.description if earned else "Opens after " + q.title)
		if earned:
			_label("Location: " + main.content._name(district.place))
			for i in district.activities.size(): _button("Visit · " + district.activities[i].label, func(): main.visit_world_activity.rpc_id(1, q.id, i))
	if not main.free_play(): _button("Back to World Missions", open_board)
	_focus()

func district_allowed(id: String, save: Dictionary = {}) -> bool:
	var q: Dictionary = _quest_data(id)
	if not q.has("district_practice"): return false
	var s: Dictionary = state() if save.is_empty() else save
	return s.get("free_play", false) or q.district_practice.access in s.get("owned", [])

func district_destination(id: String, index: int) -> Vector3:
	var q: Dictionary = _quest_data(id)
	if not q.has("district_practice") or index < 0 or index >= q.district_practice.activities.size(): return Vector3.INF
	var at := _place(q.district_practice.place)
	var beside: Array = q.district_practice.activities[index].get("arrive", [])      # m from the place: next to where it happens
	return at if beside.is_empty() or not at.is_finite() else main.ground(Vector2(at.x + float(beside[0]), at.z + float(beside[1])))

func open_district_activity(id: String, index: int):
	if not main.content:
		main.msg = "This district workshop is available in the host's story session."
		return
	var q: Dictionary = main.content.data.quests.get(id, {})
	if not district_allowed(id): return
	var at := district_destination(id, index)
	var p = main.me()
	if not at.is_finite() or not p or Vector2(p.position.x - at.x, p.position.z - at.z).length() > 20.0: return
	_open_activity(id, 0, true, q.district_practice.activities[index])

func _show_sources(id: String):
	var q: Dictionary = main.content.data.quests[id]
	main.lifestyle.show_panel("Places behind the story", "These missions feature fictional characters, projects, dialogue and game challenges in modeled Greenville locations. Meeting points are authored game stops. The real place details come from these sources.")
	for source in q.get("sources", []):
		_label(source.note)
		_button("Open source · " + source.title, func(): OS.shell_open(source.url))
	# b32: every step's Greenville note names its source too.
	var seen := {}
	for sp in q.steps:
		var note: Dictionary = sp.get("lore", {})
		if note.is_empty() or seen.has(note.url): continue
		seen[note.url] = true
		_label("%s · %s" % [note.title, note.text], Color("d8e2d4"))
		_button("Open source · " + note.source, func(): OS.shell_open(note.url))
	_button("Back to mission", _show_mission.bind(id))
	_focus()

func use_step(id: String) -> bool:
	if not state().quests.has(id): return false
	var sp: Dictionary = main.content.step(id)
	if sp.get("activity", "") not in ACTIVITIES or stops.stands(id): return false
	if main.free_play():
		main.msg = "World Missions use a Story save. Choose a Story slot from the title screen."
		return true
	var player = main.me()
	var at := _place(sp.place)
	if not player or not at.is_finite() or Vector2(player.position.x - at.x, player.position.z - at.z).length() > 10.0 or absf(player.position.y - at.y) > 5.0:
		main.msg = "Go to the mission marker to begin this activity."
		return true
	var allowed: Array = sp.get("allowed_modes", [sp.get("mode", "walk")])
	if not arena.is_kind(sp.activity) and sp.activity != "batting" and player.mode not in allowed:
		main.msg = BRIEFING.change_hint(allowed)
		return true
	track(id, false)
	if sp.activity == "route": return false      # nothing to begin: the stops wait where they are
	if sp.activity == "timed_route":
		if step_running(id): return false
		_run_route(id)
		stops.go()
		main.content.commit("Go!")
		return true
	_open_activity(id, int(state().quests[id].step))
	return true

func _open_activity(id: String, index: int, practice := false, bonus: Dictionary = {}):
	_cancel_session()
	var q: Dictionary = main.content.data.quests.get(id, {})
	if q.is_empty() or index < 0 or index >= q.steps.size(): return
	if practice and not completed(id) and (bonus.is_empty() or not district_allowed(id)): return
	if not practice and (not state().quests.has(id) or int(state().quests[id].step) != index): return
	var sp: Dictionary = q.steps[index] if bonus.is_empty() else bonus
	if sp.get("activity", "") not in ACTIVITIES: return
	session = {"quest": id, "step": index, "practice": practice, "spec": sp, "selected": [], "moves": 0, "dirty": false, "bonus": not bonus.is_empty()}
	var saved: Dictionary = {} if practice else state().quests[id].get(WORK_KEY, {})
	if int(saved.get("version", 0)) == 1 and int(saved.get("step", -1)) == index and saved.get("type", "") == sp.activity: session.saved = saved.duplicate(true)
	else: session.saved = {}
	main.lifestyle.show_panel(sp.label, sp.get("brief", BRIEFING.activity_goal(tiered(sp))))
	session_panel = main.lifestyle.panel
	session_panel.tree_exiting.connect(_panel_exiting.bind(session_panel))
	if sp.activity != "route": session_panel.close.text = "Close practice" if practice else "Save & close"
	match sp.activity:
		"batting":
			batting_game = preload("res://content/mission_batting.gd").new(self)
			batting_game.build()
		"hop", "tricks":
			_button(sp.get("begin", "Start"), _start_arena)
		"route", "timed_route":
			_label(sp.get("brief", ""))
			_label("Ride through all %d gates." % sp.checkpoints.size())
			for i in sp.checkpoints.size(): _label("%d. %s" % [i + 1, sp.checkpoints[i].label])
			_button("Begin the route", _start_route)
	_focus()

func _panel_exiting(old_panel: Control):
	if session_panel == old_panel: _cancel_session()

func _cancel_session(persist := true):
	if batting_game:
		batting_game.cancel()
		batting_game = null
	if persist and not session.is_empty() and session.get("dirty", false) and _work_valid(): main.content.commit("")
	session = {}
	session_panel = null
	if is_instance_valid(chime): chime.stop()

func _session_valid() -> bool:
	if session.is_empty() or not is_instance_valid(session_panel) or session_panel != main.lifestyle.panel: return false
	if session.practice: return district_allowed(session.quest) if session.get("bonus", false) else completed(session.quest)
	return state().quests.has(session.quest) and int(state().quests[session.quest].step) == int(session.step)

func _work_valid() -> bool:
	return not session.is_empty() and not session.practice and is_instance_valid(main) and is_instance_valid(main.content) and state().quests.has(session.quest) and int(state().quests[session.quest].step) == int(session.step)

func _play_tone(frequency: float):
	if not is_instance_valid(chime): return
	if not _tones.has(frequency):
		var stream := AudioStreamWAV.new()
		stream.format = AudioStreamWAV.FORMAT_16_BITS
		stream.mix_rate = 22050
		var samples := 7938
		var pcm := PackedByteArray()
		pcm.resize(samples * 2)
		for i in samples:
			var t := float(i) / 22050.0
			var envelope := minf(1.0, t / 0.008) * exp(-t * 11.0)
			var value := int((sin(TAU * frequency * t) + 0.22 * sin(TAU * frequency * 2.01 * t)) * envelope * 20000.0)
			pcm.encode_s16(i * 2, clampi(value, -32768, 32767))
		stream.data = pcm
		_tones[frequency] = stream
	chime.stream = _tones[frequency]
	chime.play()

func _finish_activity(message: String):
	if not _session_valid(): return
	var id: String = session.quest
	var index := int(session.step)
	var practice: bool = session.practice
	var bonus: bool = session.get("bonus", false)
	if not practice and _work_valid(): state().quests[id].erase(WORK_KEY)
	_cancel_session(false)
	main.lifestyle.close_panel()
	if practice:
		main.lifestyle.show_panel("Practice complete", message)
		_button("Back to district club" if bonus else "Back to mission", _show_districts if bonus or not main.content.data.quests[id].get("world_mission", false) else _show_mission.bind(id))
		_focus()
		return
	# A double click or stale UI callback cannot advance the following objective.
	if state().quests.has(id) and int(state().quests[id].step) == index:
		main.content.advance(id)
		main.msg = message  # the goal line says what comes next, the victory card what it paid

func _route_state(id: String) -> Dictionary:
	return trial_practice if trial_practice.get("id", "") == id else state().quests.get(id, {})

func _route_spec(id: String) -> Dictionary:
	var qs := _route_state(id)
	return main.content.data.quests[id].steps[int(qs.step)] if not qs.is_empty() else {}

func step_running(id: String) -> bool:
	if not main.content.data.quests.has(id): return false
	var qs := _route_state(id)
	if qs.is_empty(): return false
	var sp := _route_spec(id)
	var r: Dictionary = qs.get(ROUTE_KEY, {})
	return sp.get("activity", "") in ["route", "timed_route"] and not r.is_empty() and int(r.get("step", -1)) == int(qs.step) and int(r.get("index", -1)) >= 0 and int(r.index) < sp.checkpoints.size()

func _start_route():
	if not _session_valid(): return
	var id: String = session.quest
	var index := int(session.step)
	var sp: Dictionary = session.spec
	if session.practice:
		if sp.activity != "timed_route": return
		var player = main.me()
		if not player or player.global_position.distance_to(_place(sp.place)) > 10.0 or player.mode not in sp.allowed_modes:
			main.msg = "Visit the route start on your bike before beginning practice."
			return
		trial_practice = {"id": id, "step": index, "n": 0.0}
	if not step_running(id): _run_route(id)
	_cancel_session()
	main.lifestyle.close_panel()
	main.content.commit("Ride through the gates!")

func _start_arena():
	if not _session_valid(): return
	var id: String = session.quest
	var index := int(session.step)
	var practice: bool = session.practice
	var bonus: bool = session.get("bonus", false)
	var sp: Dictionary = session.spec
	var player = main.me()
	var at := _place(sp.place)
	var off: Array = sp.get("offset", [0, 0])
	if not player or not at.is_finite() or Vector2(player.global_position.x - at.x - float(off[0]), player.global_position.z - at.z - float(off[1])).length() > 35.0:
		main.msg = "Go to the activity marker to start this round."
		return
	_cancel_session()
	main.lifestyle.close_panel()
	arena.start(id, index, practice, tiered(sp), bonus)

func _arena_records(id: String) -> Array:
	var out: Array = []
	var records: Dictionary = state().get("world_mission_arena", {})
	var q: Dictionary = main.content.data.quests.get(id, {})
	for i in q.get("steps", []).size():
		var sp: Dictionary = q.steps[i]
		if not arena.is_kind(sp.get("activity", "")): continue
		var record: Dictionary = records.get("%s:%d:%s" % [id, i, sp.activity], {})
		if int(record.get("best_score", 0)) > 0: out.append("Best · %s · %d points" % [sp.label, int(record.best_score)])
		elif float(record.get("best_seconds", 0.0)) > 0.0: out.append("Best · %s · %.1f s" % [sp.label, float(record.best_seconds)])
	return out

# She has her hands full, or stands right beside something this mission wants done: a landmark card does not ask for the button.
func at_work() -> bool:
	for id in state().quests.keys() + [trial_practice.get("id", "")]:
		if _route_state(id).has(ROUTE_KEY) and step_running(id) and _route_spec(id).activity == "timed_route": return true  # riding a relay
	return stops.here() or hands.place != null and (hands.place.working and hands.gap(main.me()) < hands.NEAR_M or hands.place.get("who") == main.me())

func arena_use(p: Node) -> bool:
	var stand: Node = main.lifestyle.get("valet") if main.lifestyle else null  # Mary's stand: ribbons, handlebars, a dog that wants petting
	if stand and stand.use(p): return true
	if stops and stops.use(p): return true  # a sketch, a flag, a parcel
	if hands and hands.use(p): return true  # a pot, a crate, the print table
	if photo_stop(): return get_node("/root/Interact").explore.photo.enter()
	var yard: Node = main.content.get("room_to_grow") if main.content else null  # b93: Tina's beats own Use (pieces, the cargo bike)
	if yard and yard.use(p): return true
	var welcome: Node = main.content.get("greenville_welcome") if main.content else null  # b93: Shannon's tour owns Use (the group photo, the e-bike)
	if welcome and welcome.use(p): return true
	var finale: Node = main.content.get("district_finale") if main.content else null  # b93: Knox's machines own Use
	if finale and finale.use(p): return true
	return arena != null and arena.use(p)

func arena_prompt() -> String:
	var stand: Node = main.lifestyle.get("valet") if main.lifestyle else null
	var line: String = stand.prompt() if stand else ""
	if line == "" and stops: line = stops.prompt()
	if line == "" and hands: line = hands.prompt()
	if line != "": return line
	var yard: Node = main.content.get("room_to_grow") if main.content else null
	line = yard.prompt() if yard else ""
	if line != "": return line
	var welcome: Node = main.content.get("greenville_welcome") if main.content else null
	line = welcome.prompt() if welcome else ""
	if line != "": return line
	line = arena.prompt() if arena else ""
	if line != "": return line
	if photo_stop(): return "F to take a picture"
	var p = main.me()
	var cid: String = main.lifestyle.civic_target(p) if (main.lifestyle and p != null) else ""
	if cid != "":
		var csp: Dictionary = main.content.step(cid)
		if csp.get("activity", "") in ["batting", "timed_route"] and csp.has("label"):
			var lbl: String = str(csp.label)
			return "F to " + lbl.left(1).to_lower() + lbl.substr(1)
	return ""

# She stands where a mission wants a picture: Use opens the camera (people and dogs come first).
func photo_stop() -> bool:
	var p = main.me()
	if not main.content or p == null or p.mode == "plane": return false
	for id in state().quests:
		if not main.content.data.quests.get(id, {}).get("world_mission", false): continue
		var sp: Dictionary = main.content.step(id)
		if sp.get("type", "") != "photo": continue
		var at := _place(sp.place)
		if not at.is_finite() or absf(at.y - p.global_position.y) > 6.0 or Vector2(at.x - p.global_position.x, at.z - p.global_position.z).length() > PHOTO_M: continue
		var crowd := get_node_or_null("/root/Crowd")
		if main.content.npc_prompt(p) != "" or crowd != null and crowd.dogs.prompt(p) != "": return false
		var ix := get_node_or_null("/root/Interact")
		return ix != null and ix.get("explore") != null and ix.explore.get("photo") != null and ix.explore.photo.can_enter()
	return false

func retry_trial(id: String):
	var practice: bool = trial_practice.get("id", "") == id
	if _route_spec(id).get("activity", "") != "timed_route": return
	_route_state(id).erase(ROUTE_KEY)
	trial_practice = {}
	_last_route = ""
	main.lifestyle.close_panel()
	main.content.commit("Return to the start marker, then choose Practice on World Missions to retry for free." if practice else "Return to the start marker and Use to retry the Reedy Relay. No money lost.")

func _route_origin(sp: Dictionary, r: Dictionary) -> String:
	return sp.place if int(r.index) == 0 else sp.checkpoints[int(r.index) - 1].place

func photo_target() -> Dictionary:
	if not is_instance_valid(main) or not main.get("content") or main.free_play(): return {}
	var id := _mission_id_for_help()
	if id.is_empty() or not state().quests.has(id): return {}
	var sp: Dictionary = main.content.step(id)
	if sp.type != "photo" or not sp.has("species_any"): return {}
	return {"quest": id, "step": int(state().quests[id].step), "species_any": sp.species_any.duplicate(), "place": sp.place, "radius": sp.get("radius", 35.0), "label": sp.get("label", "Frame the wildlife subject")}

func photo_subjects() -> Array:
	_sync_photo_subject()
	if is_instance_valid(_observation_animal): return [[_observation_species, _observation_animal]]
	return []

func _clear_photo_subject():
	if is_instance_valid(_observation): _observation.queue_free()
	_observation = null
	_observation_animal = null
	_observation_key = ""
	_observation_species = ""

func _sync_photo_subject():
	var target := photo_target()
	var player = main.me() if is_instance_valid(main) else null
	if target.is_empty() or not player:
		_clear_photo_subject()
		return
	var stop := _place(target.place)
	if not stop.is_finite() or player.global_position.distance_to(stop) > 90.0:
		_clear_photo_subject()
		return
	var key := "%s:%d" % [target.quest, int(target.step)]
	if _observation_key == key and is_instance_valid(_observation_animal): return
	_clear_photo_subject()
	_observation_key = key
	var sp: Dictionary = main.content.step(target.quest)
	_observation_species = sp.get("observation_species", target.species_any[0])
	_observation = Node3D.new()
	_observation.name = "FieldObservation"
	add_child(_observation)
	var asset := "res://assets/v2/wildlife/%s.glb" % _observation_species
	_observation_animal = load(asset).instantiate() if ResourceLoader.exists(asset) else preload("res://world/wildlife.gd").rabbit_visual()
	for collision in _observation_animal.find_children("*", "CollisionObject3D", true, false): collision.free()
	_observation.add_child(_observation_animal)
	var xz := Vector2(stop.x + 2.5, stop.z)
	if main.has_method("_travel_open_xz"): xz = main._travel_open_xz(xz)
	var at: Vector3 = main.ground(xz) if xz.is_finite() else stop
	_observation_animal.global_position = at
	_observation_animal.rotation.y = -0.7
	var animations := _observation_animal.find_children("*", "AnimationPlayer", true, false)
	if not animations.is_empty():
		for name in ["nibble", "perch", "idle", "sit"]:
			if animations[0].has_animation(name): animations[0].play(name); break
	# A small session light keeps the authored observation leg playable after dark.
	var fill := OmniLight3D.new()
	fill.light_color = Color("f4e5c5")
	fill.light_energy = 0.7
	fill.omni_range = 5.0
	fill.shadow_enabled = false
	_observation.add_child(fill)
	fill.global_position = at + Vector3(0, 1.8, 1.5)

func route_status(id: String) -> Dictionary:
	if not step_running(id): return {}
	var sp: Dictionary = _route_spec(id)
	var r: Dictionary = _route_state(id)[ROUTE_KEY]
	var index := int(r.index)
	var stop: Dictionary = sp.checkpoints[index]
	var player = main.me()
	var phase := "travel"
	var fraction := 0.0
	var instruction: String = "Stop %d/%d · %s" % [index + 1, sp.checkpoints.size(), stop.label]
	var progress: String = "%d of %d stops complete" % [index, sp.checkpoints.size()]
	if made_by_hand(id):
		return {"phase": "stop", "index": index, "total": sp.checkpoints.size(), "fraction": fraction, "instruction": stop.label, "progress": "%d of %d" % [index, sp.checkpoints.size()]}
	if player:
		if player.mode not in sp.allowed_modes:
			phase = "mode"
			instruction = "Stop %d/%d · %s" % [index + 1, sp.checkpoints.size(), BRIEFING.change_hint(sp.allowed_modes)]
			progress = "The route will wait for you"
		elif r.get("recovering", false):
			phase = "recovery"
			instruction = "Go back to %s. The route picks up there." % main.content._name(_route_origin(sp, r))
			progress = "Previous stops kept · Resume at the marker"
		else:
			instruction = "%s · %d s" % [stop.label, int(r.elapsed)]
			progress = "%d of %d" % [index, sp.checkpoints.size()]
	return {"phase": phase, "index": index, "total": sp.checkpoints.size(), "fraction": fraction, "instruction": instruction, "progress": progress}

func _process(dt: float):
	if not main or not main.get("content") or not main.get("lifestyle"): return
	if main.content._mission_resetting or (main.me() and main.me().knock_t > 0.0): return
	arena.sync(dt)
	if main.free_play(): return
	_sync_photo_subject()
	var id := _mission_id_for_help()
	_open_route(id)
	if id.is_empty() or not step_running(id): _last_route = ""; return
	var player = main.me()
	if not player: return
	if main.menus.title_ui != null or get_tree().paused or _scene_owns_guidance() or ControllerUI.blocks_gameplay() or player.parked or main.lifestyle.inside:
		return
	_tick_route(id, dt)

func _tick_route(id: String, dt: float):
	if not step_running(id) or dt <= 0.0: return
	var player = main.me()
	if not player: return
	var qs: Dictionary = _route_state(id)
	var r: Dictionary = qs[ROUTE_KEY]
	var sp: Dictionary = _route_spec(id)
	var key := "%s:%d" % [id, int(qs.step)]
	var here: Vector3 = player.global_position
	if made_by_hand(id):      # stops.gd says when a stop is done
		r.elapsed = float(r.elapsed) + minf(dt, .5)
		return
	if _last_route != key or not _last_position.is_finite():
		_last_route = key
		var saved: Array = r.get("last_position", [here.x, here.y, here.z])
		_last_position = Vector3(saved[0], saved[1], saved[2])
	var moved := Vector2(here.x - _last_position.x, here.z - _last_position.z).length()
	_last_position = here
	r.last_position = [here.x, here.y, here.z]
	r.speed = moved / dt
	if dt > 0.5: return # Do not turn an application stall into route time or travel.
	if moved > maxf(TRAVEL_JUMP_M, dt * 55.0):
		r.recovering = true
		r.distance = 0.0
		r.dwell = 0.0
		main.content.commit("Route paused after fast travel. Return to the previous stop to resume this leg.")
		return
	if player.mode not in sp.allowed_modes:
		r.dwell = 0.0   # what she covers this way does not count; only against the clock does the leg start over
		if moved > 0.1 and sp.activity == "timed_route": r.recovering = true; r.distance = 0.0
		return
	var origin := _place(_route_origin(sp, r))
	var stop: Dictionary = sp.checkpoints[int(r.index)]
	var dest := _place(stop.place)
	if not origin.is_finite() or not dest.is_finite(): return
	if r.get("recovering", false):
		if Vector2(here.x - origin.x, here.z - origin.z).length() < 9.0 and absf(here.y - origin.y) < 4.0:
			r.recovering = false
			main.content.commit("Leg resumed. Follow the next route marker.")
		return
	r.elapsed = float(r.elapsed) + dt
	if sp.activity == "timed_route" and float(r.elapsed) >= time_limit(sp):
		main.content._retry_missions([id], "Time's up")
		return
	r.distance = float(r.distance) + minf(moved, 30.0 * dt)
	var required := maxf(4.0, Vector2(origin.x - dest.x, origin.z - dest.z).length() * 0.45)
	var near: bool = Vector2(here.x - dest.x, here.z - dest.z).length() < float(stop.radius) and absf(here.y - dest.y) < 4.0
	if not near or float(r.distance) < required: return      # against the clock she rides straight through
	stops.through(id, int(qs.step), int(r.index))
	_stop_passed(id)

# What stops.gd and the gates report: this stop is done, on to the next one, or the step is over.
func stop_reached(id: String):
	if step_running(id): _stop_passed(id)

func made_by_hand(id: String) -> bool:
	return step_running(id) and _route_spec(id).activity == "route"

# A walk with small things to do needs no form to begin it: it is on as soon as the step before it is done.
func _open_route(id: String):
	if id.is_empty() or not main.content.data.quests.has(id) or not state().quests.has(id) or main.free_play(): return
	if main.content.step(id).get("activity", "") != "route": return
	if step_running(id):
		state().quests[id][ROUTE_KEY].recovering = false      # a save from before the stops were done by hand
		return
	_run_route(id)

func _run_route(id: String):
	var at: Vector3 = main.me().global_position if main.me() else Vector3.ZERO
	_route_state(id)[ROUTE_KEY] = {"step": int(_route_state(id).step), "index": 0, "distance": 0.0, "elapsed": 0.0, "dwell": 0.0, "recovering": false, "last_position": [at.x, at.y, at.z]}
	_last_route = "%s:%d" % [id, int(_route_state(id).step)]
	_last_position = at

func _stop_passed(id: String):
	var qs: Dictionary = _route_state(id)
	var r: Dictionary = qs[ROUTE_KEY]
	var sp: Dictionary = _route_spec(id)
	var stop: Dictionary = sp.checkpoints[int(r.index)]
	r.index = int(r.index) + 1
	r.distance = 0.0
	r.dwell = 0.0
	if int(r.index) >= sp.checkpoints.size():
		var record_key := "%s:%d" % [id, int(qs.step)]
		var records: Dictionary = state().get_or_add("world_mission_routes", {})
		if sp.activity == "timed_route":
			var result: Dictionary = preload("res://content/mission_time_trial.gd").result(tiered(sp), float(r.elapsed), records.get(record_key, {}))
			records[record_key] = result
			if not result.passed:
				qs.erase(ROUTE_KEY)
				_last_route = ""
				var practice: bool = trial_practice.get("id", "") == id
				if practice: trial_practice = {}
				main.content.commit("Practice route learned! Return to the start marker, then choose Practice on World Missions to retry for free." if practice else "Route learned! Return to the start marker and Use to retry. No money lost.")
				return
			stop = stop.duplicate()
			stop.note = "%s! %d seconds%s." % [result.medal, roundi(result.seconds), ", your best so far" if result.seconds <= result.best_seconds else ""]
		else: records[record_key] = {"seconds": snappedf(float(r.elapsed), 0.1), "stops": sp.checkpoints.size()}
		qs.erase(ROUTE_KEY)
		_last_route = ""
		if trial_practice.get("id", "") == id:
			trial_practice = {}
			main.content.commit("Practice complete · " + stop.note + " Story rewards stay unchanged.")
			_show_mission(id)
			return
		main.content.advance(id)
		main.msg = stop.note
	else:
		main.content._objective_jingle()
		main.content.commit(stop.note)  # the goal line counts the stops and names the next one

func _exit_tree():
	if arena: arena.clear()
	_cancel_session(false)
	_clear_photo_subject()
