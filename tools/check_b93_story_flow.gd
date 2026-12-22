extends SceneTree
# b93 Story flow (Bennett: "After each story mission: remove the 'try out the new ride' option and instead make the
# player go to Reedy Rides by default. And the tutorial at the start needs to teach the player how to switch vehicles").
#   tools/run_check.sh --timeout=400 check_b93_story_flow               keyboard + gamepad, the whole chain
#   tools/run_check.sh --timeout=400 check_b93_story_flow -- --touch     the touch Wheels button (Mike's shift only)
#   python3 tools/render_b93_cup_ui.py check_b93_story_flow.gd build/b93/story-flow   1280x800 stills (software X11)
# (a) Mike's shift from a fresh save and from a rider arriving on wheels: on foot at the start, the pickup on foot, the
#     switch card with the device's glyph (kb Tab / pad Y / touch Wheels), the delivery held until player 1 is on the
#     bike through the real input path (Input events -> player._mode_input), a wrong ride nudged, menus hide and re-show
#     the card, then the delivery and Mike's return complete.
# (b) Every story chapter in order: no "take my new ride" choice on the real reward panel, Reedy Rides is the focused
#     default and the guidance points to the pause shortcut without a waypoint until the store opens. Both the
#     reward panel and the pause shortcut open the store where the rider stands. The chain still reaches the end.
# Read-only: the save is user:// under run_check's temporary XDG_DATA_HOME.
const QUEST := "q_mike_pizza"
const OLD_PHRASES := ["take my new ride", "try out the new ride", "try out your new ride", "take your new ride out", "new ride out"]

var PROMPTS     # loaded at run time: these scripts reach the autoloads
var FIRST_RIDE
var REEDY
var failures := 0
var passes := 0
var host: Node
var c: Node
var p: Node
var ob: Node
var touch := "--touch" in OS.get_cmdline_user_args()
var out_dir := ""

func check(ok: bool, label: String) -> bool:
	print("B93FLOW ", "PASS " if ok else "FAIL ", label)
	if ok: passes += 1
	else: failures += 1
	return ok

func _initialize(): call_deferred("run")

func frames(n := 2):
	for i in n: await process_frame

func physics(n := 2):
	for i in n: await physics_frame

func run():
	PROMPTS = load("res://ui/input_prompts.gd")
	FIRST_RIDE = load("res://content/first_ride.gd")
	REEDY = load("res://content/reedy_visit.gd")
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="): out_dir = a.get_slice("=", 1)
	load("res://world/env.gd").save_quality("Basic")
	host = load("res://main.tscn").instantiate()
	root.add_child(host)
	await frames(2)
	host._offline()
	await frames(2)
	if host.menus.title_ui: host.menus.hide_title()
	root.disable_3d = false
	host.SAVE = "user://b93_story_flow.json"
	host.lifestyle.director.set_process(false)
	var ev := root.get_node_or_null("Events")
	if ev:
		ev.active = []
		ev.set_process(false)
	var t := Time.get_ticks_msec() + 120000
	while not (host.world_ready and host.me() != null) and Time.get_ticks_msec() < t: await process_frame
	c = host.content
	p = host.me()
	ob = host.lifestyle.guide.onboarding
	if not check(c != null and p != null and ob != null, "the Story world boots with a rider, content and the tutorial card"): return _done()
	c.zones_enabled = false
	c.set_physics_process(false)  # the check calls content._quest_tick itself; the rider's own physics reads the input
	root.size = Vector2i(1280, 800)
	await _mike(false)
	if out_dir == "": await _mike(true)
	if not touch: await _chain()
	_sweep()
	_done()

func _done():
	print("B93FLOW COMPLETE passes=%d failures=%d" % [passes, failures])
	quit(1 if failures else 0)

func fresh_save():
	for k in ["done", "story_completed", "owned", "found", "flags", "cutscenes_seen"]: host.save[k] = []
	host.save.free_play = false
	host.save.quests = {}
	for k in ["mission_lore", "friendships", "difficulty", "place_tiers", "ear_gifts", "friends", "retired_friends", "home", "tracked_world_mission", REEDY.KEY]: host.save.erase(k)
	host.save.bucks = 0
	host.save.first_steps = "done"  # the four quick tips are covered elsewhere; this card shows only the lesson
	host.econ[1] = host.save
	c._repaired = {}
	c._paid_tier = {}
	ob.stage = "done"
	host._apply_play(p)

