extends SceneTree
# b36: Crowd.set_exclusion_zone / exclusion_zones (DISTRICT, "no NPCs walking through Knox's meeting"): while a zone is
# active no ambient agent is inside it (spawn, census and walkers), no traffic car shows inside it and traffic treats it
# as closed; turned off, people come back.
# Run: XDG_DATA_HOME=$(mktemp -d) godot --headless --path game --fixed-fps 60 -s res://../tools/check_b36_crowd_zones.gd
var failures := 0
func check(ok: bool, label: String):
	print("ZONES ", "PASS " if ok else "FAIL ", label)
	failures += int(not ok)

func _initialize(): call_deferred("run")

func inside(c: Node, at: Vector2, r: float) -> int:
	return c.agents.filter(func(a): return not a.dead and a.xz.distance_to(at) < r).size()

func run():
	var host = load("res://main.tscn").instantiate()
	root.add_child(host)
	await process_frame
	host._offline()
	await process_frame
	if host.menus.title_ui: host.menus.hide_title()
	host.env.load_state({"season": "fall", "hour": 12.5, "frozen": true})
	var c: Node = root.get_node("Crowd")
	var at := Vector2(120.0, 95.0)
	var r := 55.0
	await host.teleport(host.ground(at + Vector2(0, 90)))
	for i in 60 * 20: await physics_frame
	var n0 := inside(c, at, r)
	c.set_exclusion_zone("knox_meeting", at, r, true)
	for i in 3: await physics_frame
	var n1 := inside(c, at, r)
	var max_in := 0
	var cars_shown := 0
	for i in 60 * 20:
		await physics_frame
		max_in = maxi(max_in, inside(c, at, r))
		for car in c.traffic.cars:
			if car.node != null and not car.dead and car.node.visible and car.xz.distance_to(at) < r: cars_shown += 1
	check(c.exclusion_zones().has("knox_meeting"), "the zone is listed: %s" % [c.exclusion_zones()])
	check(n1 == 0 and max_in == 0, "nobody inside the zone (before %d, right after %d, max over 20 s %d)" % [n0, n1, max_in])
	check(cars_shown == 0 and c.traffic._closed(at), "no car shows inside it and traffic treats it as closed (%d car-frames)" % cars_shown)
	c.set_exclusion_zone("knox_meeting", at, r, false)
	var back := 0
	for i in 60 * 40:
		await physics_frame
		back = maxi(back, inside(c, at, r))
		if back > 0: break
	check(c.exclusion_zones().is_empty() and not c.traffic._closed(at), "turned off: no zones, the street is open again (people inside after: %d)" % back)
	print("ZONES COMPLETE failures=%d" % failures)
	quit(1 if failures else 0)
