extends Node
# Native side stories. Existing quest state owns advancement/rewards; this node
# supplies the board, optional practice, and purposeful service activities.
# All callbacks validate the exact quest step and panel that opened them.
const TRACKED := "tracked_world_mission"
const ROUTE_KEY := "world_route"
const WORK_KEY := "world_activity"
const ACTIVITIES := ["plan", "stencil", "echo", "route", "layout", "cleanup", "timed_route", "batting", "hop", "tricks", "build", "district"]  # b36 district: Build the District (district/)
const PRACTICE_ACTIVITIES := ["plan", "stencil", "echo", "layout", "timed_route", "batting", "hop", "tricks", "build"]
const BRIEFING = preload("res://content/mission_briefing.gd")
const DIFF = preload("res://content/difficulty.gd")  # b39 story difficulty
var main: Node
var session: Dictionary = {}
var session_panel: Control
var status_label: Label
var submit_button: Button
var activity_buttons: Array[Button] = []
var activity_progress: ProgressBar
var hint_label: Label
var need_label: Label
var undo_button: Button
var replay_button: Button
var score_button: Button
var speed_button: Button
var score_label: Label
var played_label: Label
var playback_serial := 0
var chime: AudioStreamPlayer
var _tones: Dictionary = {}
var _last_route := ""
var _last_position := Vector3.INF
var layout_game: RefCounted
var trial_practice: Dictionary = {}
var cleanup_game: RefCounted
var arena  # content/mission_arena.gd: in-world hop / tricks / build rounds
var batting_game: Node3D
var _observation: Node3D
var _observation_key := ""
var _observation_species := ""
var _observation_animal: Node3D

func _ready():
	cleanup_game = preload("res://content/mission_cleanup.gd").new(self)
	arena = preload("res://content/mission_arena.gd").new(self)
	name = "WorldMissions"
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
	if sp.get("activity", "") == "hop" and sp.has("course") and not sp.course.is_empty():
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
	if main.content.step(id).get("activity", "") == "cleanup": return q.title + "\n" + cleanup_game.status(id)
	var task: String = route_status(id).get("instruction", "") if step_running(id) else BRIEFING.instruction(main, id)
	return "%s · %d/%d\n%s" % [q.title, int(qs.step) + 1, q.steps.size(), task]

func guidance_progress() -> Dictionary:
	if _scene_owns_guidance() or (arena != null and arena.active()): return {"visible": false}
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
		main.lifestyle.show_panel("Help · " + round_label, BRIEFING.activity_goal(arena.run.spec) + "\n" + arena.run.spec.get("brief", "") + "\n\nLeaving the area also ends the round. Retries are free.")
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
	if step_running(id): detail = route_status(id).instruction + "\n\n" + BRIEFING.activity_goal(tiered(_route_spec(id))) + "\n\nFollow each stop in order. Releasing movement lets the hold bar fill; it resets if you leave the marker or move too quickly. A ride change or fast travel may send you back to the previous stop."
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
		if step_running(id):
			var r: Dictionary = qs[ROUTE_KEY]
			var stop_id: String = _route_origin(sp, r) if r.get("recovering", false) else sp.checkpoints[int(r.index)].place
			at = _place(stop_id)
			label = "Resume this leg here" if r.get("recovering", false) else sp.checkpoints[int(r.index)].label
		elif sp.get("activity", "") == "cleanup":
			at = cleanup_game.target(id)
			label = "Bag the next litter piece"
			near_action = "Pick up litter"
		elif sp.type == "talk_to": at = _npc_position(sp.npc)
		elif sp.type == "deliver": at = _place(main.content.deliver_target(id))  # b39: pickup, waypoints, drop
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
		life.show_panel("World Missions", "These character stories use a Story save. Return to the title screen and choose a Story slot to meet Greenville's neighbors and open their projects.")
		_button("Visit district workshops · Free Play", _show_districts)
		_focus()
		return
	var finished := 0
	for q in missions():
		if completed(q.id): finished += 1
	life.show_panel("World Missions", "%d of %d neighborhood stories complete. Choose a story to meet its character, follow its route, or revisit an earned keepsake. Progress saves between visits." % [finished, missions().size()])
	if not main.content.story_complete(): _label("World Missions are Rabbit Bucks gigs: they open after your first pizza shift with Main St Mike, and you can start one whenever you're not in the middle of a story chapter. The story always comes first.")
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
			if q.steps[i].get("activity", "") in PRACTICE_ACTIVITIES:
				_button("Practice · " + q.steps[i].label, _open_activity.bind(id, i, true))
		_label("Practice never awards extra currency, items or friendship.")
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
	main.lifestyle.show_panel("District clubs", "Projects open new workshop challenges around Greenville. The streets stay open; these passes invite you into the neighbors' activities. Practice is free and does not repeat story rewards.")
	for q in main.content.data.quests.values():
		if not q.has("district_practice"): continue
		var district: Dictionary = q.district_practice
		var earned: bool = district_allowed(q.id)
		_label(("✓ " if earned else "○ ") + district.name, Color("efc77d"))
		_label(district.description if earned else "Opens after " + q.title)
		if earned:
			_label("Location: " + main.content._name(district.place))
			for i in district.activities.size(): _button("Visit · " + district.activities[i].label, func(): main.visit_world_activity.rpc_id(1, q.id, i))
	_button("Back to World Missions", open_board)
	_focus()

