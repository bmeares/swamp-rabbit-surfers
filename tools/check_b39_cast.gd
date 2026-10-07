extends SceneTree
# b39 CAST (docs/CHECKPOINT-b39-cast.md). Bennett: every mission uses only the real people. The cast is eight:
# Main St Mike, Steve Eager, Shannon Lavrine, Mary McGowan, Tina Belge, Knox White, Cameron Campbell, Shanna Raines.
#  1. every quest's giver, talk_to and npc reference, every photo request and every cutscene speaker / actor is one of
#     the eight; the invented mission characters are gone from npcs / dialogue / friends; no ambient tree gives a quest
#  2. no invented name in player-facing mission text (quests, story places, photo requests, cutscenes, briefings, the
#     eight's own lines); no player-facing string states the hop / ear maximum ("up to 15", "15 hops", ...)
#  3. every World Mission and every reachable gig starts and completes at Easy, Medium and Hard; givers stand in town;
#     gigs from later-chapter people open only once that person is met; the Accept greeting caps at three offers
#  4. an old save holding removed NPCs (friendship, home keepsake, a World Mission mid-way) loads and still completes
#  5. Steve's built body (LOD0 + LOD1, every stand-in path) has no glasses; neither has any of the eight
#  6. the Springer Street Tunnel cleanup: litter on dry, open, reachable trail outside the covered span; 4/5/6 + 5/6/7
#     pieces by tier; Cameron's and Shanna's meeting spots are open ground
# Headless:  XDG_DATA_HOME=$(mktemp -d) godot --headless --path game -s res://../tools/check_b39_cast.gd
const DIFF = preload("res://content/difficulty.gd")
const CAST := ["main_st_mike", "steve_eager", "shannon_lavrine", "mary_mcgowan", "tima_belge", "knox_white", "cameron_campbell", "shanna_raines"]
const RETIRED := ["mira_sutton", "devon_pratt", "nell_calder", "kit_morales", "ellis_cho", "ravi_mercer", "june_bell", "coach_lena"]
const CHAPTERS := ["q_mike_pizza", "q_steve_concert", "q_shannon_tour", "q_mary_parade", "q_tima_daycare", "q_knox_district"]
var failures := 0
var passes := 0
var host: Node
var c

func check(ok: bool, label: String):
	print("B39C ", "PASS " if ok else "FAIL ", label)
	if ok: passes += 1
	else: failures += 1

func _initialize(): call_deferred("run")

func reset_save(done: Array):
	for k in ["done", "story_completed", "owned", "found", "flags", "cutscenes_seen"]: host.save[k] = []
	host.save.free_play = false
	host.save.quests = {}
	for k in ["mission_lore", "friendships", "difficulty", "place_tiers", "ear_gifts", "friends", "retired_friends", "home", "tracked_world_mission"]: host.save.erase(k)
	host.save.done = done.duplicate()
	host.save.story_completed = done.duplicate()
	host.save.bucks = 0
	host.econ[1] = host.save
	c._repaired = {}
	c._paid_tier = {}

func clear_ui():
	var ov = c.victory()
	ov.queue.clear()
	if ov.active(): ov.dismiss()
	host.lifestyle.director.queue.clear()
	if host.lifestyle.panel: host.lifestyle.close_panel()
	c.close_talk()

# Every string under o, with its key path (urls, ids and sources are not shown as prose).
func strings(o, path: String, out: Array):
	if o is Dictionary:
		for k in o:
			if str(k) in ["url", "id", "source", "source_url", "cards", "npc", "giver", "place", "from", "to", "near", "business", "type", "activity", "requires", "requires_all", "unlock", "reward_unlocks", "species_any", "observation_species", "item", "mode", "allowed_modes", "landmark", "home", "dialogue_id", "speaker", "actors", "_doc", "note", "pronouns", "sex", "hair", "face", "outfit_style", "body_type", "age_band", "skin_colour", "hair_colour", "outfit_colour", "badge", "if", "next", "effects", "condition", "task_for", "task_also", "access", "style", "backdrop", "anim", "shot", "give_quest", "color", "color_a", "color_b", "kind"]: continue
			strings(o[k], path + "." + str(k), out)
	elif o is Array:
		for i in o.size(): strings(o[i], "%s[%d]" % [path, i], out)
	elif o is String:
		out.append([path, o])

