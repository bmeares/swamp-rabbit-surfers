extends SceneTree
# b35 story (docs/CHECKPOINT-b35-story.md): chapter order Mike -> Steve -> Shannon -> Mary -> Tina -> Knox, "Tina"
# (b36 DISTRICT: Knox's middle stages are now the Falls Park Conference District build; gigs open after Mike's first
# shift whenever no chapter runs; June Bell is out of Knox's scenes; docs/CHECKPOINT-b36-district.md)
# everywhere a player reads, Knox as the six-stage final chapter (timed crew ride, delivery, build, bunting climb,
# opening night, Knox), the rabbit_ears grant per chapter, Rabbit Bucks gigs gated behind the final chapter, the
# story_state API, legacy save migration, and the finale tour + credits.
# Headless:  XDG_DATA_HOME=$(mktemp -d) godot --headless --path game -s res://../tools/check_b35_story.gd
# Stills:    Godot --path game -s res://../tools/check_b35_story.gd -- --render --out=/abs/dir   (needs a GPU: the Mac)
var failures := 0
var passes := 0
var render := false
var out := ""
var host: Node
var ears: Node

class Ears extends Node:
	var granted: Array = []
	func _ready(): add_to_group("rabbit_ears")
	func grant(id: String):
		if id not in granted: granted.append(id)
	func count() -> int: return granted.size()
	func max_hops() -> int: return 1

const CHAIN := ["q_mike_pizza", "q_steve_concert", "q_shannon_tour", "q_mary_parade", "q_tima_daycare", "q_knox_district"]

func check(ok: bool, label: String):
	print("B35 ", "PASS " if ok else "FAIL ", label)
	if ok: passes += 1
	else: failures += 1

func _initialize(): call_deferred("run")

func frames(n := 2):
	for i in n: await process_frame

func until(f: Callable, secs: float) -> bool:
	var t := Time.get_ticks_msec() + secs * 1000.0
	while Time.get_ticks_msec() < t:
		if f.call(): return true
		await process_frame
	return f.call()

func still(name: String):
	if not render: return
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(out.path_join(name + ".png"))
	print("B35 STILL ", name)

func settle(secs: float):
	var w = host.get_node_or_null("World")
	var t := Time.get_ticks_msec() + secs * 1000.0
	for i in 20: await process_frame
	while w and w.stream_pending() > 0 and Time.get_ticks_msec() < t:
		await process_frame
	for i in 20: await process_frame

func look_from(p, at: Vector3, target: Vector3):
	p.global_position = host.ground(Vector2(at.x, at.z)) + Vector3.UP * 0.1
	var d: Vector3 = target - p.global_position
	p.rotation.y = atan2(-d.x, -d.z)
	p.velocity = Vector3.ZERO

# A still from a free camera (the rider's camera trails the rider), then the rider's camera again.
func still_from(name: String, at: Vector3, target: Vector3):
	var cam := Camera3D.new()
	cam.fov = 60
	host.add_child(cam)
	cam.global_transform = Transform3D(Basis(), at).looking_at(target, Vector3.UP)
	cam.make_current()
	await settle(10)
	await still(name)
	cam.queue_free()
	if host.me() and host.me().cam: host.me().cam.make_current()

func fresh_story_save():
	for k in ["done", "story_completed", "owned", "found", "flags", "cutscenes_seen"]: host.save[k] = []
	host.save.free_play = false
	host.save.quests = {}
	host.save.erase("mission_lore")
	host.save.erase("friendships")
	host.econ[1] = host.save
	host.content._repaired = {}

func finish_quest(id: String):
	var c = host.content
	if not host.save.quests.has(id): c.start_quest(id)
	var guard := 0
	while host.save.quests.has(id) and guard < 12:
		c.advance(id)
		guard += 1

func clear_ui():
	var c = host.content
	var ov = c.victory()
	ov.queue.clear()
	if ov.active(): ov.dismiss()
	host.lifestyle.director.queue.clear()
	if host.lifestyle.panel: host.lifestyle.close_panel()
	c.close_talk()

func talk_text(content) -> String:
	return (content.talk.get_child(0) as Label).text if content.talk.get_child_count() > 0 else ""