func district_allowed(id: String, save: Dictionary = {}) -> bool:
	var q: Dictionary = _quest_data(id)
	if not q.has("district_practice"): return false
	var s: Dictionary = state() if save.is_empty() else save
	return s.get("free_play", false) or q.district_practice.access in s.get("owned", [])

func district_destination(id: String, index: int) -> Vector3:
	var q: Dictionary = _quest_data(id)
	if not q.has("district_practice") or index < 0 or index >= q.district_practice.activities.size(): return Vector3.INF
	return _place(q.district_practice.place)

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
	if sp.get("activity", "") not in ACTIVITIES: return false
	if sp.activity == "district":  # b36: Knox's final chapter, Build the District (district/district.gd)
		return district_use(id, sp)
	if main.free_play():
		main.msg = "World Missions use a Story save. Choose a Story slot from the title screen."
		return true
	var player = main.me()
	var at := _place(sp.place)
	if not player or not at.is_finite() or Vector2(player.position.x - at.x, player.position.z - at.z).length() > 10.0 or absf(player.position.y - at.y) > 5.0:
		main.msg = "Go to the mission marker to begin this activity."
		return true
	var allowed: Array = sp.get("allowed_modes", [sp.get("mode", "walk")])
	if not arena.is_kind(sp.activity) and player.mode not in allowed:
		main.msg = "This task needs " + BRIEFING.mode_names(allowed) + ". " + BRIEFING.action("cycle_mode") + " to change."
		return true
	track(id, false)
	if sp.activity == "cleanup":
		cleanup_game.use(id)
		return true
	_open_activity(id, int(state().quests[id].step))
	return true

# b36 DISTRICT: a "district" step runs some stages of Build the District ("stages": [first, ..., last]). The crew's
# scene for the step ("scene", a cutscenes.json id, once) plays first, with optional quiet music ("ambience": Steve's
# background song at the groundbreaking; nobody performs). The step advances when its last stage is finished; a save
# whose district is already past it (or built) advances at once. Every action inside the mode is saved as it happens.
func district_use(id: String, sp: Dictionary) -> bool:
	var d = get_tree().get_first_node_in_group("district")
	if d == null:
		main.msg = "The district site isn't ready yet."
		return true
	var stages: Array = sp.get("stages", [])
	if stages.is_empty(): return false
	var last := str(stages[-1])
	if d.is_built() or d.stage_done(last):
		main.content.advance(id)
		return true
	var index := int(state().quests[id].step)
	var start := func():
		if not state().quests.has(id) or int(state().quests[id].step) != index: return
		d.start_build({"from_stage": str(stages[0]), "until_stage": last, "story": true, "on_stage": func(done_id: String):
			if done_id == last and state().quests.has(id) and int(state().quests[id].step) == index: main.content.advance(id)})
	var scene := str(sp.get("scene", ""))
	var cs = main.get("cutscenes")
	if scene != "" and cs and cs.scenes.has(scene) and not cs.seen(scene) and not cs.active():
		var amb := str(sp.get("ambience", ""))
		# b37: AUDIO's one-track arbiter (calm_morning, never Steve's song under the crew scene); the district's own
		# ambience player is only the fallback while that API is absent.
		var mus = _music()
		if amb != "" and mus != null: mus.play(amb.get_file().get_basename(), {"priority": 50, "fade": 2.5})
		elif amb != "" and d.has_method("play_ambience"): d.play_ambience(amb, float(sp.get("ambience_db", -15.0)))
		if d.has_method("stage_scene_rider"): d.stage_scene_rider()  # b38: the rider at the open site gate, no fence between the crew and the rider
		cs.play(scene, func():
			if mus != null and mus.has_method("stop_story"): mus.stop_story(2.0)
			elif d.has_method("stop_ambience"): d.stop_ambience()
			start.call())
	else:
		start.call()
	track(id, false)
	return true

