extends RefCounted
# Difficulty (game/content/difficulty.gd), from check_b39_difficulty.gd: an old save is Easy with 2.17's values; at
# every tier every story destination resolves, and the b39 tiered places are dry, building-free, level, in the map and
# connected to the route graph; rewards scale x1.5 on Hard; a mid-mission change keeps the active place and the pay tier;
# the SRT World Mission's stops per tier.

const DIFF := preload("res://content/difficulty.gd")
var s
var host: Node
var c
var w
var road

func spot_ok(key: String, from: Vector2) -> Array:
	var p: Dictionary = DIFF.places().get(key, {})
	if not p.has("xz"): return [false, "no xz", 0.0]
	var q := Vector2(float(p.xz[0]), float(p.xz[1]))
	if s.broke("dry") and key.begins_with("pizza_5"): q = Vector2(90000, 90000)  # fault injection: far outside the map
	var why: Array[String] = []
	if not preload("res://world/focus.gd").contains(q): why.append("outside map")
	if not w._poly_at(q).is_empty(): why.append("inside a building")
	if w._wet_at(q): why.append("in water")
	var lie: float = w.terrain.normal(q.x, q.y).y
	if w._in_falls(q):   # there one stands on the park's own ground; the land under it is cut away (same rule as check_b39_difficulty)
		var slope := Vector2(w.ground_y(q + Vector2.RIGHT) - w.ground_y(q + Vector2.LEFT), w.ground_y(q + Vector2.DOWN) - w.ground_y(q + Vector2.UP)) * 0.5
		lie = 1.0 / sqrt(1.0 + slope.length_squared())
	if lie < 0.9: why.append("steep")
	if not is_finite(w.ground_y(q)): why.append("no ground")
	var b: int = road.graph.get_closest_point(q)
	if q.distance_to(road.points[b]) > 50.0: why.append("%.0f m from the route graph" % q.distance_to(road.points[b]))
	var a: int = road.graph.get_closest_point(from)
	var ids: PackedInt64Array = road.graph.get_id_path(a, b)
	var L := 0.0
	for i in range(1, ids.size()): L += road.points[ids[i - 1]].distance_to(road.points[ids[i]])
	if ids.is_empty() and a != b: why.append("not connected")
	return [why.is_empty(), ", ".join(why), L]

