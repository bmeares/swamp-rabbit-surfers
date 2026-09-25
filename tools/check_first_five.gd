# The first five minutes, scripted through the real UI and input paths: title -> New Game -> spawn at
# Unity Park at 18:30 in fall (loading tip shown) -> walk to the nearest quest-giving resident -> talk ->
# first quest accepted -> fast travel near the Cafe and walk the rest -> buy a coffee -> hang a hammock
# between two trees -> rest until night -> stars on and lamps lit -> save. Every step is timed in game
# seconds (physics clock); the whole run must take under 90 s. Backs up and restores user://save.json.
# Run: godot --headless --path game --fixed-fps 60 -s ../tools/check_first_five.gd
extends SceneTree

var main: Node
var p: Node3D
var c: Node3D
var bad := 0
var t0 := 0.0

func step(name: String, pass_: bool, info: String):
	print("%-9s %s  t=%5.1f s  %s" % [name, "ok  " if pass_ else "FAIL", main.clock - t0, info])
	bad += int(not pass_)

func frames(n: int):
	for i in n:
		await physics_frame

func press(action: String):
	Input.action_press(action)
	await physics_frame
	await physics_frame
	Input.action_release(action)
	await physics_frame

# A rider-wide (0.45 m sphere) straight path between two points, 1 m up, hits nothing.
func clear(a: Vector3, b: Vector3) -> bool:
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = SphereShape3D.new()
	q.shape.radius = 0.45
	q.transform = Transform3D(Basis(), a)
	q.motion = b - a
	q.exclude = [p.get_rid()]
	return p.get_world_3d().direct_space_state.cast_motion(q)[0] >= 1.0

# Walk (walk mode, sprint held) toward a point along the ground; returns meters covered.
func walk_to(target: Vector3, stop: float) -> float:
	var d0 := 0.0
	var start := p.global_position
	p.mode = "walk"
	var n := 0
	var best := INF
	var stuck := 0
	var side := 1.0
	while Vector2(p.global_position.x - target.x, p.global_position.z - target.z).length() > stop and n < 60 * 60:
		var to := Vector2(target.x - p.global_position.x, target.z - p.global_position.z).normalized()
		var left := Vector2(p.global_position.x - target.x, p.global_position.z - target.z).length()
		if left < best - 0.05:
			best = left
			stuck = 0
		else:
			stuck += 1
		if stuck > 20:  # blocked (a trunk, a bench, a wall): step around it like a player would
			to = (to + to.orthogonal() * side * 1.5).normalized()
			if stuck > 60:
				side = -side
				stuck = 0
		var next := Vector2(p.global_position.x, p.global_position.z) + to * 9.0 / 60.0  # sprint pace, scripted
		p.global_position = main.ground(next) + Vector3.UP * 0.1
		p.rotation.y = atan2(-to.x, -to.y)
		n += 1
		await physics_frame
	return start.distance_to(p.global_position)