func clear_ui():
	var ov = c.victory()
	ov.queue.clear()
	if ov.active(): ov.dismiss()
	host.lifestyle.director.queue.clear()
	host.lifestyle.end_story_concert()
	if host.lifestyle.panel: host.lifestyle.close_panel()
	c.close_talk()
	if host.menus.pause_ui: host.menus.close_pause()
	p.parked = false

func put(at: Vector3):
	p.global_position = host.ground(Vector2(at.x, at.z)) + Vector3.UP * 0.05
	p.velocity = Vector3.ZERO
	c.last_pos = null

func tick():
	c._quest_tick(p, 0.016)
	ob.tick(0.1)

func qs() -> Dictionary:
	return host.save.quests.get(QUEST, {})

# One Switch wheels press through the device's real input path.
func press(dev: String):
	if dev == "touch":
		var tc = host.get_node("HUD").touch
		var b: Dictionary = {}
		for row in tc.buttons: if row.name == "mode": b = row
		for down in [true, false]:
			var e := InputEventScreenTouch.new()
			e.index = 0
			e.position = b.c
			e.pressed = down
			tc._unhandled_input(e)
			await physics(3)
		return
	for down in [true, false]:
		var e: InputEvent
		if dev == "pad":
			e = InputEventJoypadButton.new()
			e.button_index = JOY_BUTTON_Y
			e.device = 0
		else:
			e = InputEventKey.new()
			e.physical_keycode = KEY_TAB
			e.keycode = KEY_TAB
		e.pressed = down
		Input.parse_input_event(e)
		await physics(3)

