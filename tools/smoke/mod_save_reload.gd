extends RefCounted
# The reload phase: a FRESH process (run_smoke.sh copies the main phase's slot files into its own user dir) Continues
# slot 1, then slot 2, through main.select_slot (the scene reload and main.begin, as a player's Continue) and must
# restore bucks, owned, position, difficulty and appearance; the clock is compared with a tolerance, since it keeps
# running while the loading still is up (from check_b39_save.gd's read phase).

const DIFF := preload("res://content/difficulty.gd")

func same_look(a, b) -> bool:  # JSON turns ints into floats: compare per key, numbers as ints
	if not (a is Dictionary and b is Dictionary) or a.size() != b.size(): return false
	for k in a:
		if not b.has(k): return false
		var x = a[k]
		var y = b[k]
		if (x is int or x is float) and (y is int or y is float):
			if int(x) != int(y): return false
		elif str(x) != str(y): return false
	return true

func wait_world(s) -> Node:
	var deadline := Time.get_ticks_msec() + 150000
	while Time.get_ticks_msec() < deadline:
		var h = s.current_scene
		if is_instance_valid(h) and h.get("world_ready") and not h.get("begin_pending") and h.me() != null: return h
		await s.process_frame
	return null

func run(s) -> void:
	var exp_all = s.raw(s.EXPECT) if FileAccess.file_exists(s.EXPECT) else null
	if not s.check(exp_all is Dictionary and exp_all.size() == 2, "the main phase's expectations are here"): return
	load("res://world/env.gd").save_quality("Basic")
	var host: Node = load("res://main.tscn").instantiate()
	s.root.add_child(host)
	s.current_scene = host
	await s.frames(3)
	for slot in [1, 2]:
		var e: Dictionary = exp_all[str(slot)]
		var file = s.raw("user://slot_%d.json" % slot)
		var saved_time: Dictionary = file.get("time", {}) if file is Dictionary else {}
		var t0 := Time.get_ticks_msec()
		host.select_slot(slot)
		await s.frames(3)
		host = await wait_world(s)
		if not s.check(host != null, "slot %d: Continue reaches the world in a fresh process (%.1f s)" % [slot, (Time.get_ticks_msec() - t0) / 1000.0]): return
		var t: Dictionary = host.env.state()  # at once: the clock runs while the checks wait
		var t_load := Time.get_ticks_msec() - t0
		await s.frames(10)
		s.check(host.SAVE == "user://slot_%d.json" % slot and int(host.save.bucks) == int(e.bucks), "slot %d: its own file, bucks %d (want %d)" % [slot, int(host.save.bucks), int(e.bucks)])
		var owned_ok := true
		for o in e.owned: owned_ok = owned_ok and o in host.save.owned
		s.check(owned_ok, "slot %d: owned %s" % [slot, str(host.save.owned)])
		var p: Vector3 = host.me().global_position
		var d := Vector2(p.x, p.z).distance_to(Vector2(e.pos[0], e.pos[1]))
		s.check(d < 3.0, "slot %d: position restored (%.2f m off)" % [slot, d])
		var drift := fposmod(float(t.hour) + 24.0 * (int(t.day) - int(saved_time.get("day", -1))) - float(saved_time.get("hour", -99)), 1000.0)
		# the clock runs from main.begin's load_state to here: allow what the real load time is worth at the saved hour
		var sph: float = host.env.secs_per_hour(float(saved_time.get("hour", 12.0))) if host.env.has_method("secs_per_hour") else 40.0
		var tol := maxf(1.5, 1.3 * (t_load / 1000.0) / maxf(sph, 1.0) + 0.25)
		s.check(int(saved_time.get("day", -1)) == int(e.time.day) and drift >= 0.0 and drift < tol, "slot %d: day %s, clock drift over the %.0f s load %.2f h (allowed %.2f h at %.0f s per game hour)" % [slot, str(t.day), t_load / 1000.0, drift, tol, sph])
		s.check(DIFF.level(host) == int(e.level), "slot %d: difficulty %s" % [slot, DIFF.name(DIFF.level(host))])
		s.check(same_look(host.PLAYER.normalize(host.save.get("appearance", {})), e.look), "slot %d: appearance restored" % slot)