func _music():
	var a = get_node_or_null("/root/Audio")
	var m = a.get("music") if a else null
	return m if m != null and m.has_method("play") and m.has_method("stop_story") else null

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
	main.lifestyle.show_panel(("Practice · " if practice else "") + sp.label, BRIEFING.activity_goal(tiered(sp)) + "\n" + BRIEFING.panel_controls())
	session_panel = main.lifestyle.panel
	session_panel.tree_exiting.connect(_panel_exiting.bind(session_panel))
	if sp.activity != "route": session_panel.close.text = "Close practice" if practice else "Save & close"
	match sp.activity:
		"plan": _build_plan()
		"stencil": _build_stencil()
		"echo": _build_echo()
		"layout":
			layout_game = preload("res://content/mission_layout.gd").new(self)
			layout_game.build()
		"batting":
			batting_game = preload("res://content/mission_batting.gd").new(self)
			batting_game.build()
		"hop", "tricks", "build":
			_label(sp.get("brief", ""))
			_label(BRIEFING.arena_controls(sp))
			if practice: _label("Practice never repeats story rewards.")
			_button(sp.get("begin", "Start"), _start_arena)
		"route", "timed_route":
			_label(sp.get("brief", ""))
			_label("Follow the %d checkpoints in order. Finish within %d seconds for Bronze; Silver and Gold are optional. Retries cost nothing. The timer pauses in menus." % [sp.checkpoints.size(), int(time_limit(sp))] if sp.activity == "timed_route" and is_finite(time_limit(sp)) else "Release movement inside each marker until the hold bar fills. The next stop appears automatically. Easy has no time limit; Medium and Hard have a mission timer.")
			for i in sp.checkpoints.size(): _label("%d. %s · hold %.1f s" % [i + 1, sp.checkpoints[i].label, sp.checkpoints[i].hold_seconds])
			_button("Begin the route", _start_route)
	if is_instance_valid(submit_button): _pin_submit()
	_focus()

func _panel_exiting(old_panel: Control):
	if session_panel == old_panel: _cancel_session()

func _cancel_session(persist := true):
	if batting_game:
		batting_game.cancel()
		batting_game = null
	if persist and not session.is_empty() and session.get("dirty", false) and _work_valid():
		_store_work()
		main.content.commit("")
	playback_serial += 1
	session = {}
	session_panel = null
	activity_buttons.clear()
	status_label = null
	submit_button = null
	activity_progress = null
	hint_label = null
	need_label = null
	undo_button = null
	replay_button = null
	score_button = null
	speed_button = null
	score_label = null
	played_label = null
	layout_game = null
	if is_instance_valid(chime): chime.stop()

func _session_valid() -> bool:
	if session.is_empty() or not is_instance_valid(session_panel) or session_panel != main.lifestyle.panel: return false
	if session.practice: return district_allowed(session.quest) if session.get("bonus", false) else completed(session.quest)
	return state().quests.has(session.quest) and int(state().quests[session.quest].step) == int(session.step)

func _work_valid() -> bool:
	return not session.is_empty() and not session.practice and is_instance_valid(main) and is_instance_valid(main.content) and state().quests.has(session.quest) and int(state().quests[session.quest].step) == int(session.step)

func _store_work():
	# Update the live save dictionary after each meaningful move. Close commits it
	# once; normal autosave also includes it without a disk write for every press.
	if not _work_valid() or session.spec.activity not in ["plan", "stencil", "echo", "layout"]: return
	var saved := {"version": 1, "step": int(session.step), "type": session.spec.activity}
	var fields: Array = {"plan": ["selected"], "stencil": ["cells", "moves", "history"], "echo": ["round", "input", "written", "slow", "phase"], "layout": ["layout_positions", "layout_history"]}[session.spec.activity]
	for key in fields:
		if session.has(key): saved[key] = session[key].duplicate(true) if session[key] is Array or session[key] is Dictionary else session[key]
	state().quests[session.quest][WORK_KEY] = saved
	session.dirty = true

func _pin_submit():
	# Keep the goal state and completion action visible while supplies or the
	# puzzle scroll. The shared panel retains its standard controller Close.
	var outer: VBoxContainer = session_panel.get_child(0)
	var footer := BoxContainer.new()
	footer.name = "ActivityActions"
	footer.add_theme_constant_override("separation", 8)
	outer.add_child(footer)
	submit_button.reparent(footer)
	session_panel.close.reparent(footer)
	submit_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	submit_button.size_flags_stretch_ratio = 2.0
	session_panel.close.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	session_panel.resized.connect(_layout_activity_footer.bind(footer))
	_layout_activity_footer(footer)

func _layout_activity_footer(footer: BoxContainer):
	if not is_instance_valid(footer): return
	var view := get_viewport().get_visible_rect().size
	footer.vertical = view.y > view.x

func _activity_header():
	status_label = Label.new()
	status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	status_label.modulate = Color("efc77d")
	var outer: VBoxContainer = session_panel.get_child(0)
	outer.add_child(status_label)
	outer.move_child(status_label, 1)
	activity_progress = ProgressBar.new()
	activity_progress.show_percentage = false
	activity_progress.custom_minimum_size.y = 9.0 * _dp()
	activity_progress.mouse_filter = Control.MOUSE_FILTER_IGNORE
	outer.add_child(activity_progress)
	outer.move_child(activity_progress, 2)

static func _integer_array(values, upper: int) -> Array:
	var out: Array = []
	if values is Array:
		for value in values:
			if (value is int or value is float) and int(value) >= 0 and int(value) < upper: out.append(int(value))
	return out