func _mike(arrive_riding: bool):
	var tag := "Mike (arrives on wheels)" if arrive_riding else "Mike (fresh save)"
	var dev := "touch" if touch else ("pad" if arrive_riding else "kb")
	fresh_save()
	clear_ui()
	put(c.story_meeting("main_st_mike") + Vector3(30, 0, 30))
	if arrive_riding:
		p.mode = "skates"
		host.save.owned = ["skates"]  # an older save that already owns other wheels
		host._apply_play(p)
	c.start_quest(QUEST)
	clear_ui()
	await frames(1)
	check(p.mode == "walk", "%s: the shift starts on foot (%s)" % [tag, p.mode])
	check("bike" not in p.allowed and not FIRST_RIDE.pending(c) and c.mission_text().contains("Collect"), "%s: before the pickup Mike's bike is not lent yet and the card says Collect" % tag)
	if arrive_riding: p.mode = "skates"  # rides to the pickup on its own wheels
	put(c.place(c.deliver_target(QUEST)))
	tick()
	check(host.cutscenes.playing == FIRST_RIDE.HELLO and float(qs().get("n", 0.0)) == 0.0, "%s: Mike says hello at his oven before he hands over the pizza" % tag)
	await _skip_scene()
	tick()
	check(float(qs().get("n", 0.0)) == 1.0 and p.mode == "walk", "%s: the pizza is picked up on foot (%s)" % [tag, p.mode])
	check("bike" in p.allowed and FIRST_RIDE.switching(c), "%s: Mike lends the bike at the pickup and the switch lesson starts" % tag)
	# the card, per device
	var devices: Array = ["touch"] if touch else ["kb", "pad"]
	for d in devices:
		PROMPTS.last_device = d if d != "touch" else ""
		tick()
		await frames(1)
		var want: String = {"kb": "Press Tab", "pad": "Press Y", "touch": "Tap the Wheels button"}[d]
		var glyph_ok: bool = ob.glyph_id() == "cycle_mode"
		match d:
			"kb": glyph_ok = glyph_ok and PROMPTS.key("cycle_mode") == "Tab"
			"pad": glyph_ok = glyph_ok and PROMPTS.key("cycle_mode") == "Y" and ob.PAD.cycle_mode[0] == "Y"
			"touch": glyph_ok = glyph_ok and ob.TOUCH_ICON.cycle_mode == "wheels" and host.get_node("HUD").touch.buttons.any(func(b): return b.name == "mode" and b.action == "cycle_mode")
		check(PROMPTS.device() == d and ob.panel.visible and ob.title.text == "Hop on Mike's bike" and ob.body.text.begins_with(want) and not ob.skip_b.visible and glyph_ok,
			"%s: %s card '%s' with the %s glyph, no Skip" % [tag, d, ob.body.text, PROMPTS.key("cycle_mode")])
		check(c.mission_text().contains("Switch to the bike: " + want.left(1).to_lower() + want.substr(1)), "%s: %s mission text asks for the switch (%s)" % [tag, d, c.mission_text().get_slice("\n", 1)])
		if out_dir != "" and d == devices[0] and not arrive_riding: await _still("switch-prompt-%s.png" % d)
	PROMPTS.last_device = dev if dev != "touch" else ""
	await _coop_guest(tag)
	# menus hide it; closing them brings it back
	host.menus.open_pause()
	await frames(2)
	var hidden: bool = not ob.panel.visible
	host.menus.close_pause()
	await frames(2)
	tick()
	check(hidden and ob.panel.visible, "%s: the card hides under Pause and comes back after it" % tag)
	# the delivery waits for the bike
	var drop: String = c.data.quests[QUEST].steps[0].to
	put(c.place(c.deliver_target(QUEST)))
	tick()
	put(c.place(drop))
	tick()
	check(int(qs().get("step", -1)) == 0 and FIRST_RIDE.switching(c) and not c.first_hour.door.near(p), "%s: reaching the drop on foot does not deliver; the lesson still waits" % tag)
	put(c.place(c.data.quests[QUEST].steps[0].from))
	# a wrong ride gets a nudge
	p.select_vehicle("skates")
	tick()
	check(FIRST_RIDE.switching(c) and host.msg.contains("That's the skates") and ob.body.text.begins_with("That's the skates"), "%s: switching to the skates is nudged back to the bike (%s)" % [tag, ob.body.text])
	# cycle with the real input until the bike; nothing before it counts
	var seen: Array = []
	var held := true
	for i in 14:
		await press(dev)
		tick()
		seen.append(p.mode)
		if p.mode == "bike": break
		held = held and FIRST_RIDE.switching(c)
	check(p.mode == "bike" and held and not FIRST_RIDE.switching(c) and qs().get(FIRST_RIDE.DONE_KEY, false), "%s: %s Switch wheels presses %s; the step completes only on the bike" % [tag, dev, seen])
	tick()
	check(not ob.panel.visible and c.mission_text().contains("ring the bell"), "%s: the card goes away and the delivery continues (%s)" % [tag, c.mission_text().get_slice("\n", 1)])
	# the delivery ends at the door: riding up is not enough, and a scene she skips counts just the same
	var door: Node = c.first_hour.door
	put(door.foot())
	for i in 3: tick()
	check(int(qs().get("step", -1)) == 0 and door.prompt(p) == "F: Ring the bell", "%s: at the front walk the bell is the next step (%s)" % [tag, door.prompt(p)])
	check(door.use(p) and host.cutscenes.active(), "%s: she rings and somebody opens" % tag)
	await _skip_scene()
	check(int(qs().get("step", -1)) == 1 and p.mode == "bike" and not p.parked and door.FLAG in host.save.flags and c.friends.pts(door.WHO) > 0, "%s: the pizza is delivered, Walt knows her and she is back on the bike" % tag)
	c.event("talk_to", "main_st_mike")
	check(c.quest_completed(QUEST) and "bike" in host.save.owned and c.first_hour.visit.stage() == "letter" and REEDY.ride(c) == "bike", "%s: back at Mike the shift completes, the bike is kept, home is next and Reedy Rides after it" % tag)
	c.first_hour.visit.finish()
	# a save made mid-lesson loads into the lesson; one made after the switch does not ask again
	var saved := {"quests": {QUEST: {"step": 0, "n": 1.0, "cargo": 1, "v": 92}}}
	var saved_done := {"quests": {QUEST: {"step": 0, "n": 1.0, "cargo": 1, "v": 93, "on_bike": true}}}
	var before_pickup := {"quests": {QUEST: {"step": 0, "n": 0.0, "v": 92}}}
	check(FIRST_RIDE.bike_lent(saved) and FIRST_RIDE.bike_lent({"quests": {QUEST: {"step": 1}}}) and not FIRST_RIDE.bike_lent(before_pickup) and not FIRST_RIDE.bike_lent({}), "%s: old saves: the bike is lent from the pickup on (mid-lesson, return step), not before" % tag)
	host.save.quests = saved_done.quests
	check(not FIRST_RIDE.switching(c), "%s: a save already past the switch never asks again" % tag)
	host.save.quests = {}
	clear_ui()