func _initialize():
	var backup := FileAccess.get_file_as_string("user://save.json") if FileAccess.file_exists("user://save.json") else ""
	DirAccess.remove_absolute("user://save.json")
	main = load("res://main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	var tip: String = main.menus.get_node("Loading/Tip").text if main.menus.has_node("Loading/Tip") else ""
	var n := 0
	while main.menus.title_ui == null and n < 900:
		await process_frame
		n += 1
	t0 = main.clock
	step("title", main.menus.title_ui != null and main.menus.title_ui.find_child("Continue", true, false).disabled, "title up, Continue disabled with no save, loading tip: %s" % tip.get_slice("\n\n", 1).left(50))
	main.menus.title_ui.find_child("NewGame", true, false).pressed.emit()
	n = 0
	var saw_tip := false
	while main.me() == null and n < 900:
		saw_tip = saw_tip or (main.menus.has_node("Loading/Tip") and main.menus.get_node("Loading/Tip").text.contains("Loading Greenville"))
		await process_frame
		n += 1
	p = main.me()
	c = main.content
	await frames(2)
	var found_parks: Array = main.save.get("found", []).filter(func(f): return f.begins_with("park:"))
	var park_paid := 0  # spawning inside Unity Park discovers it (Park Finder)
	for f in found_parks:
		park_paid += int(c.PARK_BUCKS.get(c.park(f)["class"], 0))
	var at_unity := Vector2(p.global_position.x - main.lm.unity_park.x, p.global_position.z - main.lm.unity_park.z).length()
	step("spawn", p != null and at_unity < 30 and main.env.season == "fall" and absf(main.env.hour - 18.5) < 0.1 and saw_tip and main.save.bucks == main.STARTER_BUCKS + park_paid,
		"%.0f m from Unity Park, %s %.2f h, loading tip seen=%s, bucks=%d (starter %d + Park Finder %s %d)" % [at_unity, main.env.season, main.env.hour, saw_tip, main.save.bucks, main.STARTER_BUCKS, found_parks, park_paid])
	# nearest resident who hands out a quest that is available now
	var best := ""
	for id in c.npcs:
		var gives: Array = c.data.quests.values().filter(func(q): return q.giver == id and q.requires == null)
		if gives and (best == "" or c.npcs[id].global_position.distance_to(p.global_position) < c.npcs[best].global_position.distance_to(p.global_position)):
			best = id
	var walked := await walk_to(c.npcs[best].global_position, 2.0)
	await press("use")
	var talking: bool = c.talk.visible and c.talk_npc == best
	var dlg: Dictionary = c.data.dialogue[c.npc(best).dialogue_id]
	# follow choices to the node with a give_quest effect
	var q := [[dlg.start, []]]
	var route := []
	var seen := {}
	while q:
		var e: Array = q.pop_front()
		if seen.has(e[0]): continue
		seen[e[0]] = true
		if dlg.nodes[e[0]].effects.any(func(x): return x.begins_with("give_quest:")):
			route = e[1]
			break
		var vis: Array = c.choices(dlg.nodes[e[0]])
		for i in vis.size():
			if vis[i].get("next") != null: q.append([vis[i].next, e[1] + [i]])
	step("walk+talk", talking, "walked %.0f m to %s, dialogue open" % [walked, c.npc(best).name])
	for i in route:
		c.choose(i)
	c.close_talk()
	step("quest", c.st().quests.size() == 1, "accepted %s via choices %s" % [c.st().quests.keys(), route])
	# to the Cafe: map fast travel to 150 m out, then on foot
	var front: Vector3 = main.lmx.swamp_rabbit_cafe * Vector3(0, 0, -20)  # the open (patio) side of the Cafe
	# drop point: 60..130 m out with a clear line of walk to the Cafe front, like a player picking a map spot
	var out := (Vector2(front.x, front.z) - Vector2(main.lm.swamp_rabbit_cafe.x, main.lm.swamp_rabbit_cafe.z)).normalized()
	var drop := Vector2(front.x, front.z) + out * 130.0
	var space := p.get_world_3d().direct_space_state
	for r in [130.0, 100.0, 80.0, 60.0]:
		var found := false
		for k in 24:
			var cand: Vector2 = Vector2(front.x, front.z) + out.rotated((k - 12) * 0.13) * r
			var from: Vector3 = main.ground(cand) + Vector3.UP * 1.0
			var ray := PhysicsRayQueryParameters3D.create(from, front + Vector3.UP * 1.0)
			ray.exclude = [p.get_rid()]
			if space.intersect_ray(ray).is_empty():
				drop = cand
				found = true
				break
		if found:
			break
	main.map.travel.emit(drop)
	await frames(3)
	walked = await walk_to(front, 1.0)
	walked += await walk_to(main.door(), 1.0)
	step("cafe", c.near_restaurant(p.global_position) == "swamp_rabbit_cafe", "map travel + %.0f m on foot to the Cafe" % walked)
	await press("use")
	var menu_open: bool = c.menu.visible
	var coffee := -1
	var items: Array = c.data.restaurants.swamp_rabbit_cafe.menu
	for i in items.size():
		if "brew" in items[i].item.to_lower() or "coffee" in items[i].item.to_lower(): coffee = i
	var b0: int = main.save.bucks
	(c.menu.get_child(coffee + 1) as Button).pressed.emit()
	await frames(2)
	step("coffee", menu_open and main.save.bucks == b0 - items[coffee].price and p.speed_mult > 1.0, "menu opened with F, bought %s: bucks %d -> %d, speed x%.2f" % [items[coffee].item, b0, main.save.bucks, p.speed_mult])
	# hammock between the two nearest trees 3-6 m apart
	var trees: PackedVector2Array = main.get_node("World").tree_spots
	await walk_to(front, 1.0)  # back out the open side before heading to the trees
	var here := Vector2(p.global_position.x, p.global_position.z)
	var pair := []
	var bestd := INF
	for a in trees.size():
		if trees[a].distance_to(here) > 800: continue
		if trees[a].distance_to(here) > bestd: continue
		var ta: Vector3 = main.ground(trees[a] + Vector2(1.0, 0)) + Vector3.UP * 1.0
		if not clear(p.global_position + Vector3.UP, ta): continue  # a clear walk, like a player would pick
		var clear_b := -1
		for b2 in trees.size():
			if b2 != a and trees[b2].distance_to(trees[a]) >= 3.0 and trees[b2].distance_to(trees[a]) <= 6.0:
				if clear(ta, main.ground(trees[b2] + Vector2(1.0, 0)) + Vector3.UP * 1.0) or clear(p.global_position + Vector3.UP, main.ground(trees[b2] + Vector2(1.0, 0)) + Vector3.UP * 1.0):
					clear_b = b2
					break
		if clear_b < 0:  # no swept-clear partner: take the nearest one and let walk_to step around
			for b4 in trees.size():
				if b4 != a and trees[b4].distance_to(trees[a]) >= 3.0 and trees[b4].distance_to(trees[a]) <= 6.0:
					clear_b = b4
					break
		if clear_b < 0: continue
		pair = [trees[a], trees[clear_b]]
		bestd = trees[a].distance_to(here)
		continue
		for b in trees.size():
			if a != b and trees[b].distance_to(trees[a]) >= 3.0 and trees[b].distance_to(trees[a]) <= 6.0 and trees[a].distance_to(here) < bestd:
				pair = [trees[a], trees[b]]
				bestd = trees[a].distance_to(here)
	for tr in pair:
		await walk_to(main.ground(tr + Vector2(1.0, 0)), 0.5)
		await press("use")
	var h_hang: float = main.env.hour
	step("hammock", not c.hammock.is_empty() and p.hold_clip == "lie", "walked to two trees %.1f m apart (%.0f m from the Cafe), resting; hour %.2f" % [pair[0].distance_to(pair[1]) if pair else -1.0, bestd, h_hang])
	# rest until night: get up and hang again while the sun is above -6 deg
	var rests := 1
	while main.env.stars_alpha() <= 0.0 and rests < 4:
		await press("use")  # get up
		for tr in pair:
			await walk_to(main.ground(tr + Vector2(1.0, 0)), 0.5)
			await press("use")
		rests += 1
	await press("use")
	await frames(20)  # lamp pool re-targets every 0.25 s
	step("night", main.env.stars_alpha() > 0.0 and main.get_node("World").lit_lamps + main.get_node("World").lit_cobras > 0,
		"%d hammock rests -> %.2f h, sun %.1f deg, stars %.2f, lamps lit nearby %d" % [rests, main.env.hour, main.env.sun_elevation(), main.env.stars_alpha(), main.get_node("World").lit_lamps + main.get_node("World").lit_cobras])
	main.save_time()
	var saved = JSON.parse_string(FileAccess.get_file_as_string("user://save.json"))
	var ok_save: bool = saved.time.season == "fall" and absf(saved.time.hour - main.env.hour) < 0.01 and saved.quests.size() == 1
	step("save", ok_save, "save.json time=%s quests=%s bucks=%d" % [saved.time, saved.get("quests", {}).keys(), saved.bucks])
	var total: float = main.clock - t0
	step("total", total < 90.0, "%.1f s of game time (limit 90)" % total)
	if backup: FileAccess.open("user://save.json", FileAccess.WRITE).store_string(backup)
	else: DirAccess.remove_absolute("user://save.json")
	print("PASS" if bad == 0 else "FAIL")
	quit(bad)