static func plan_totals(sp: Dictionary, selection: Array) -> Dictionary:
	var out := {"cost": 0, "needs": {}}
	var unique := {}
	for value in selection:
		var i := int(value)
		if i < 0 or i >= sp.items.size() or unique.has(i): continue
		unique[i] = true
		out.cost += int(sp.items[i].cost)
		for key in sp.items[i].provides: out.needs[key] = int(out.needs.get(key, 0)) + int(sp.items[i].provides[key])
	return out

static func plan_valid(sp: Dictionary, selection: Array) -> bool:
	var totals := plan_totals(sp, selection)
	if int(totals.cost) > int(sp.capacity): return false
	for need in sp.needs:
		if int(totals.needs.get(need, 0)) < int(sp.needs[need]): return false
	return true

static func plan_next_change(sp: Dictionary, selection: Array) -> Dictionary:
	if plan_valid(sp, selection): return {}
	var best: Array = []
	var best_distance := 1000000
	var best_cost := 1000000
	for mask in 1 << sp.items.size():
		var candidate: Array = []
		var edits := 0
		for i in sp.items.size():
			if mask & (1 << i): candidate.append(i)
			if (i in selection) != bool(mask & (1 << i)): edits += 1
		if not plan_valid(sp, candidate): continue
		var cost := int(plan_totals(sp, candidate).cost)
		if edits < best_distance or (edits == best_distance and cost < best_cost):
			best = candidate
			best_distance = edits
			best_cost = cost
	if best_distance == 1000000: return {}
	# Clear an unnecessary item before suggesting an addition; this also makes
	# an over-capacity hint useful immediately, without solving the plan for you.
	for i in selection:
		if i not in best: return {"index": int(i), "add": false}
	for i in best:
		if i not in selection: return {"index": int(i), "add": true}
	return {}

func _build_plan():
	_activity_header()
	var sp: Dictionary = session.spec
	session.selected = []
	for i in _integer_array(session.saved.get("selected", []), sp.items.size()):
		if i not in session.selected: session.selected.append(i)
	session.hint_index = -1
	need_label = _label("")
	for i in sp.items.size(): activity_buttons.append(_button("", _toggle_supply.bind(i)))
	_button("Suggest one useful change", _hint_plan)
	hint_label = _label("Choose an item to add it; choose it again to remove it. Several combinations may work.", Color("b7c9bd"))
	submit_button = _button("Use this plan", _submit_plan)
	_update_plan()

func _toggle_supply(index: int):
	if not _session_valid(): return
	if index in session.selected: session.selected.erase(index)
	else: session.selected.append(index)
	session.hint_index = -1
	hint_label.text = "Your plan is ready to submit." if plan_valid(session.spec, session.selected) else "Watch the needs and the space budget as you change the load."
	_update_plan()
	_store_work()

func _update_plan():
	var sp: Dictionary = session.spec
	var totals := plan_totals(sp, session.selected)
	var needs: Array[String] = []
	var missing: Array[String] = []
	var met := 0
	for need in sp.needs:
		var have := int(totals.needs.get(need, 0))
		var want := int(sp.needs[need])
		if have >= want: met += 1
		else: missing.append("%s %d" % [need, want - have])
		needs.append("%s %s · %d/%d" % ["✓" if have >= want else "○", need, have, want])
	need_label.text = "\n".join(needs)
	var over := int(totals.cost) - int(sp.capacity)
	status_label.text = "%d/%d spaces · %d/%d needs met\n" % [totals.cost, sp.capacity, met, sp.needs.size()]
	status_label.text += "Over capacity by %d. Remove or swap a supply." % over if over > 0 else ("Ready · Submit your plan below." if missing.is_empty() else "Still needed: " + ", ".join(missing))
	activity_progress.max_value = sp.needs.size()
	activity_progress.value = met
	for i in activity_buttons.size():
		var item: Dictionary = sp.items[i]
		var gives: Array[String] = []
		for need in item.provides: gives.append("%s +%d" % [need, item.provides[need]])
		activity_buttons[i].text = "%s %s · %d spaces\n%s" % ["✓" if i in session.selected else "+", item.name, item.cost, ", ".join(gives)]
		activity_buttons[i].modulate = Color("efc77d") if i == int(session.hint_index) else Color("bbddc4") if i in session.selected else Color.WHITE
	submit_button.disabled = not plan_valid(sp, session.selected)

func _hint_plan():
	if not _session_valid(): return
	var change := plan_next_change(session.spec, session.selected)
	if change.is_empty(): hint_label.text = "Every need is met and the plan fits. Submit when you're ready."; return
	session.hint_index = change.index
	var item: Dictionary = session.spec.items[int(change.index)]
	var benefits: Array[String] = []
	for need in item.provides: benefits.append("%s +%d" % [need, item.provides[need]])
	hint_label.text = ("Try adding %s: %s for %d spaces." % [item.name, ", ".join(benefits), item.cost]) if change.add else ("Try removing %s to free %d spaces for the remaining needs." % [item.name, item.cost])
	_update_plan()

