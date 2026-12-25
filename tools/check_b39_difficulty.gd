extends SceneTree
# b39 DIFFICULTY (docs/CHECKPOINT-b39-difficulty.md): story difficulty Easy / Medium / Hard (game/content/difficulty.gd).
#  1. an old save (no "difficulty" key) is Easy and every value matches 2.17 (places, rewards, lanes, goals, text)
#  2. at every tier every story destination (place / from / to / via / checkpoints) resolves to dry, building-free,
#     level ground inside the map, near the route graph and connected to it; tiered build yards are clear
#  3. rewards scale (Rabbit Bucks, the Ear Keeper's gift) and are paid at the lowest tier a mission was played at
#  4. changing the level mid-mission keeps the active objective where it is
#  5. the downtown -> Unity Park SRT mission: waypoints by tier, trail-first guidance
# Headless:  XDG_DATA_HOME=$(mktemp -d) godot --headless --path game -s res://../tools/check_b39_difficulty.gd
const DIFF = preload("res://content/difficulty.gd")
var failures := 0
var passes := 0
var host: Node
var w: Node
var road
var ears: Node

class Ears extends Node:
	var granted: Array = []
	var gifts: Array = []
	func _ready(): add_to_group("rabbit_ears")
	func grant(id: String):
		if id not in granted: granted.append(id)
	func gift(id: String):
		if id not in gifts: gifts.append(id)
	func count() -> int: return granted.size()
	func max_hops() -> int: return 1

func check(ok: bool, label: String):
	print("B39D ", "PASS " if ok else "FAIL ", label)
	if ok: passes += 1
	else: failures += 1

func _initialize(): call_deferred("run")

func fresh_story_save():
	for k in ["done", "story_completed", "owned", "found", "flags", "cutscenes_seen"]: host.save[k] = []
	host.save.free_play = false
	host.save.quests = {}
	for k in ["mission_lore", "friendships", "difficulty", "place_tiers", "ear_gifts"]: host.save.erase(k)
	host.save.bucks = 0
	host.econ[1] = host.save
	host.content._repaired = {}
	host.content._paid_tier = {}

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

# Dry, building-free, level, in the map, on or near the route graph and connected to `from`.
func spot_ok(key: String, from: Vector2) -> Array:
	var p: Dictionary = DIFF.places().get(key, {})
	if not p.has("xz"): return [false, "no xz"]
	var q := Vector2(float(p.xz[0]), float(p.xz[1]))
	var why: Array[String] = []
	if not preload("res://world/focus.gd").contains(q): why.append("outside map")
	if not w._poly_at(q).is_empty(): why.append("inside a building")
	if w._wet_at(q): why.append("in water")
	var lie: float = w.terrain.normal(q.x, q.y).y
	if w._in_falls(q):   # there one stands on the park's own ground; the land under it is cut away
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

const RTG := preload("res://content/room_to_grow/rules.gd")
# Trees in the paving of Tina's yard or where its people wait and its pieces lie (data only, nothing built).
func yard_trees(c: Vector2) -> Array:
	var out: Array = []
	for batch: Dictionary in [w.forest_data(c, 14.0), w.nature]:
		for id in batch:
			if not batch[id] is Array: continue
			for xf in batch[id]:
				if not xf is Transform3D: continue
				var d := Vector2(xf.origin.x, xf.origin.z) - c
				var low: bool = "fern" in str(id) or "grass" in str(id) or str(id) in w.SHRUBS      # beside the fence they are welcome
				if low: if maxf(absf(d.x), absf(d.y)) < 4.4: out.append([id, d])
				if not low and d.x > -7.2 and d.x < 5.2 and d.y > -7.0 and d.y < 6.4: out.append([id, d])
	return out