# b35 integration: nobody in the crew stands inside anyone else (knox_pre_06 on the Mac), and the residents of those
# ids are hidden while the stand-ins play them.
func crew_spaced(cs, p, label: String):
	var pts: Array = [p.global_position]
	for id in cs.actors: pts.append(cs.actors[id].global_position)
	var closest := INF
	for i in pts.size():
		for j in range(i + 1, pts.size()):
			closest = minf(closest, Vector2(pts[i].x - pts[j].x, pts[i].z - pts[j].z).length())
	var in_street := 0
	var w = host.get_node_or_null("World")
	for id in cs.actors:
		var at: Vector3 = cs.actors[id].global_position
		if w and w.in_carriageway(Vector2(at.x, at.z), 0.3): in_street += 1
	var shown := 0
	for id in cs.actors:
		var res = host.content.npcs.get(id)
		if res and is_instance_valid(res) and res.visible and res != cs.actors[id]: shown += 1
	check(cs.actors.size() >= 6 and closest >= 1.2 and shown == 0 and in_street == 0, "%s: %d actors, closest pair %.2f m, %d residents still showing, %d in a street" % [label, cs.actors.size(), closest, shown, in_street])

func run():
	var args := OS.get_cmdline_user_args()
	render = "--render" in args
	for a in args: if a.begins_with("--out="): out = a.trim_prefix("--out=")
	if out == "": out = ProjectSettings.globalize_path("res://../build/b35-story")
	DirAccess.make_dir_recursive_absolute(out)
	load("res://world/env.gd").save_quality("Basic" if not render else "High")
	host = load("res://main.tscn").instantiate()
	root.add_child(host)
	await process_frame
	host._offline()
	await process_frame
	host.menus.hide_title()
	root.disable_3d = false
	if render:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
		DisplayServer.window_set_size(Vector2i(1280, 800))
		root.size = Vector2i(1280, 800)
	host.SAVE = "user://b35_story_fixture.json"
	host.lifestyle.director.set_process(false)
	root.get_node("Events").active = []
	root.get_node("Events").set_process(false)
	ears = Ears.new()
	root.add_child(ears)
	fresh_story_save()
	var c = host.content
	c.zones_enabled = false
	c.spawn_npcs()
	var p = host.me()
	var Q: Dictionary = c.data.quests

	# ------------------------------------------------------------------ data
	var order: Array = Q.keys().filter(func(id): return id in CHAIN)
	check(order == CHAIN, "chapters in story order: %s" % [order])
	check(Q.q_mary_parade.requires == "q_shannon_tour" and Q.q_tima_daycare.requires == "q_mary_parade" and Q.q_knox_district.requires == "q_tima_daycare", "requires chain follows the new order")
	check(Q.q_knox_district.requires_all == CHAIN.slice(0, 5), "Knox needs only the five chapters before it")
	var kinds: Array = Q.q_knox_district.steps.map(func(sp): return str(sp.get("activity", sp.type)))
	check(kinds == ["timed_route", "district", "district", "district", "district", "talk_to"], "Knox is the six-stage final chapter (b36: the crew ride, four Build the District steps, Knox): %s" % [kinds])
	check(Q.q_knox_district.get("final", false) and c.chapter_number("q_knox_district") == 6, "Knox is flagged final")
	var route: Dictionary = Q.q_knox_district.steps[0]
	check(route.checkpoints.all(func(cp): return c.place(cp.place) != null) and c.quest_reachable(Q.q_knox_district), "every Knox stop is on the map")
	check(float(route.time_limit) >= 240.0 and route.allowed_modes.has("bike"), "the crew ride has a fair clock (%d s) on wheels" % int(route.time_limit))
	var dstages: Array = []
	for i in range(1, 5): dstages.append_array(Q.q_knox_district.steps[i].stages)
	check(dstages == ["clear", "dig", "conference", "hotel", "offices", "homes", "park"], "the district steps cover every build stage in the plan order: %s" % [dstages])
	check(not JSON.stringify(Q.q_knox_district).contains("\"concert\""), "b36: no performance with Steve in Knox's chapter")
	check(c.npc("tima_belge").name == "Tina Belge", "Tina's name")
	var visible_text := JSON.stringify(c.data.npcs) + JSON.stringify(c.data.dialogue) + JSON.stringify(Q) + FileAccess.get_file_as_string("res://data/content/cutscenes.json") + FileAccess.get_file_as_string("res://data/content/lore.json")
	check(not visible_text.contains("Tima"), "no player-visible \"Tima\" left")

	# ------------------------------------------------------------------ fresh story: chapters first, gigs wait
	check(c.next_mission().get("id", "") == "q_mike_pizza", "a new story starts with Mike")
	var mill: Dictionary = {}
	for q in Q.values():
		if c.is_gig(q) and not q.get("world_mission", false) and c.npcs.has(q.giver) and c.quest_reachable(q) and q.get("requires") == null: mill = q; break
	check(not mill.is_empty(), "a side-gig giver is out in town: " + str(mill.get("id", "")))
	check(not c.quest_available(mill) and c.quest_locked_reason(mill).contains("pizza shift"), "b36: a side gig waits for Mike's first shift: " + c.quest_locked_reason(mill))
	check(not c.quest_available(Q.q_world_unity_wetlands), "World Missions wait for Mike's first shift too")
	check(not c.npc_tag_text(c.npc(mill.giver)).contains("!") and not c.npc_tag_text(c.npc(mill.giver)).contains("$"), "gig giver shows no mission tag yet")
	if c.npcs.has(mill.giver):
		c.open_talk(mill.giver)
		check(talk_text(c).contains("paying gig") and talk_text(c).contains("pizza shift"), "gig giver says the gig comes after Mike's shift: " + talk_text(c))
		check(not c.choices(c.data.dialogue[c.npc(mill.giver).dialogue_id].nodes[c.data.dialogue[c.npc(mill.giver).dialogue_id].start]).any(func(ch): return ch.get("if", "") == "available:" + mill.id), "no button hands out the locked gig")
		c.close_talk()
	check(c.get_tree().get_first_node_in_group("story_state") == c, "content is the story_state node")
	check(not c.story_complete(), "story_complete is false on a new story")
	var summ: Dictionary = c.active_mission_summary()
	check(summ.get("state", "") == "next" and summ.get("id", "") == "q_mike_pizza" and summ.has("objective") and summ.has("progress"), "summary offers the next chapter: %s" % [summ])

	# ------------------------------------------------------------------ the chain, in order, with ears
	var seq: Array = []
	for id in CHAIN:
		seq.append(c.next_mission().get("id", ""))
		if id == "q_mary_parade": check(not c.quest_available(Q.q_tima_daycare), "Tina waits for Mary")
		if id == "q_tima_daycare": check(not c.quest_available(Q.q_knox_district), "Knox waits for Tina")
		host.save.quests[id] = {"step": 0, "n": 0.0, "v": 36}
		if id == "q_steve_concert":  # b36: gigs open between chapters, never while one runs
			check(not c.quest_available(mill) and c.quest_locked_reason(mill).contains("free"), "a gig waits while a chapter runs: " + c.quest_locked_reason(mill))
			if c.npcs.has(mill.giver):
				c.open_talk(mill.giver)
				check(talk_text(c).contains("Come back when you're free"), "the gig giver says come back when you're free")
				c.close_talk()
		if id == "q_mike_pizza":
			check(not c.is_free_exploration(), "not free exploration while a chapter runs")
			summ = c.active_mission_summary()
			check(summ.get("state", "") == "active" and str(summ.get("step_text", "")).contains("Chapter 1"), "summary while active: %s" % [summ])
		if id == "q_knox_district":
			summ = c.active_mission_summary()
			check(summ.get("final", false) and str(summ.step_text).begins_with("Final chapter"), "summary labels the final chapter: " + str(summ.step_text))
		finish_quest(id)
		if id == "q_mike_pizza":
			check(c.quest_available(mill) and c.quest_available(Q.q_world_west_end_print), "b36: after Mike's shift, between chapters, gigs and World Missions open")
			check(c.npc_tag_text(c.npc(mill.giver)).contains("Rabbit Bucks gig"), "the gig tag shows between chapters")
			check(c.next_mission().get("id", "") == "q_steve_concert", "the story stays first: the next mission is Steve's chapter")
		if id == "q_knox_district":
			var e: Dictionary = c.victory_entry(id, "", true)
			check(str(e.kicker).contains("Final chapter") and e.rewards.any(func(r): return str(r).begins_with("Swamp Rabbit ear")) and str(e.next).contains("gigs"), "Knox's card: %s / %s / %s" % [e.kicker, e.rewards, e.next])
		clear_ui()
	check(seq == CHAIN, "next mission walks the chain in order: %s" % [seq])
	check(ears.granted == CHAIN, "each chapter granted its ear: %s" % [ears.granted])

	# ------------------------------------------------------------------ after the final chapter: gigs
	check(c.story_complete(), "story complete")
	var gig: Dictionary = c.next_gig()
	var worlds: Array = Q.values().filter(func(q): return q.get("world_mission", false) and c.quest_available(q))
	check(not gig.is_empty() and not worlds.is_empty(), "gigs and World Missions open: %s, %d World Missions" % [gig.get("id", ""), worlds.size()])
	check(c.npc_tag_text(c.npc(gig.giver)).contains("Rabbit Bucks gig"), "gig tag: " + c.npc_tag_text(c.npc(gig.giver)).replace("\n", " / "))
	check(c.mission_text().begins_with("Rabbit Bucks gigs") or c.mission_text().contains("story is complete"), "mission card after the story: " + c.mission_text().replace("\n", " / "))
	var gigs: Array = load("res://ui/journal.gd").gig_rows(c)
	check(gigs.size() == Q.size() - 6 and gigs.any(func(r): return r.status == "available" and int(r.bucks) > 0), "journal lists %d gigs with their pay" % gigs.size())
	var rows: Array = load("res://ui/journal.gd").mission_rows(c)
	check(rows.size() == 6 and str(rows[5].title).begins_with("Final Chapter") and rows.all(func(r): return r.status == "done"), "journal story rows: %s" % [rows.map(func(r): return r.title)])
	c.start_quest(gig.id)
	check(host.save.quests.has(gig.id), "a gig can be taken after the story")
	finish_quest(gig.id)
	check(str(c.victory_entry(gig.id).kicker).contains("Gig"), "a gig's card says gig")
	clear_ui()
	await create_timer(1.0).timeout  # a dismissed card hands its chapter scene to the director as it fades
	host.lifestyle.director.queue.clear()
	await frames(2)
	check(await until(func(): return c.is_free_exploration(), 5), "free exploration in plain free roam (%s; director panel=%s queue=%s)" % [c.free_roam_block(), host.lifestyle.director.panel, host.lifestyle.director.queue])
	if c.npcs.has("knox_white"):
		c.open_talk("knox_white")
		check(not c.is_free_exploration(), "not free exploration in a conversation")
		c.close_talk()
	check(c.active_mission_summary().is_empty(), "no summary when nothing is under way")

	# ------------------------------------------------------------------ legacy saves
	fresh_story_save()
	host.save.done = ["q_mike_pizza", "q_steve_concert", "q_shannon_tour", "q_tima_daycare"]
	host.save.story_completed = host.save.done.duplicate()
	host.save.quests = {"q_mill_memories": {"step": 0, "n": 0.0}}
	host.save.done.append("q_reedy_birds")
	c.st()
	check(c.next_mission().get("id", "") == "q_mary_parade", "old save past Tina but not Mary: Mary is next")
	check(host.save.quests.has("q_mill_memories") and c.quest_completed("q_reedy_birds"), "an old in-progress gig and a finished one are kept")
	finish_quest("q_mary_parade")
	clear_ui()
	check(c.next_mission().get("id", "") == "q_knox_district", "then Knox")
	fresh_story_save()
	host.save.done = CHAIN.slice(0, 5)
	host.save.story_completed = host.save.done.duplicate()
	host.save.quests = {"q_knox_district": {"step": 2, "n": 0.0, "world_route": {"index": 1}}}
	c.st()
	var kq: Dictionary = host.save.quests.q_knox_district
	check(int(kq.step) == 1 and int(kq.v) == 36 and not kq.has("world_route"), "old mid-Knox save goes on to the district groundbreaking (step %d)" % int(kq.step))
	host.save.quests = {"q_knox_district": {"step": 4, "n": 0.0}}
	c._repaired = {}
	c.st()
	check(int(host.save.quests.q_knox_district.step) == 5, "old Knox save at the last talk stays at the last talk")
	host.save.quests = {"q_knox_district": {"step": 4, "n": 0.0, "v": 35}}
	c._repaired = {}
	c.st()
	check(int(host.save.quests.q_knox_district.step) == 5 and host.save.get("district_autobuild", false), "b36: a b35 save at opening night goes on to Knox, its district built on the plan")
	host.save.erase("district_autobuild")

	# ------------------------------------------------------------------ Knox stages, played
	fresh_story_save()
	host.save.done = CHAIN.slice(0, 5)
	host.save.story_completed = host.save.done.duplicate()
	host.save.owned = ["bike"]
	c.spawn_npcs()
	c.start_quest("q_knox_district")
	clear_ui()
	var wm = host.world_missions
	var start: Vector3 = c.place("story:conference_plan")
	await host.teleport(start)
	await frames(2)
	p.mode = "bike"
	if render:
		await frames(4)
		if host.lifestyle.panel: host.lifestyle.close_panel()
		host.env.load_state({"season": "fall", "hour": 16.5, "frozen": true})
		host._ensure_cutscenes()
		await settle(40)
		await still("knox_00_start_marker")
		if c.npcs.has("knox_white"):
			var kp: Vector3 = c.npcs.knox_white.global_position
			look_from(p, kp + Vector3(0, 0, 4.0), kp)
			await frames(10)
		host.cutscenes.play("pre:q_knox_district", Callable(), true)
		for i in 14:
			if not host.cutscenes.active(): break
			await create_timer(2.6).timeout
			if i == 0: crew_spaced(host.cutscenes, p, "pre scene crew")
			await still("knox_pre_%02d" % i)
			if host.cutscenes.view == null: break
			host.cutscenes.view.finish_typing()
			host.cutscenes.view.advanced.emit()
		await until(func(): return not host.cutscenes.active(), 10)
		await host.teleport(start)
		p.mode = "bike"
		await frames(4)
	else:
		host._ensure_cutscenes()
		if c.npcs.has("knox_white"):
			p.global_position = c.npcs.knox_white.global_position + Vector3(0, 0, 4.0)
		host.cutscenes.play("pre:q_knox_district", Callable(), true)
		await until(func(): return host.cutscenes.active() and host.cutscenes.actors.size() > 0, 10)
		await frames(3)
		crew_spaced(host.cutscenes, p, "pre scene crew")
		host.cutscenes.view.skipped.emit()
		await until(func(): return not host.cutscenes.active(), 10)
		var back := 0
		for id in ["knox_white", "mary_mcgowan"]:
			if c.npcs.has(id) and c.npcs[id].visible: back += 1
		check(back == ["knox_white", "mary_mcgowan"].filter(func(i): return c.npcs.has(i)).size(), "the hidden residents are back after the scene")
		check(not JSON.stringify(host.cutscenes.scenes["pre:q_knox_district"]).contains("june_bell") and not JSON.stringify(host.cutscenes.scenes["post:q_knox_district"]).contains("june_bell"), "b36: June Bell is not in Knox's scenes")
		await host.teleport(start)
		p.mode = "bike"
		await frames(4)
	host.save.quests.q_knox_district[wm.ROUTE_KEY] = {"step": 0, "index": 0, "distance": 0.0, "elapsed": 0.0, "dwell": 0.0, "recovering": false, "last_position": [start.x, start.y, start.z]}
	wm._last_route = ""
	var from := start
	for cp in route.checkpoints:
		var to: Vector3 = c.place(cp.place)
		var n := int(ceil(Vector2(to.x - from.x, to.z - from.z).length() / 2.0))
		for i in n + 1:
			p.global_position = from.lerp(to, float(i) / float(maxi(1, n)))
			wm._tick_route("q_knox_district", 0.2)
		for i in 8: wm._tick_route("q_knox_district", 0.2)
		from = to
	check(int(host.save.quests.get("q_knox_district", {}).get("step", 0)) == 1, "the crew ride completes stop by stop (%s)" % [host.save.quests.get("q_knox_district", {})])
	# b36: the four Build the District steps (the mode itself is covered by game/district/tests/check_b36_district.gd):
	# each step's crew scene plays once at the site, then the mode opens on its stages; the step advances when the last
	# of them is done. Here the district is finished stage by stage through its API, and Use at the site advances.
	var dn = root.get_tree().get_first_node_in_group("district")
	check(dn != null, "the District node is up")
	var site_at = c.place("story:district_site")
	check(site_at != null, "the district site is a story place")
	for i in range(1, 5):
		var sp: Dictionary = Q.q_knox_district.steps[i]
		clear_ui()
		await host.teleport(site_at)
		await frames(3)
		check(host.lifestyle.civic_target(p) == "q_knox_district", "Use at the Future home sign: %s" % sp.label)
		for sid in sp.stages:
			while dn.STAGES.find(dn.stage()) <= dn.STAGES.find(str(sid)): dn._stage_complete(dn.stage())
		host.cutscenes.mark(str(sp.scene))
		check(wm.use_step("q_knox_district") and int(host.save.quests.q_knox_district.step) == i + 1, "%s done -> step %d" % [sp.label, i + 1])
	dn.mark_built()
	check(dn.is_built(), "the district stands")
	check(int(host.save.quests.q_knox_district.step) == 5, "the district is built: back to Knox")
	clear_ui()

	# ------------------------------------------------------------------ finale tour
	var cs = host.cutscenes if host.get("cutscenes") else null
	if cs == null:
		host._ensure_cutscenes()
		cs = host.cutscenes
	check(cs != null and cs.wants_finale(), "the finale is due")
	cs.tour_wait_ms = 400 if not render else 14000
	var before: Vector3 = p.global_position
	var shots: Array = []
	var kids_seen := 0
	cs.play("finale", func(): pass)
	await frames(2)
	check(cs.active(), "the finale plays")
	var t_end := Time.get_ticks_msec() + (900000 if render else 240000)
	var last_shot := ""
	while cs.active() and Time.get_ticks_msec() < t_end:
		if cs.tour_shot != "" and cs.tour_shot != last_shot:
			last_shot = cs.tour_shot
			shots.append(last_shot)
			if render:
				await until(func(): return cs.view and cs.view.fade.color.a < 0.05, 20)
				for i in 30: await process_frame
				await still("finale_%02d_%s" % [shots.size(), last_shot])
		kids_seen = maxi(kids_seen, cs.tour_kids.size())
		if not render and cs.view and cs.view.fade.color.a < 0.05:
			cs.view.finish_typing()
			cs.view.advanced.emit()
		await process_frame
	check(not cs.active(), "the finale ends")
	var ids: Array = cs.scenes.finale.tour.map(func(s): return s.id)
	check(shots.slice(0, ids.size()) == ids and shots.has("credits"), "every shot played, then credits: %s" % [shots])
	check(kids_seen >= 6 and cs.tour_kids.is_empty(), "kids played at the splash pad (%d), then left" % kids_seen)
	check(p.global_position.distance_to(before) < 0.5 and not p.parked, "the rider never moved and can ride again")
	check(root.get_viewport().get_camera_3d() == p.cam, "the rider's camera is back")
	check(cs.seen("finale"), "the finale is recorded")

	# ------------------------------------------------------------------ the real chain: card -> post scene -> finale -> reward
	for k in ["post:q_knox_district", "finale"]: host.save.cutscenes_seen.erase(k)
	cs.tour_wait_ms = 300
	host.lifestyle.director.queue.clear()
	host.lifestyle.director.set_process(true)
	c.advance("q_knox_district")
	check(c.story_complete(), "talking to Knox completes the final chapter")
	var ov = c.victory()
	check(ov.active() and ov.kicker.text.contains("Final chapter"), "the card says final chapter: " + ov.kicker.text)
	await create_timer(0.6).timeout
	ov.dismiss()
	check(await until(func(): return cs.active() and cs.playing == "post:q_knox_district", 10), "the Welcome home scene follows the card")
	check(cs.actors.size() >= 6, "the whole crew gathers (b36: June Bell is out of Knox's scenes): %s" % [cs.actors.keys()])
	await frames(3)
	crew_spaced(cs, p, "post scene crew")
	if render:
		var k := 0
		var post_lines: int = cs.scenes["post:q_knox_district"].lines.filter(cs.line_ok).size()
		while cs.active() and cs.playing == "post:q_knox_district" and k < post_lines - 1:
			await create_timer(2.6).timeout
			await still("knox_post_%02d" % k)
			cs.view.finish_typing()
			cs.view.advanced.emit()
			k += 1
	var guard := 0
	while cs.active() and cs.playing == "post:q_knox_district" and guard < 40:
		cs.view.finish_typing()
		cs.view.advanced.emit()
		await frames(3)
		guard += 1
	check(await until(func(): return cs.active() and cs.playing == "finale", 10), "the finale follows straight on")
	check(cs.view.fade.color.a > 0.9, "in black between the scene and the finale (no gameplay flash)")
	await create_timer(1.5).timeout
	cs.view.skipped.emit()
	check(await until(func(): return not cs.active(), 15), "holding skip ends the finale")
	check(await until(func(): return host.lifestyle.panel != null and is_instance_valid(host.lifestyle.panel), 10), "then the story-complete panel")
	host.lifestyle.close_panel()
	print("B35 RESULT %d passed, %d failed" % [passes, failures])
	quit(1 if failures > 0 else 0)