func run(smoke) -> void:
	s = smoke
	host = s.host
	c = s.c
	w = s.w
	s.stub_ears()
	s.fresh_story_save()
	road = preload("res://content/road_guidance.gd").new()
	road.thread.wait_to_finish()
	road.ready = true
	var Q: Dictionary = c.data.quests
	# 1. old save = Easy = 2.17
	s.check(not host.save.has("difficulty") and DIFF.level(host) == 0 and DIFF.name(0) == "Easy" and DIFF.name(1) == "Medium" and DIFF.name(2) == "Hard", "a save without the key is Easy; names Easy / Medium / Hard")
	s.check(DIFF.lanes(host) == 3 and DIFF.reward_mult(host) == 1.0 and DIFF.distance_mult(host) == 1.0 and is_equal_approx(DIFF.concert_pass_ratio(host), 0.4),
		"Easy: 3 lanes, x1 rewards and distance, gentle rhythm goals (40% / 55%)")
	s.check(DIFF.batting_contacts(host) == 4 and is_inf(DIFF.time_limit(host, 450.0)) and DIFF.score_target(host, 1200) == 1200, "Easy batting, unlimited time and unchanged trick targets")
	var p5 = c.place("story:pizza_5")
	s.check(p5 is Vector3 and Vector2(p5.x, p5.z).distance_to(Vector2(-321, 905)) < 0.5 and c.victory_entry("q_mike_pizza").bucks == 400, "Easy pizza goes to 5 McHan St and pays 400")
	for l in [1, 2]:
		DIFF.set_level(host, l)
		s.check(DIFF.level(host) == l and int(host.save.difficulty) == l and DIFF.lanes(host) == [3,4,4][l], "set_level(%s) writes the save; %d lanes" % [DIFF.name(l), [3,4,4][l]])
	s.check(DIFF.batting_contacts(host) == 6 and DIFF.time_limit(host, 450.0) < 450.0 and DIFF.score_target(host, 1200) > 1200, "Hard: 6 contacts, tighter limit, higher trick target")
	s.fresh_story_save()
	# 2. every destination, every tier
	var origins := {"q_mike_pizza": Vector2(36, -210), "q_tima_daycare": Vector2(-108, -151)}
	for l in 3:
		var bad: Array = []
		var count := 0
		var strict := 0
		for q in Q.values():
			if not q.get("story", false): continue
			var from: Vector2 = origins.get(q.id, Vector2.INF)
			for sp in q.steps:
				var keys: Array = []
				for k in ["place", "from", "to"]:
					if sp.get(k) is String and str(sp[k]).begins_with("story:"): keys.append(str(sp[k]).trim_prefix("story:"))
				for v in sp.get("via", []):
					if int(v.get("min_level", 0)) <= l: keys.append(str(v.place).trim_prefix("story:"))
				for cp in sp.get("checkpoints", []): keys.append(str(cp.place).trim_prefix("story:"))
				for k in keys:
					var tk := DIFF.tier_key(host, k, l)
					count += 1
					if c.story_places.get(tk, {}).is_empty() or c.place("story:" + k) == null:
						bad.append("%s/%s: does not resolve" % [q.id, tk])
						continue
					if not (DIFF.has_tiers(k) or k.begins_with("srt_")): continue
					strict += 1
					var start := from
					if not start.is_finite():
						var p0: Dictionary = DIFF.places().get(tk, {})
						start = Vector2(float(p0.xz[0]), float(p0.xz[1])) if p0.has("xz") else Vector2.ZERO
					var r := spot_ok(tk, start)
					if not r[0]: bad.append("%s/%s: %s" % [q.id, tk, r[1]])
		s.check(bad.is_empty() and strict > 0, "%s: all %d story destinations resolve; the %d tiered ones are dry, clear, level and connected%s" % [DIFF.name(l), count, strict, s.list(bad)])
	var last_p: float = spot_ok("pizza_5", origins.q_mike_pizza)[2]
	for l in [1, 2]:
		var pl: float = spot_ok(DIFF.tier_key(host, "pizza_5", l), origins.q_mike_pizza)[2]
		s.check(absf(pl - last_p) < 0.5, "%s pizza stop stays nearby (%.0f m vs %.0f m)" % [DIFF.name(l), pl, last_p])
		last_p = pl
	# b93 Room to Grow: every tier's kit run (yard to its own play space) is a 700-900 m street ride
	var kits: Array = []
	for l in 3:
		var y0: Dictionary = DIFF.places().get(DIFF.tier_key(host, "daycare_mchan", l), {})
		var off: Array = Q.q_tima_daycare.steps[0].offset
		kits.append(float(spot_ok(DIFF.tier_key(host, "rtg_play_space", l), Vector2(float(y0.xz[0]) + float(off[0]), float(y0.xz[1]) + float(off[1])))[2]))
	s.check(kits.all(func(m): return m >= 700.0 and m <= 900.0) and kits[2] >= kits[0], "Room to Grow kit runs are 700-900 m on every tier: %s" % [kits.map(func(m): return roundi(m))])
	# 3. rewards
	s.fresh_story_save()
	DIFF.set_level(host, 2)
	var b0 := int(host.save.bucks)
	s.finish_quest("q_mike_pizza")
	s.clear_ui()
	s.check(int(host.save.bucks) - b0 == 600, "Hard pays 1.5x for Mike's pizza (+%d)" % (int(host.save.bucks) - b0))
	var te := 0
	var th := 0
	for q in Q.values():
		te += int(q.get("reward_bucks", 0))
		th += DIFF.bucks(host, int(q.get("reward_bucks", 0)), 2)
	s.check(th >= te * 1.45 and th <= te * 1.55, "Hard total mission pay %d vs Easy %d (about 1.5x)" % [th, te])
	# 4. a mid-mission change keeps the active place and pays at the tier it started on
	s.fresh_story_save()
	DIFF.set_level(host, 2)
	c.start_quest("q_mike_pizza")
	var hard_drop = c.place("story:pizza_5")
	DIFF.set_level(host, 0)
	s.check(hard_drop is Vector3 and c.place("story:pizza_5").distance_to(hard_drop) < 0.5, "the Hard pizza stop stays put after switching to Easy mid-step")
	var b2 := int(host.save.bucks)
	s.finish_quest("q_mike_pizza")
	s.clear_ui()
	s.check(int(host.save.bucks) - b2 == 400, "lowered to Easy mid-mission: paid at Easy (+%d)" % (int(host.save.bucks) - b2))
	# 5. the SRT World Mission's stops by tier
	if Q.has("q_world_srt_unity"):
		for l in 3:
			s.fresh_story_save()
			s.finish_quest("q_mike_pizza")
			s.clear_ui()
			for ch in ["q_steve_concert", "q_shannon_tour", "q_mary_parade"]:
				host.save.done.append(ch)
				host.save.story_completed.append(ch)
			DIFF.set_level(host, l)
			c.start_quest("q_world_srt_unity")
			var st = host.save.quests.get("q_world_srt_unity", {})
			var stops: Array = []
			var guard := 0
			while host.save.quests.has("q_world_srt_unity") and int(st.step) == 0 and guard < 8:
				var tgt: String = c.deliver_target("q_world_srt_unity")
				stops.append(tgt.trim_prefix("story:"))
				host.me().global_position = c.place(tgt) + Vector3.UP * 0.2
				c.last_pos = null
				c._quest_tick(host.me(), 0.016)
				guard += 1
			var want: Array = [["srt_falls_trailhead", "srt_unity_meetup"], ["srt_falls_trailhead", "srt_academy_crossing", "srt_unity_meetup"],
				["srt_falls_trailhead", "srt_academy_crossing", "srt_hudson_crossing", "srt_unity_meetup"]][l]
			s.check(stops == want, "%s SRT ride stops %s" % [DIFF.name(l), stops])
			s.finish_quest("q_world_srt_unity")
			s.clear_ui()
	else:
		s.check(false, "q_world_srt_unity exists")
	s.fresh_story_save()
	if is_instance_valid(road) and road.has_method("shutdown"): road.shutdown()