func yard_ok(key: String, offset: Vector2) -> Array:
	var p: Dictionary = DIFF.places().get(key, {})
	var c := Vector2(float(p.xz[0]) + offset.x, float(p.xz[1]) + offset.y)
	var bad := 0
	var lo := INF
	var hi := -INF
	for i in range(-4, 5):
		for j in range(-4, 5):
			var q := c + Vector2(i, j) * 1.6
			if not w._poly_at(q).is_empty() or w._wet_at(q) or w.in_carriageway(q, 0.3) or w.terrain.normal(q.x, q.y).y < 0.93: bad += 1
			var y: float = w.ground_y(q)
			lo = minf(lo, y); hi = maxf(hi, y)
	return [bad == 0 and hi - lo < 1.8, bad, hi - lo]

func run():
	load("res://world/env.gd").save_quality("Basic")
	host = load("res://main.tscn").instantiate()
	root.add_child(host)
	await process_frame
	host._offline()
	await process_frame
	host.menus.hide_title()
	host.SAVE = "user://b39_difficulty_fixture.json"
	host.lifestyle.director.set_process(false)
	root.get_node("Events").active = []
	root.get_node("Events").set_process(false)
	var t := Time.get_ticks_msec() + 240000
	while not host.world_ready and Time.get_ticks_msec() < t: await process_frame
	w = host.get_node("World")
	for e in get_nodes_in_group("rabbit_ears"): e.remove_from_group("rabbit_ears")
	ears = Ears.new()
	root.add_child(ears)
	fresh_story_save()
	var c = host.content
	c.zones_enabled = false
	c.spawn_npcs()
	road = preload("res://content/road_guidance.gd").new()
	road.thread.wait_to_finish()
	road.ready = true
	var Q: Dictionary = c.data.quests

	# ------------------------------------------------------------------ 1. old save = Easy = 2.17
	check(not host.save.has("difficulty") and DIFF.level(host) == 0 and DIFF.name(DIFF.level(host)) == "Easy", "a save without the key is Easy")
	check(DIFF.lanes(host) == 3 and DIFF.reward_mult(host) == 1.0 and DIFF.distance_mult(host) == 1.0, "Easy: 3 lanes, x1 rewards, x1 distance")
	check(is_equal_approx(DIFF.concert_pass_ratio(host), 0.4), "Easy rhythm goal is 2.17's (40%)")
	check(DIFF.batting_contacts(host) == 4 and is_inf(DIFF.time_limit(host, 450.0)) and DIFF.score_target(host, 1200) == 1200 and DIFF.race_speed(host, 7.4) == 7.4, "Easy batting 4, unlimited time, unchanged trick targets and race pace")
	var all_same := true
	for q in Q.values():
		if DIFF.bucks(host, int(q.get("reward_bucks", 0))) != int(q.get("reward_bucks", 0)): all_same = false
	check(all_same, "Easy pays every quest's 2.17 reward_bucks")
	var p5 = c.place("story:pizza_5")
	check(p5 is Vector3 and Vector2(p5.x, p5.z).distance_to(Vector2(-321, 905)) < 0.5, "Easy pizza goes to 5 McHan St (%s)" % [p5])
	check(c._name("story:daycare_mchan") == "Alta Vista neighborhood daycare", "Easy daycare is the Alta Vista house")
	var line: String = Q.q_mike_pizza.completed_line
	check(c.completed_line("q_mike_pizza") == line and DIFF.text(host, "One pizza to 5 McHan Street, plus 400 Rabbit Bucks.", ["q_mike_pizza"]) == "One pizza to 5 McHan Street, plus 400 Rabbit Bucks.", "Easy text is unchanged")
	# b93: tiered() always hands back a copy; on Easy that copy must equal Knox's authored steps (nothing re-tuned), and
	# the finale is untimed (district/jobs/: the jobs scale with the level, no mission clock or car-hit retry).
	var knox_same := true
	for sp in Q.q_knox_district.steps: knox_same = knox_same and host.world_missions.tiered(sp) == sp
	check(knox_same and Q.q_knox_district.get("untimed", false), "Easy steps are Knox's authored steps (no tiered changes); the finale is untimed")
	check(c.victory_entry("q_mike_pizza").bucks == 400, "Easy victory card shows 400")

	# ------------------------------------------------------------------ 2. every destination, every tier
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
					# every destination resolves on the map at every tier
					var at = c.story_places.get(tk, {})
					if at.is_empty() or c.place("story:" + k) == null: bad.append("%s/%s: does not resolve" % [q.id, tk]); continue
					# b39-authored places (tier alternates, the SRT mission) get the strict ground test; the 2.17 places
					# (landmark decks, Furman campus paths off the street graph) were placed and checked in their rounds
					if not (DIFF.has_tiers(k) or k.begins_with("srt_")): continue
					strict += 1
					var start := from
					if not start.is_finite():
						var p0: Dictionary = DIFF.places().get(tk, {})
						start = Vector2(float(p0.xz[0]), float(p0.xz[1])) if p0.has("xz") else Vector2.ZERO
					var r := spot_ok(tk, start)
					if not r[0]: bad.append("%s/%s: %s" % [q.id, tk, r[1]])
		check(bad.is_empty() and strict > 0, "%s: all %d story destinations resolve; the %d b39 ones are dry, clear, level and connected%s" % [DIFF.name(l), count, strict, (" · " + "; ".join(bad)) if not bad.is_empty() else ""])
	# tiered alternates: farther, and the build yard is clear
	var easy_pizza: float = spot_ok("pizza_5", origins.q_mike_pizza)[2]
	# b93 Room to Grow: each tier's kit run (its yard to its own play space) is a 700-900 m street ride, and Hard's is
	# not shorter than Easy's by accident.
	var kit_easy := 0.0
	for l in [0, 1, 2]:
		var yk0 := DIFF.tier_key(host, "daycare_mchan", l)
		var off: Vector2 = RTG.yard_offset(Q.q_tima_daycare.steps[0], yk0)
		var y0: Dictionary = DIFF.places().get(yk0, {})
		var yard_c := Vector2(float(y0.xz[0]), float(y0.xz[1])) + off
		w.terrain.stream(yard_c); w.stream_focus = yard_c; w.stream([yard_c])
		for i in 240: await process_frame      # some trees are known only once the ground there has loaded
		var rooted := yard_trees(yard_c)
		check(rooted.is_empty(), "%s: no tree stands in the play yard at %s %s" % [DIFF.name(l), yk0, rooted])
		var sk := DIFF.tier_key(host, "rtg_play_space", l)
		var kr: Array = spot_ok(sk, yard_c)
		if l == 0: kit_easy = float(kr[2])
		check(kr[0] and float(kr[2]) >= 700.0 and float(kr[2]) <= 900.0 and (l < 2 or float(kr[2]) >= kit_easy), "%s: kit run %s -> %s is %.0f m by street (Easy %.0f)%s" % [DIFF.name(l), yk0, sk, float(kr[2]), kit_easy, "" if kr[0] else " · " + str(kr[1])])
	for l in [1, 2]:
		var pk := DIFF.tier_key(host, "pizza_5", l)
		var yk := DIFF.tier_key(host, "daycare_mchan", l)
		var pl: float = spot_ok(pk, origins.q_mike_pizza)[2]
		check(absf(pl - easy_pizza) < 0.5, "%s: pizza %s %.0f m (Easy %.0f)" % [DIFF.name(l), pk, pl, easy_pizza])
		var yard := yard_ok(yk, RTG.yard_offset(Q.q_tima_daycare.steps[0], yk))
		check(yard[0], "%s: the play-yard grid at %s is open, dry and level (bad %d, rise %.2f m)" % [DIFF.name(l), yk, yard[1], yard[2]])

	# ------------------------------------------------------------------ 3. rewards
	fresh_story_save()
	DIFF.set_level(host, 2)
	check(DIFF.level(host) == 2 and host.save.difficulty == 2 and DIFF.lanes(host) == 4, "set_level(Hard) writes the save; 4 lanes")
	check(DIFF.batting_contacts(host) == 6 and DIFF.time_limit(host, 450.0) < 450.0 and DIFF.score_target(host, 1200) > 1200, "Hard: 6 contacts, tighter limit, higher trick target")
	check(DIFF.text(host, "One pizza to 5 McHan Street, plus 400 Rabbit Bucks.", ["q_mike_pizza"]) == "One pizza to 5 McHan Street, plus 600 Rabbit Bucks.", "Hard keeps the nearby address and increases pay")
	var b0 := int(host.save.bucks)
	finish_quest("q_mike_pizza")
	clear_ui()
	check(int(host.save.bucks) - b0 == 600, "Hard pays 1.5x for Mike's pizza (+%d)" % (int(host.save.bucks) - b0))
	check(c.victory_entry("q_mike_pizza").bucks == 600 and c.victory_entry("q_mike_pizza").difficulty == "Hard", "Hard victory card: 600, Hard")
	for id in ["q_ty_trail_connections"]:  # 2.61.x: Ty and Calin's one chapter comes before Steve's
		if Q.has(id): finish_quest(id); clear_ui()
	finish_quest("q_steve_concert")
	clear_ui()
	check("q_steve_concert" in ears.gifts and "q_steve_concert" in ears.granted, "Hard: Steve's chapter brings its ear and the Ear Keeper's gift")
	DIFF.set_level(host, 1)
	finish_quest("q_shannon_tour")
	clear_ui()
	check("q_shannon_tour" in ears.gifts, "Medium: Shannon's chapter brings the Ear Keeper's gift")
	var total_easy := 0
	var total_hard := 0
	for q in Q.values():
		total_easy += int(q.get("reward_bucks", 0))
		total_hard += DIFF.bucks(host, int(q.get("reward_bucks", 0)), 2)
	check(total_hard <= total_easy * 1.55 and total_hard >= total_easy * 1.45, "Hard total mission pay %d vs Easy %d (about 1.5x)" % [total_hard, total_easy])

	# ------------------------------------------------------------------ 4. mid-mission change
	fresh_story_save()
	finish_quest("q_mike_pizza"); clear_ui()
	for id in ["q_ty_trail_connections"]:  # 2.61.x: Ty and Calin's one chapter comes before Steve's
		if Q.has(id): finish_quest(id); clear_ui()
	finish_quest("q_steve_concert"); clear_ui()
	finish_quest("q_shannon_tour"); clear_ui()
	finish_quest("q_mary_parade"); clear_ui()
	check(DIFF.level(host) == 0, "Easy run")
	c.start_quest("q_tima_daycare")
	check(host.save.quests.has("q_tima_daycare"), "Tina's chapter starts after Mary's")
	var yard_easy = c.place("story:daycare_mchan")
	DIFF.set_level(host, 2)
	var yard_after = c.place("story:daycare_mchan")
	check(yard_easy is Vector3 and yard_after is Vector3 and yard_easy.distance_to(yard_after) < 0.5, "the active play-yard step stays at Alta Vista after switching to Hard")
	check(int(host.save.quests.q_tima_daycare.tier) == 0, "the mission remembers it was played on Easy")
	c.advance("q_tima_daycare")  # b93: yard raised -> kit run (content/room_to_grow/)
	check(str(host.save.quests.q_tima_daycare.step) == "1" and c.deliver_target("q_tima_daycare") == "story:daycare_mchan" and c.room_to_grow.yard_center().distance_to(c.place("story:daycare_mchan")) < 40.0, "the kit run starts from the yard that was built")
	var b1 := int(host.save.bucks)
	finish_quest("q_tima_daycare"); clear_ui()
	check(int(host.save.bucks) - b1 == int(Q.q_tima_daycare.reward_bucks), "switched to Hard mid-mission: paid at Easy (+%d)" % (int(host.save.bucks) - b1))
	var after_done = c.place("story:daycare_mchan")
	check(after_done is Vector3 and after_done.distance_to(yard_easy) < 0.5, "the finished play yard stays where it was built")
	# a fresh Hard start, then down to Easy mid-step: still the Hard place, Easy pay
	fresh_story_save()
	DIFF.set_level(host, 2)
	c.start_quest("q_mike_pizza")
	var hard_drop = c.place("story:pizza_5")
	DIFF.set_level(host, 0)
	check(hard_drop is Vector3 and c.place("story:pizza_5").distance_to(hard_drop) < 0.5 and c._name("story:pizza_5").begins_with("5 McHan"), "Hard pizza stop stays put after switching to Easy mid-step")
	var b2 := int(host.save.bucks)
	finish_quest("q_mike_pizza"); clear_ui()
	check(int(host.save.bucks) - b2 == 400, "lowered to Easy mid-mission: paid at Easy (+%d)" % (int(host.save.bucks) - b2))

	# ------------------------------------------------------------------ 5. downtown -> Unity on the SRT
	var srt: Dictionary = Q.get("q_world_srt_unity", {})
	check(not srt.is_empty() and srt.get("world_mission", false) and srt.steps[0].get("guide", "") == "trail", "the SRT mission exists, a world mission with trail guidance")
	if not srt.is_empty():
		for l in 3:
			fresh_story_save()
			finish_quest("q_mike_pizza"); clear_ui()
			for ch in ["q_steve_concert", "q_shannon_tour", "q_mary_parade"]:  # b39 CAST: the SRT ride is Mary's; it opens after her chapter
				host.save.done.append(ch)
				host.save.story_completed.append(ch)
			DIFF.set_level(host, l)
			c.start_quest("q_world_srt_unity")
			var s = host.save.quests.q_world_srt_unity
			check(c.deliver_target("q_world_srt_unity") == "story:srt_falls_trailhead", "%s: starts at the Falls Park trailhead" % DIFF.name(l))
			var stops: Array = []
			var p = host.me()
			var guard := 0
			while host.save.quests.has("q_world_srt_unity") and int(s.step) == 0 and guard < 8:
				var tgt: String = c.deliver_target("q_world_srt_unity")
				stops.append(tgt.trim_prefix("story:"))
				var at = c.place(tgt)
				var from := Vector2(-40, 49) if stops.size() == 1 else Vector2.INF
				if stops.size() > 1:
					var prev = c.place("story:" + stops[-2])
					from = Vector2(prev.x, prev.z)
				road._solve(from, Vector2(at.x, at.z))
				if stops.size() > 1:
					var on := 0.0
					var all := 0.0
					for i in range(1, road.path_ids.size()):
						var seg: float = road.points[road.path_ids[i - 1]].distance_to(road.points[road.path_ids[i]])
						all += seg
						if str(road.names[road.streets.get(Vector2i(road.path_ids[i - 1], road.path_ids[i]), 0)]) in road.TRAIL_NAMES: on += seg
					check(road.on_trail and all > 0.0 and on / all > 0.85, "%s: leg to %s follows the SRT (%.0f of %.0f m on the trail)" % [DIFF.name(l), stops[-1], on, all])
				p.global_position = at + Vector3.UP * 0.2
				c.last_pos = null
				c._quest_tick(p, 0.016)
				guard += 1
			var want := ["srt_falls_trailhead", "srt_academy_crossing", "srt_hudson_crossing", "srt_unity_meetup"]
			if l == 0: want = ["srt_falls_trailhead", "srt_unity_meetup"]
			elif l == 1: want = ["srt_falls_trailhead", "srt_academy_crossing", "srt_unity_meetup"]
			check(stops == want, "%s: stops %s" % [DIFF.name(l), stops])
			check(int(s.step) == 1, "%s: the banner is delivered (next: the Honor Tower photo)" % DIFF.name(l))
			var b3 := int(host.save.bucks)
			finish_quest("q_world_srt_unity"); clear_ui()
			check(int(host.save.bucks) - b3 == DIFF.bucks(host, int(srt.reward_bucks), l), "%s: pays %d" % [DIFF.name(l), int(host.save.bucks) - b3])
		check(not c.prefers_trail(Vector2(-321, 905)), "ordinary goals keep street routing")

	print("B39D RESULT %d passed, %d failed" % [passes, failures])
	if is_instance_valid(road): road.shutdown()
	quit(1 if failures > 0 else 0)