# Hold B, as a player does who has seen it.
func _skip_scene():
	var cs: Node = host.cutscenes
	cs._skip = true
	if cs.view: cs.view.advanced.emit()
	var t := Time.get_ticks_msec() + 20000
	while cs.active() and Time.get_ticks_msec() < t: await process_frame
	await frames(2)

func _chain():
	fresh_save()
	clear_ui()
	var chain: Array = c.STORY_CHAIN
	var seq: Array = []
	for i in chain.size():
		var id: String = chain[i]
		seq.append(c.next_mission().get("id", ""))
		if not host.save.quests.has(id): c.start_quest(id)
		var guard := 0
		while host.save.quests.has(id) and guard < 16:
			c.advance(id)
			guard += 1
		clear_ui()
		var q: Dictionary = c.data.quests[id]
		var prize: String = q.get("vehicle_reward", "")
		check(c.quest_completed(id), "%s completes" % id)
		if i == 0:   # Mike's chapter ends at home: the mailbox, then her porch, and only then the shop
			var home_marks: Array = c.story_marks()
			check(c.first_hour.visit.due() and home_marks.size() == 1 and home_marks[0].label == "The mailbox" and c.mission_text().begins_with("Your cottage")
				and c.active_mission_summary().objective.contains("letter") and not c.victory_entry(id, prize, true).next.begins_with("Reedy Rides"), "after Mike's chapter the way leads home first (%s)" % c.mission_text().get_slice("\n", 1))
			var home: Node = host.get_node("Home")
			var late := Time.get_ticks_msec() + 9000
			while not home.mail().has("mail_cameron_welcome") and Time.get_ticks_msec() < late: await process_frame   # it lies there a moment after the key
			home.read_letter("mail_cameron_welcome")
			await create_timer(.7).timeout
			check(c.first_hour.visit.stage() == "chair" and c.story_marks()[0].label == "Your porch", "a letter read indoors counts as well: the porch is next")
			c.first_hour.visit.finish()
		var marks: Array = c.story_marks()
		var sm: Dictionary = c.active_mission_summary()
		var mission: String = c.mission_text()
		var shortcut := "Pause → Reedy Rides · Shop"
		var guided: bool = marks.is_empty() and mission.begins_with(REEDY.TITLE) and mission.contains(shortcut) \
			and sm.get("id", "") == REEDY.ID and sm.get("objective", "").contains(shortcut)
		check(REEDY.due(c) and REEDY.ride(c) == prize and guided and c.victory_entry(id, prize, true).next.begins_with("Reedy Rides"), "%s: the guidance points to the pause shortcut with no waypoint (%s)" % [id, mission.get_slice("\n", 1)])
		if id == "q_mary_parade": await frames(2)   # her stand opens a frame after her yes and closes what is on the screen
		host.lifestyle._show_reward(q, prize)
		await frames(1)
		var wait := 0
		while not is_instance_valid(host.lifestyle.panel) and wait < 240:  # the card comes after the friend's last words
			if host.cutscenes.active(): await _skip_scene()
			await frames(1)
			wait += 1
		var panel: Node = host.lifestyle.panel
		check(panel != null, "%s: the reward card shows (scene %s, director busy %s)" % [id, host.cutscenes.active(), is_instance_valid(host.lifestyle.director.panel)])
		if panel == null: continue
		var texts: Array = []
		for n in panel.find_children("*", "Button", true, false) + panel.find_children("*", "Label", true, false): texts.append(str(n.text))
		var old: Array = texts.filter(func(tx): return OLD_PHRASES.any(func(ph): return tx.to_lower().contains(ph)))
		var reedy: Button = panel.find_child("ReedyRidesButton", true, false)
		var buttons: Array = panel.find_children("*", "Button", true, false).map(func(b): return b.text)
		check(old.is_empty() and reedy != null and reedy.text == "Open Reedy Rides" and root.gui_get_focus_owner() == panel.close and panel.close.text == "Ride on" and not buttons.any(func(tx): return "myself" in tx.to_lower() or tx == "Next adventure"),
			"%s: reward panel %s; the calm way on is focused, the shop one press away" % [id, buttons])
		if out_dir != "" and i == 0: await _still("post-mission-%s.png" % id)
		match i:
			0:  # the reward panel's button: the store menu opens in place on the Gear tab; the rider does not move
				var stood: Vector3 = p.position
				reedy.pressed.emit()
				await frames(2)
				var st = host.lifestyle.panel
				check(st != null and st.name == "ReedyRides" and not host.travel_pending and p.position.distance_to(stood) < .5 and st.category == "Gear",
					"%s: the reward button opens the store menu in place on the Gear tab (moved %.2f m, tab %s)" % [id, p.position.distance_to(stood), st.category if st else "none"])
				if out_dir != "": await _still("reedy-rides-arrival.png")
			1:  # Pause → Reedy Rides · Shop
				host.lifestyle.close_panel()
				host.menus.open_pause()
				await frames(1)
				var stood: Vector3 = p.global_position
				var b: Button = host.menus.pause_ui.find_child("ReedyRidesButton", true, false)
				if b: b.pressed.emit()
				var st = host.lifestyle.panel
				check(b != null and b.text == "Reedy Rides · Shop" and host.menus.pause_ui == null and not paused \
					and st != null and st.name == "ReedyRides" and st.category == "Vehicles" and str(st.items[st.index].get("value", "")) == prize \
					and not host.travel_pending and p.global_position.is_equal_approx(stood), "%s: the pause shortcut opens the shop in place, on the new %s" % [id, prize])
			2:  # review B3: with a gig or World Mission accepted there is no trip, but the default button still opens the store
				var gig: String = _a_gig()
				host.save.quests[gig] = {"step": 0, "n": 0.0, "v": 93}
				reedy.pressed.emit()
				await frames(2)
				var open: bool = host.lifestyle.panel != null and host.lifestyle.panel.name == "ReedyRides"
				check(gig != "" and open and not host.msg.contains("mini-game"), "%s: the reward button opens the store with %s accepted (%s)" % [id, gig, host.msg])
				host.save.quests.erase(gig)
			_:
				host.lifestyle.close_panel()
				host.lifestyle.shop()
		var nxt: Dictionary = c.next_mission()
		var after: Array = c.story_marks()
		check(not REEDY.due(c) and (nxt.is_empty() or (not after.is_empty() and after[0].label == c.npc(nxt.giver).name)), "%s: after the store the guidance moves to %s" % [id, nxt.get("title", "the open world")])
		clear_ui()
		if out_dir != "": return  # stills run: the first chapter shows the panel and the arrival
	check(seq == chain and c.story_complete(), "the whole story still chains to the end: %s" % [seq])
	clear_ui()
	await _tracked_over_chapters()