func _submit_plan():
	if _session_valid() and plan_valid(session.spec, session.selected): _finish_activity("All needs met within the available space.")

static func stencil_press(cells: Array, index: int) -> Array:
	var out := cells.duplicate()
	if index < 0 or index >= 9 or cells.size() != 9: return out
	var x := index % 3
	var y := int(index / 3)
	for other in 9:
		if absi(other % 3 - x) + absi(int(other / 3) - y) <= 1: out[other] = 1 - int(out[other])
	return out

static func stencil_matches(cells: Array, target: Array) -> bool:
	if cells.size() != 9 or target.size() != 9: return false
	# JSON represents numbers as floats; Godot Array equality distinguishes their
	# types even when individual numeric values compare equal.
	for i in 9:
		if int(cells[i]) != int(target[i]): return false
	return true

static func stencil_solution(cells: Array, target: Array) -> Array:
	# Nine switches: exhaustive search is at most 512 tiny states, independent of
	# UI timing and guaranteed to find a hint for every authored scramble.
	var best: Array = []
	var found := false
	for mask in 512:
		var candidate := cells.duplicate()
		var moves: Array = []
		for i in 9:
			if mask & (1 << i): candidate = stencil_press(candidate, i); moves.append(i)
		if stencil_matches(candidate, target) and (not found or moves.size() < best.size()): best = moves; found = true
	return best

func _build_stencil():
	var sp: Dictionary = session.spec
	session.cells = _integer_array(session.saved.get("cells", []), 2)
	if session.cells.size() != 9: session.cells = _stencil_start(sp)
	session.moves = maxi(0, int(session.saved.get("moves", 0)))
	session.history = []
	for row in session.saved.get("history", []):
		var cells := _integer_array(row, 2)
		if cells.size() == 9: session.history.append(cells)
	while session.history.size() > 64: session.history.pop_front()
	session.hint_index = -1
	_activity_header()
	_label("Each pad shows its current ink and its goal. A press flips that pad and the neighbors directly above, below, left and right.")
	var grid := GridContainer.new()
	grid.columns = 3
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	main.lifestyle.column.add_child(grid)
	for i in 9:
		var b := Button.new()
		b.custom_minimum_size = Vector2(76, 76) * _dp()
		b.add_theme_font_size_override("font_size", int(17 * _dp()))
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.pressed.connect(_press_stencil.bind(i))
		grid.add_child(b)
		activity_buttons.append(b)
	undo_button = _button("Undo last press", _undo_stencil)
	_button("Show a useful next press", _hint_stencil)
	_button("Reset this proof", _reset_stencil)
	hint_label = _label("✓ means a pad matches. Changing one pad can change its neighbors too.", Color("b7c9bd"))
	submit_button = _button("Pull the finished print", _submit_stencil)
	_update_stencil()

static func _stencil_start(sp: Dictionary) -> Array:
	var cells: Array = sp.target.duplicate()
	for index in sp.scramble: cells = stencil_press(cells, int(index))
	return cells

func _dp() -> float:
	return preload("res://ui/touch_scroll.gd").dp(get_viewport()) if preload("res://ui/touch_controls.gd").wanted() else 1.0

func _press_stencil(index: int):
	if not _session_valid() or index < 0 or index >= 9: return
	session.history.append(session.cells.duplicate())
	if session.history.size() > 64: session.history.pop_front()
	session.cells = stencil_press(session.cells, index)
	session.moves += 1
	session.hint_index = -1
	hint_label.text = "Pad %d and its direct neighbors flipped. Undo is available." % (index + 1)
	_update_stencil()
	_store_work()

func _undo_stencil():
	if not _session_valid() or session.history.is_empty(): return
	session.cells = session.history.pop_back()
	session.moves = maxi(0, int(session.moves) - 1)
	session.hint_index = -1
	hint_label.text = "Last press undone. Try a different pad."
	_update_stencil()
	_store_work()

func _reset_stencil():
	if not _session_valid(): return
	session.cells = _stencil_start(session.spec)
	session.moves = 0
	session.history = []
	session.hint_index = -1
	hint_label.text = "Proof reset. Match each pad to the goal printed below it."
	_update_stencil()
	_store_work()

func _update_stencil():
	var matched := 0
	for i in activity_buttons.size():
		var matches: bool = int(session.cells[i]) == int(session.spec.target[i])
		if matches: matched += 1
		activity_buttons[i].text = "%d · %s\n%s %s" % [i + 1, "Ink" if int(session.cells[i]) else "Paper", "✓" if matches else "Goal:", "Ink" if int(session.spec.target[i]) else "Paper"]
		activity_buttons[i].modulate = Color("efc77d") if i == int(session.hint_index) else Color("bbddc4") if matches else Color.WHITE
	status_label.text = "%d/9 pads match · %d presses\n%s" % [matched, session.moves, "Ready · Pull the finished print below." if matched == 9 else "Match each pad's Ink or Paper goal."]
	activity_progress.max_value = 9
	activity_progress.value = matched
	undo_button.disabled = session.history.is_empty()
	submit_button.disabled = matched != 9