func run():
	load("res://world/env.gd").save_quality("Basic")
	host = load("res://main.tscn").instantiate()
	root.add_child(host)
	await process_frame
	host._offline()
	await process_frame
	host.menus.hide_title()
	host.SAVE = "user://b39_cast_fixture.json"
	host.lifestyle.director.set_process(false)
	root.get_node("Events").active = []
	root.get_node("Events").set_process(false)
	var t := Time.get_ticks_msec() + 240000
	while not host.world_ready and Time.get_ticks_msec() < t: await process_frame
	var w = host.get_node("World")
	c = host.content
	c.zones_enabled = false
	var Q: Dictionary = c.data.quests
	var raw := func(p: String): return JSON.parse_string(FileAccess.get_file_as_string(p))

	# ------------------------------------------------------------------ 1. who is in the missions
	var bad: Array = []
	for q in Q.values():
		if str(q.get("giver", "")) not in CAST: bad.append("%s giver %s" % [q.id, q.get("giver")])
		for sp in q.steps:
			if sp.has("npc") and str(sp.npc) not in CAST: bad.append("%s npc %s" % [q.id, sp.npc])
	check(bad.is_empty() and Q.size() >= 44, "every quest's giver and talk_to / npc is one of the eight (%d quests)%s" % [Q.size(), (" · " + ", ".join(bad)) if not bad.is_empty() else ""])
	bad = []
	for r in c.photo_requests.data.get("requests", []):
		if str(r.npc) not in CAST: bad.append("%s %s" % [r.id, r.npc])
	check(bad.is_empty(), "every photo request comes from one of the eight%s" % ((" · " + ", ".join(bad)) if not bad.is_empty() else ""))
	bad = []
	var cs_raw: Dictionary = raw.call("res://data/content/cutscenes.json")
	for sid in cs_raw.scenes:
		var sc: Dictionary = cs_raw.scenes[sid]
		for a in sc.get("actors", []): if str(a) not in CAST: bad.append("%s actor %s" % [sid, a])
		for l in sc.get("lines", []): if str(l.get("speaker", "")) not in CAST + [""]: bad.append("%s speaker %s" % [sid, l.speaker])
	check(bad.is_empty(), "every cutscene actor / speaker is one of the eight (or narration)%s" % ((" · " + ", ".join(bad)) if not bad.is_empty() else ""))
	var gone := true
	for id in RETIRED:
		if not c.npc(id).is_empty() or c.data.dialogue.has(id) or c.friends.has_friend(id): gone = false
	for n in c.data.npcs.npcs: if n.get("fictional", false): gone = false
	check(gone, "the invented mission characters are gone from npcs.json, dialogue.json and friends.json")
	var ambient_gives: Array = []
	for tid in c.data.dialogue:
		if tid in CAST: continue
		for nid in c.data.dialogue[tid].nodes:
			for e in c.data.dialogue[tid].nodes[nid].get("effects", []):
				if str(e).begins_with("give_quest:"): ambient_gives.append("%s/%s" % [tid, nid])
	check(ambient_gives.is_empty(), "no ambient resident's conversation gives a mission%s" % ((" · " + ", ".join(ambient_gives)) if not ambient_gives.is_empty() else ""))
	var story_ids: Array = c.data.npcs.npcs.filter(func(n): return n.get("story", false)).map(func(n): return n.id)
	story_ids.sort()
	var want := CAST.duplicate()
	want.sort()
	check(story_ids == want, "the story NPCs are exactly the eight: %s" % [story_ids])

	# ------------------------------------------------------------------ 2. player-facing text
	var names: Array = []  # full names of every non-cast resident, plus first names of the removed and of the old gig givers
	for n in c.data.npcs.npcs:
		if n.id not in CAST: names.append(str(n.name))
	names.append_array(["Mira Sutton", "Devon Pratt", "Nell Calder", "Kit Morales", "Ellis Cho", "Ravi Mercer", "June Bell", "Coach Lena",
		"Mira", "Devon", "Nell", "Kit", "Ravi", "Lena", "Earl", "Bev", "Tasha", "Hollis", "Nico", "Priya", "Mateo", "Odessa", "Grace", "Ted", "Nan", "Dale", "Sam", "Elena", "Gus", "Benji", "Tomas", "Marcus", "Walt", "Carla", "Sofia", "Ana", "Frank"])
	var texts: Array = []
	strings(raw.call("res://data/content/quests.json"), "quests", texts)
	strings(raw.call("res://data/content/story_places.json"), "story_places", texts)
	strings(raw.call("res://data/content/photo_requests.json").requests, "photo_requests", texts)
	strings(cs_raw.scenes, "cutscenes", texts)
	for id in CAST:
		strings(c.npc(id), "npcs." + id, texts)
		strings(c.data.dialogue.get(id, {}), "dialogue." + id, texts)
		strings(c.friends.npc_row(id), "friends." + id, texts)
	for id in Q:  # briefings as the game builds them
		texts.append(["briefing." + id, load("res://content/mission_briefing.gd").instruction(host, id)])
	var hits: Array = []
	for pair in texts:
		var s: String = pair[1]
		s = s.replace("Paul B. Ellis", "").replace("Bell Tower", "").replace("bell tower", "").replace("Kit Dye", "")
		for nm in names:
			var rx := RegEx.create_from_string("\\b" + nm + "\\b(?! \\d)")  # "June 26, 1996" is a date
			if rx.search(s): hits.append("%s: %s" % [pair[0], nm])
	check(hits.is_empty(), "no invented name in mission-facing text (%d strings)%s" % [texts.size(), (" · " + "; ".join(hits.slice(0, 12))) if not hits.is_empty() else ""])
	var all_text: Array = []
	for p in ["res://data/content/quests.json", "res://data/content/cutscenes.json", "res://data/content/dialogue.json", "res://data/content/npcs.json",
			"res://data/content/friends.json", "res://data/content/photo_requests.json", "res://data/content/story_places.json", "res://data/lifestyle.json"]:
		strings(raw.call(p), p, all_text)
	all_text.append_array(texts)
	var hop_rx := RegEx.create_from_string("(?i)up to 15|15 hops|15 jumps|15 in a row")
	var hop_hits: Array = []
	for pair in all_text:
		if hop_rx.search(str(pair[1])): hop_hits.append(pair[0])
	check(hop_hits.is_empty(), "no player-facing string states the hop maximum (%d strings)%s" % [all_text.size(), (" · " + ", ".join(hop_hits)) if not hop_hits.is_empty() else ""])

	# ------------------------------------------------------------------ 3. start + complete everywhere
	# gating: after Mike's first shift only Mike / Cameron / Shanna gigs and World Missions open; later people's after their chapter
	reset_save(["q_mike_pizza"])
	var early_ok := true
	for q in Q.values():
		if not c.is_gig(q) or not c.quest_reachable(q) or q.has("requires") and q.requires != null and q.requires != "q_mike_pizza" and not q.requires in CHAPTERS: continue
		var avail: bool = c.quest_available(q)
		var expect_open: bool = q.giver in ["main_st_mike", "cameron_campbell", "shanna_raines"] and c.quest_requirements(q).all(func(r): return r == "q_mike_pizza")
		if avail != expect_open:
			early_ok = false
			print("  gating ", q.id, " giver ", q.giver, " available ", avail)
	check(early_ok, "after Mike's first shift: Mike's, Cameron's and Shanna's missions open; the others wait until their giver's chapter")
	reset_save(CHAPTERS.slice(0, 4))  # through Mary's parade
	check(c.quest_available(Q.q_world_srt_unity) and not c.quest_available(Q.q_world_cleanville) and not c.quest_available(Q.q_world_unity_wetlands),
		"after Mary's chapter her trail missions open; Tina's and Knox's still wait")
	check(c.quest_locked_reason(Q.q_world_unity_wetlands).contains(Q.q_knox_district.title), "a waiting mission names the chapter it needs: %s" % c.quest_locked_reason(Q.q_world_unity_wetlands))

	reset_save(CHAPTERS)
	c.spawn_npcs()
	var present: Array = CAST.filter(func(id): return c.npcs.has(id))
	check(present.size() == CAST.size(), "after the story all eight stand in town: %s" % [present])
	for id in ["cameron_campbell", "shanna_raines"]:
		var at = c.place(c.npc(id).home)
		var q2 := Vector2(at.x, at.z) if at is Vector3 else Vector2.INF
		check(at is Vector3 and w._poly_at(q2).is_empty() and not w._wet_at(q2) and not w.in_carriageway(q2, 0.5) and c.story_meeting(id).is_finite(),
			"%s's meeting spot %s is open, dry ground off the road" % [id, q2])
	var world_ids: Array = Q.values().filter(func(q): return q.get("world_mission", false)).map(func(q): return q.id)
	var gig_ids: Array = Q.values().filter(func(q): return c.is_gig(q) and not q.get("world_mission", false) and c.quest_reachable(q)).map(func(q): return q.id)
	for l in 3:
		reset_save(CHAPTERS)
		if l > 0: DIFF.set_level(host, l)
		var failed: Array = []
		var paid_ok := true
		for id in world_ids + gig_ids:
			var q: Dictionary = Q[id]
			# chains (the field notes need the pollinators; the e-bike, licences and climbs need First Wheels): finish the prerequisite first
			for r in c.quest_requirements(q):
				if not c.quest_completed(r) and Q.has(r):
					c.start_quest(r)
					var g0 := 0
					while host.save.quests.has(r) and g0 < 12: c.advance(r); g0 += 1
					clear_ui()
			if not c.quest_available(q): failed.append(id + " (not available)"); continue
			c.start_quest(id)
			if not host.save.quests.has(id): failed.append(id + " (did not start)"); continue
			var b0 := int(host.save.bucks)
			var guard := 0
			var n_steps: int = q.steps.size()
			while host.save.quests.has(id) and int(host.save.quests[id].step) < n_steps - 1 and guard < 12:
				c.advance(id); guard += 1
			# the last step: talk to the giver (the real person, in town), through the same path a player takes
			var last: Dictionary = q.steps[-1]
			if host.save.quests.has(id) and last.type == "talk_to":
				if not c.npcs.has(last.npc): failed.append(id + " (giver not in town)")
				c.event("talk_to", str(last.npc))
			elif host.save.quests.has(id):
				c.advance(id)
			clear_ui()
			if host.save.quests.has(id) or not c.quest_completed(id): failed.append(id + " (not completed)"); continue
			if int(host.save.bucks) - b0 != DIFF.bucks(host, int(q.get("reward_bucks", 0)), l): paid_ok = false
		check(failed.is_empty(), "%s: all %d World Missions and %d reachable gigs start and complete (final talk with the real giver)%s" % [DIFF.name(l), world_ids.size(), gig_ids.size(), (" · " + ", ".join(failed)) if not failed.is_empty() else ""])
		check(paid_ok, "%s: each pays its tier's Rabbit Bucks" % DIFF.name(l))
	DIFF.set_level(host, 0)
	host.save.erase("difficulty")

	# the Accept greeting: three offers at most, plus Just chat (photo requests and gifts stay reachable)
	reset_save(["q_mike_pizza"])
	c.spawn_npcs()
	c.open_talk("cameron_campbell")
	var accepts := 0
	var chat := false
	for ch in c.talk.get_children():
		if ch is Button:
			if ch.text.begins_with("Accept: "): accepts += 1
			if ch.text == "Just chat": chat = true
	check(accepts >= 1 and accepts <= 3 and chat, "Cameron's greeting: %d Accept buttons (max 3) and Just chat" % accepts)
	c.close_talk()
	c.open_talk("cameron_campbell", true)
	var tree_line := ""
	for ch in c.talk.get_children(): if ch is Label: tree_line = ch.text; break
	check(tree_line.begins_with("Cameron Campbell:"), "Just chat opens Cameron's own conversation: %s" % tree_line.left(70))
	c.close_talk()

	# ------------------------------------------------------------------ 4. an old save with removed NPCs
	reset_save(["q_mike_pizza", "q_steve_concert", "q_shannon_tour", "q_world_west_end_print"])
	host.save.quests = {"q_world_srt_unity": {"step": 2, "n": 0.0, "v": 36, "tier": 0}, "q_world_furman_echoes": {"step": 5, "n": 0.0, "v": 36}}
	host.save.tracked_world_mission = "q_world_srt_unity"
	host.save.friends = {"kit_morales": {"pts": 130, "lvl": 3}, "devon_pratt": {"pts": 40, "lvl": 1}, "main_st_mike": {"pts": 20, "lvl": 1}}
	host.save.friendships = {"kit_morales": 2, "devon_pratt": 1}
	host.save.friend_items = ["friend_kit_morales_keepsake"]
	host.save.home = {"gifts": {"friend_kit_morales_keepsake": {"id": "friend_kit_morales_keepsake", "name": "Test print", "desc": "A test print of the Reedy.", "kind": "wall", "color": "2f6f8f", "npc": "kit_morales", "npc_name": "Kit Morales", "special": false}}, "owned": {"friend_kit_morales_keepsake": 1}}
	host.save.photo_req = {"open": ["pr_springer"], "taken": ["pr_springer"], "delivered": [], "heard": ["pr_springer"], "tracked": "pr_springer", "since": {}, "rested": {}}
	c._repaired = {}
	var s: Dictionary = c.st()
	check(not s.friends.has("kit_morales") and s.retired_friends.has("kit_morales") and s.friends.has("main_st_mike"), "old save: friendships with removed NPCs are retired, the real ones kept")
	var gift: Dictionary = s.home.gifts.friend_kit_morales_keepsake
	check(not gift.has("npc_name") and not JSON.stringify(gift).contains("Kit"), "old save: a keepsake from a removed NPC stays, without the invented name")
	c.spawn_npcs()
	c.friends.journal_rows()
	c.friends.collection_sections()
	c.photo_requests.refresh()
	var summary: Dictionary = c.active_mission_summary()
	check(summary.get("giver", "") in ["Mary McGowan", "Steve Eager"], "old save: the mission card names a real giver (%s)" % summary.get("giver", ""))
	check(c.npcs.has("mary_mcgowan"), "old save: Mary stands in town for the in-progress trail mission (before her own chapter)")
	check(c.photo_requests.for_npc("cameron_campbell").get("id", "") == "pr_springer", "old save: a taken photo request now goes to Cameron")
	c.event("talk_to", "mary_mcgowan")
	c.event("talk_to", "steve_eager")
	clear_ui()
	check(c.quest_completed("q_world_srt_unity") and c.quest_completed("q_world_furman_echoes"), "old save: the in-progress World Missions finish with their new givers")
	host.world_missions.open_board()
	host.lifestyle.close_panel()

	# ------------------------------------------------------------------ 5. no glasses
	for id in CAST:
		var body: Node3D = c.npc_body(c.npc(id))
		var faces: Array = []
		for g in [body, body.get_meta("lod1") if body.has_meta("lod1") else null]:
			if g == null: continue
			for mi in g.find_children("face_*", "MeshInstance3D", true, false):
				if mi.visible: faces.append(str(mi.name))
		check(not faces.has("face_glasses") and faces.size() == (2 if body.has_meta("lod1") else 1), "%s's built body (LOD0 + LOD1): %s, no glasses" % [id, faces])
		if body.has_meta("lod1"): body.get_meta("lod1").free()
		body.free()
	check(c.npc("steve_eager").get("face", "") == "oval" and c.npc("main_st_mike").has("face") and c.npc("knox_white").has("face"), "Steve's face is set (oval); Mike and Knox no longer get a random face")

	# ------------------------------------------------------------------ 6. Springer Street Tunnel cleanup
	var road = preload("res://content/road_guidance.gd").new()
	road.thread.wait_to_finish()
	var tun: Node3D = w.landmarks["springer_street_tunnel"]
	var inv: Transform3D = tun.global_transform.affine_inverse()
	var spots: Array = []
	var sq: Dictionary = Q.q_world_springer_cleanup
	for sp in sq.steps:
		if sp.get("activity", "") != "cleanup": continue
		var base = c.place(sp.place)
		for o in sp.litter:
			var q2 := Vector2(base.x + float(o[0]), base.z + float(o[1]))
			var why: Array[String] = []
			if not w._poly_at(q2).is_empty(): why.append("building")
			if w._wet_at(q2): why.append("water")
			if w.in_carriageway(q2, 0.3): why.append("road")
			var loc: Vector3 = inv * Vector3(q2.x, 0, q2.y)
			if absf(loc.z) < 21.0: why.append("under the covered span")
			var gy: float = host.ground(q2).y
			if absf(gy - base.y) > 2.5: why.append("%.1f m off the mouth's level" % (gy - base.y))
			var b: int = road.graph.get_closest_point(q2)
			if q2.distance_to(road.points[b]) > 8.0: why.append("%.0f m from the route graph" % q2.distance_to(road.points[b]))
			if not why.is_empty(): spots.append("%s %s: %s" % [sp.place, q2, ", ".join(why)])
	check(spots.is_empty(), "every Springer litter piece is on dry, open trail ground outside the tunnel's covered span%s" % ((" · " + "; ".join(spots)) if not spots.is_empty() else ""))
	var counts: Array = []
	for l in 3:
		host.save.difficulty = l
		counts.append([host.world_missions.cleanup_game.count(sq.steps[0]), host.world_missions.cleanup_game.count(sq.steps[1])])
	host.save.erase("difficulty")
	check(counts == [[4, 5], [5, 6], [6, 7]], "litter by tier (east, west): %s" % [counts])
	check(host.world_missions.cleanup_game.count(Q.q_world_cleanville.steps[0]) == Q.q_world_cleanville.steps[0].litter.size(), "Cleanville keeps its authored litter at every tier")

	print("B39C RESULT %d passed, %d failed" % [passes, failures])
	quit(1 if failures > 0 else 0)