# A reachable World Mission (gig) id that is not a chapter.
func _a_gig() -> String:
	for q in c.data.quests.values():
		if q.get("world_mission", false) and q.get("story", false) and c.quest_reachable(q): return q.id
	return ""

# Review B5: a guest helping the host's shared story never shows its own save's switch card.
class FakeStoryCoop extends Node:
	func guest() -> bool: return true
	func shared() -> bool: return true
	func guidance() -> Dictionary: return {}

func _coop_guest(tag: String):
	var real: Node = host.get_node_or_null("StoryCoop")
	if real: real.name = "StoryCoopReal"
	var fake := FakeStoryCoop.new()
	fake.name = "StoryCoop"
	host.add_child(fake)
	ob.tick(0.1)
	var hidden: bool = not FIRST_RIDE.pending(c) and FIRST_RIDE.lesson(host).is_empty() and not ob.panel.visible
	host.remove_child(fake)
	fake.free()
	if real: real.name = "StoryCoop"
	ob.tick(0.1)
	check(hidden and FIRST_RIDE.switching(c) and ob.panel.visible, "%s: a shared-story co-op guest never gets its own save's switch card; it returns outside the session" % tag)

# Review B1: with each played chapter under way and a World Mission tracked, the beacon and progress follow the
# tracked mission (its card already does); untracked, the chapter's own guidance comes back.
func _tracked_over_chapters():
	var wm = host.world_missions
	var hooks := {"community_ride": "community_ride", "trail_network": "trail_network", "room_to_grow": "room_to_grow", "greenville_welcome": "greenville_welcome", "district_finale": "district_finale"}
	var gig := _a_gig()
	var chain: Array = c.STORY_CHAIN
	var covered: Array = []
	for i in chain.size():
		var id: String = chain[i]
		var steps: Array = c.data.quests[id].steps
		if not steps.any(func(sp): return hooks.has(str(sp.type))): continue
		fresh_save()
		host.save.done = chain.slice(0, i)
		host.save.story_completed = chain.slice(0, i)
		c.start_quest(id)
		clear_ui()
		var guard := 0
		while host.save.quests.has(id) and not hooks.has(str(c.step(id).type)) and guard < 12:
			c.advance(id)
			guard += 1
		clear_ui()
		await physics(6)
		var node: Node = c.get(hooks[str(c.step(id).type)])
		var own: Array = c.story_marks()
		host.save.quests[gig] = {"step": 0, "n": 0.0, "v": 93}
		wm.state()[wm.TRACKED] = gig
		var want: Array = wm.tracked_marks()
		var marks: Array = c.story_marks()
		var gp: Dictionary = wm.guidance_progress()
		var follows: bool = not want.is_empty() and not marks.is_empty() and marks[0].label == want[0].label and marks[0].xz == want[0].xz
		var progress_ok: bool = not gp.get("visible", false) or (wm.step_running(gig) and gp.label == wm.route_status(gig).progress)
		wm.state()[wm.TRACKED] = id
		var back: Array = c.story_marks()
		var hook_on: bool = node != null and node.has_method("active") and node.active()
		check(follows and progress_ok and not back.is_empty() and (not hook_on or back[0].label == own[0].label),
			"%s (%s step, hook %s): a tracked World Mission owns the beacon (%s) and the readout; untracked, the chapter's guidance returns (%s)" % [id, c.step(id).type, "active" if hook_on else "idle", marks[0].label if not marks.is_empty() else "-", back[0].label if not back.is_empty() else "-"])
		covered.append(id)
		host.save.quests.erase(gig)
	check(covered.size() >= 4, "tracked-mission guidance covered every played chapter: %s" % [covered])
	fresh_save()
	clear_ui()