func _hint_stencil():
	if not _session_valid(): return
	var moves := stencil_solution(session.cells, session.spec.target)
	session.hint_index = -1 if moves.is_empty() else int(moves[0])
	hint_label.text = "The proof already matches. Pull your print below." if moves.is_empty() else "Try pad %d next. This begins a solution with %d more presses; some matching pads may flip along the way." % [int(moves[0]) + 1, moves.size()]
	_update_stencil()

func _submit_stencil():
	if _session_valid() and stencil_matches(session.cells, session.spec.target): _finish_activity("A clean proof in %d presses." % session.moves)

func _build_echo():
	session.round = clampi(int(session.saved.get("round", 0)), 0, session.spec.rounds.size())
	session.input = _integer_array(session.saved.get("input", []), session.spec.notes.size())
	session.playing = false
	session.written = bool(session.saved.get("written", false))
	session.slow = bool(session.saved.get("slow", false))
	session.phase = "listen"
	if int(session.round) == session.spec.rounds.size(): session.phase = "complete"; session.input = []
	elif session.saved.get("phase", "") == "input":
		var phrase: Array = session.spec.rounds[int(session.round)]
		var valid_prefix: bool = session.input.size() < phrase.size()
		for i in mini(session.input.size(), phrase.size()):
			if int(session.input[i]) != int(phrase[i]): valid_prefix = false
		if valid_prefix: session.phase = "input"
		else: session.input = []
	else: session.input = []
	_activity_header()
	_label("1. Listen and watch the lit note names.\n2. Echo the notes in order at your own pace.\n3. Save after all three phrases.")
	replay_button = _button("Listen to the phrase", _play_echo)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	main.lifestyle.column.add_child(row)
	for i in session.spec.notes.size():
		var b := Button.new()
		b.text = session.spec.notes[i].replace(" · ", "\n")
		b.custom_minimum_size = Vector2(76, 74) * _dp()
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.add_theme_font_size_override("font_size", int(18 * _dp()))
		b.pressed.connect(_echo_input.bind(i))
		row.add_child(b)
		activity_buttons.append(b)
	played_label = _label("")
	score_button = _button("Show the written score", _toggle_score)
	score_label = _label("", Color("efc77d"))
	speed_button = _button("Listening speed: Normal", _toggle_echo_speed)
	submit_button = _button("Save the finished melody", _submit_echo)
	_update_echo()

func _echo_caption(prefix: String) -> String:
	var count: int = session.spec.rounds.size()
	if int(session.round) >= count: return "All %d phrases complete. Save the melody when you're ready." % count
	return "Phrase %d/%d · %s" % [int(session.round) + 1, count, prefix]

func _update_echo(feedback := ""):
	var done: bool = int(session.round) >= session.spec.rounds.size()
	var phrase: Array = [] if done else session.spec.rounds[int(session.round)]
	var listening: bool = session.playing
	var input_allowed: bool = session.phase == "input" and not listening and not done
	var phase_text := "Listen first, then echo %d notes." % phrase.size()
	if done: phase_text = "Save the melody below."
	elif session.phase == "input": phase_text = "Your turn · Note %d/%d. No time limit." % [session.input.size() + 1, phrase.size()]
	elif listening: phase_text = "Watch the lit notes."
	status_label.text = _echo_caption(feedback if not feedback.is_empty() else phase_text)
	activity_progress.max_value = session.spec.rounds.size()
	activity_progress.value = float(session.round) + (float(session.input.size()) / phrase.size() if not phrase.is_empty() else 0.0)
	for b in activity_buttons:
		b.disabled = not input_allowed
		b.modulate = Color.WHITE
	replay_button.text = "All phrases remembered" if done else "Listening…" if listening else ("Listen again · Phrase %d" if input_allowed else "Listen · Phrase %d") % (int(session.round) + 1)
	replay_button.disabled = listening or done
	score_button.text = "Hide written score" if session.written else "Show written score"
	score_button.disabled = done
	speed_button.text = "Listening speed: " + ("Slower" if session.slow else "Normal")
	speed_button.disabled = listening or done
	var played: Array[String] = []
	for note in session.input: played.append(_note_name(int(note)))
	for i in maxi(0, phrase.size() - played.size()): played.append("—")
	played_label.text = "Your notes: " + " → ".join(played) if not done else "Every phrase is complete."
	var written: Array[String] = []
	for note in phrase: written.append(_note_name(int(note)))
	score_label.text = "Score: " + " → ".join(written)
	score_label.visible = session.written and not done
	submit_button.disabled = not done

func _note_name(note: int) -> String:
	return str(session.spec.notes[note]).get_slice(" · ", 1)

func _toggle_score():
	if not _session_valid(): return
	session.written = not session.written
	# During playback, leave the currently highlighted note and Watch caption
	# intact while allowing the written accessibility aid to appear immediately.
	var caption := status_label.text
	var colors: Array = []
	for b in activity_buttons: colors.append(b.modulate)
	_update_echo()
	if session.playing:
		status_label.text = caption
		for i in activity_buttons.size(): activity_buttons[i].modulate = colors[i]
	_store_work()

func _toggle_echo_speed():
	if not _session_valid() or session.playing: return
	session.slow = not session.slow
	_update_echo()
	_store_work()

func _play_echo():
	if not _session_valid() or session.playing or int(session.round) >= session.spec.rounds.size(): return
	playback_serial += 1
	var serial := playback_serial
	session.playing = true
	session.phase = "listen"
	session.input = []
	_update_echo()
	_store_work()
	var phrase: Array = session.spec.rounds[int(session.round)]
	var duration := 0.95 if session.slow else 0.55
	for i in phrase.size():
		if not _session_valid() or serial != playback_serial: return
		var note := int(phrase[i])
		status_label.text = _echo_caption("WATCH · %s · %d/%d" % [session.spec.notes[note], i + 1, phrase.size()])
		activity_buttons[note].modulate = Color("efb94f")
		_play_tone(float(session.spec.frequencies[note]))
		await get_tree().create_timer(duration).timeout
		if not _session_valid() or serial != playback_serial: return
		activity_buttons[note].modulate = Color.WHITE
		await get_tree().create_timer(0.18).timeout
	if not _session_valid() or serial != playback_serial: return
	session.playing = false
	session.phase = "input"
	_update_echo()
	_store_work()
	if ControllerUI.pad_active: activity_buttons[0].grab_focus()

func _echo_input(note: int):
	if not _session_valid() or session.playing or session.phase != "input" or int(session.round) >= session.spec.rounds.size(): return
	var phrase: Array = session.spec.rounds[int(session.round)]
	if note < 0 or note >= session.spec.notes.size(): return
	_play_tone(float(session.spec.frequencies[note]))
	if note != int(phrase[session.input.size()]):
		session.input = []
		_update_echo("Try this phrase again. Replay or show its score for help.")
		_store_work()
		return
	session.input.append(note)
	if session.input.size() < phrase.size():
		_update_echo()
		_store_work()
		return
	session.round += 1
	session.input = []
	session.phase = "complete" if int(session.round) >= session.spec.rounds.size() else "listen"
	_update_echo("Phrase remembered! Listen to the next phrase when ready.")
	_store_work()
	if ControllerUI.pad_active: (submit_button if session.phase == "complete" else replay_button).grab_focus()

func _submit_echo():
	if _session_valid() and int(session.round) == session.spec.rounds.size(): _finish_activity("Three chime phrases remembered. The postcard has its melody.")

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
		main.lifestyle.show_panel("Practice complete", message + "\nYour story rewards stay unchanged.")
		_button("Back to district club" if bonus else "Back to mission", _show_districts if bonus or not main.content.data.quests[id].get("world_mission", false) else _show_mission.bind(id))
		_focus()
		return
	# A double click or stale UI callback cannot advance the following objective.
	if state().quests.has(id) and int(state().quests[id].step) == index:
		main.content.advance(id)
		main.msg = message + " Next: " + BRIEFING.instruction(main, id) if state().quests.has(id) else message + " " + main.msg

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
	if not step_running(id):
		var at: Vector3 = main.me().global_position
		_route_state(id)[ROUTE_KEY] = {"step": index, "index": 0, "distance": 0.0, "elapsed": 0.0, "dwell": 0.0, "recovering": false, "last_position": [at.x, at.y, at.z]}
	_cancel_session()
	main.lifestyle.close_panel()
	_last_route = id + ":" + str(index)
	_last_position = main.me().global_position
	main.content.commit("Route started. Follow the marker and stop gently at each handoff.")

func _start_arena():
	if not _session_valid(): return
	var id: String = session.quest
	var index := int(session.step)
	var practice: bool = session.practice
	var bonus: bool = session.get("bonus", false)
	var sp: Dictionary = session.spec
	var player = main.me()
	var at := _place(sp.place)
	if not player or not at.is_finite() or Vector2(player.global_position.x - at.x, player.global_position.z - at.z).length() > 25.0:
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

func arena_use(p: Node) -> bool:
	return arena != null and arena.use(p)