# Shipped text never offers the old choice again.
func _sweep():
	var hits: Array = []
	var stack: Array = ["res://content", "res://ui", "res://data/content"]
	var files: Array = ["res://main.gd"]
	while not stack.is_empty():
		var d: String = stack.pop_back()
		for f in DirAccess.get_files_at(d): if f.get_extension() in ["gd", "json", "tscn"]: files.append(d + "/" + f)
		for sub in DirAccess.get_directories_at(d): stack.append(d + "/" + sub)
	for f in files:
		var text := FileAccess.get_file_as_string(f).to_lower()
		for ph in OLD_PHRASES: if text.contains(ph): hits.append("%s: %s" % [f, ph])
	check(hits.is_empty() and files.size() > 50, "no shipped script or story text offers the old new-ride option (%d files)%s" % [files.size(), "" if hits.is_empty() else " · " + "; ".join(hits)])

func _still(name: String):
	if DisplayServer.get_name() == "headless": return
	DisplayServer.window_set_size(Vector2i(1280, 800))
	for i in 8: await process_frame
	await RenderingServer.frame_post_draw
	DirAccess.make_dir_recursive_absolute(out_dir)
	root.get_texture().get_image().save_png(out_dir.path_join(name))
	print("B93FLOW still ", out_dir.path_join(name))