func arena_prompt() -> String:
	return arena.prompt() if arena else ""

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
	var dest := _place(stop.place)
	var origin := _place(_route_origin(sp, r))
	var hold := maxf(0.1, float(stop.hold_seconds))
	var phase := "travel"
	var fraction := 0.0
	var instruction: String = "Stop %d/%d · %s. Follow the marker %s." % [index + 1, sp.checkpoints.size(), stop.label, BRIEFING.mode_names(sp.allowed_modes)]
	var progress: String = "%d of %d stops complete" % [index, sp.checkpoints.size()]
	if player:
		var here: Vector3 = player.global_position
		var distance := Vector2(here.x - dest.x, here.z - dest.z).length()
		if player.mode not in sp.allowed_modes:
			phase = "mode"
			instruction = "Stop %d/%d · This route needs %s. %s to change." % [index + 1, sp.checkpoints.size(), BRIEFING.mode_names(sp.allowed_modes), BRIEFING.action("cycle_mode")]
			progress = "Waiting for the required travel mode"
		elif r.get("recovering", false):
			phase = "recovery"
			instruction = "Return to %s to resume this leg %s." % [main.content._name(_route_origin(sp, r)), BRIEFING.mode_names(sp.allowed_modes)]
			progress = "Previous stops kept · Resume at the marker"
		elif distance < float(stop.radius) and absf(here.y - dest.y) < 4.0:
			var needed := maxf(4.0, Vector2(origin.x - dest.x, origin.z - dest.z).length() * 0.45)
			if float(r.distance) < needed:
				phase = "approach"
				instruction = "Stop %d/%d · Complete this leg by traveling %s more %s." % [index + 1, sp.checkpoints.size(), preload("res://ui/units.gd").distance(needed - float(r.distance)), BRIEFING.mode_names(sp.allowed_modes)]
				progress = "Travel through the park, then return to this marker"
			elif float(r.get("speed", 0.0)) >= 2.0:
				phase = "slow"
				instruction = "Stop %d/%d · %s. Release movement and slow to a stop." % [index + 1, sp.checkpoints.size(), stop.label]
				progress = "Slow down · The hold starts below walking pace"
			else:
				phase = "hold"
				fraction = clampf(float(r.dwell) / hold, 0.0, 1.0)
				instruction = "Stop %d/%d · %s. Stay inside the marker until the bar fills." % [index + 1, sp.checkpoints.size(), stop.label]
				progress = "Hold still · %.1f / %.1f s" % [minf(float(r.dwell), hold), hold]
		else:
			progress = "Stop %d/%d · %s away · Then hold %.1f s" % [index + 1, sp.checkpoints.size(), preload("res://ui/units.gd").distance(distance), hold]
	if sp.activity == "timed_route" and is_finite(time_limit(sp)):
		instruction += " · %.1f / %d s" % [float(r.elapsed), int(time_limit(sp))]
		progress += " · Timer %.1f s" % float(r.elapsed)
	return {"phase": phase, "index": index, "total": sp.checkpoints.size(), "fraction": fraction, "instruction": instruction, "progress": progress}

func _process(dt: float):
	if not main or not main.get("content") or not main.get("lifestyle"): return
	if main.content._mission_resetting or (main.me() and main.me().knock_t > 0.0): return
	arena.sync(dt)
	if main.free_play(): return
	cleanup_game.sync(dt)
	_sync_photo_subject()
	var id := _mission_id_for_help()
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
	if _last_route != key or not _last_position.is_finite():
		_last_route = key
		var saved: Array = r.get("last_position", [here.x, here.y, here.z])
		_last_position = Vector3(saved[0], saved[1], saved[2])
	var moved := Vector2(here.x - _last_position.x, here.z - _last_position.z).length()
	_last_position = here
	r.last_position = [here.x, here.y, here.z]
	r.speed = moved / dt
	if dt > 0.5: return # Do not turn an application stall into route time or travel.
	if moved > maxf(20.0, dt * 55.0):
		r.recovering = true
		r.distance = 0.0
		r.dwell = 0.0
		main.content.commit("Route paused after fast travel. Return to the previous stop to resume this leg.")
		return
	if player.mode not in sp.allowed_modes:
		r.dwell = 0.0
		if moved > 0.1: r.recovering = true; r.distance = 0.0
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
	var slow: bool = moved / dt < 2.0
	if not near or not slow or float(r.distance) < required:
		r.dwell = 0.0
		return
	r.dwell = float(r.dwell) + dt
	if float(r.dwell) < float(stop.hold_seconds): return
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
			stop.note = "%s · %.1f s · Personal best %.1f s." % [result.medal, result.seconds, result.best_seconds]
		else: records[record_key] = {"seconds": snappedf(float(r.elapsed), 0.1), "stops": sp.checkpoints.size()}
		qs.erase(ROUTE_KEY)
		_last_route = ""
		if trial_practice.get("id", "") == id:
			trial_practice = {}
			main.content.commit("Practice complete · " + stop.note + " Story rewards stay unchanged.")
			_show_mission(id)
			return
		main.content.advance(id)
		main.msg = stop.note + " " + main.msg
	else:
		main.content._objective_jingle()
		main.content.commit("Stop %d/%d complete. %s Next: %s." % [r.index, sp.checkpoints.size(), stop.note, sp.checkpoints[int(r.index)].label])

func _exit_tree():
	if cleanup_game: cleanup_game.clear()
	if arena: arena.clear()
	_cancel_session(false)
	_clear_photo_subject()
