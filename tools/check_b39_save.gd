extends SceneTree
# b39 RELEASE save check: new game (title flow: slot + mode + difficulty + wardrobe look) -> play state -> save,
# then a FRESH PROCESS reloads each slot and must restore bucks, owned, position, time, difficulty and appearance.
#   D=$(mktemp -d /tmp/srs-data.XXXXXX)
#   XDG_DATA_HOME=$D godot --headless --path game -s res://../tools/check_b39_save.gd -- --phase=write --no-opening
#   XDG_DATA_HOME=$D godot --headless --path game -s res://../tools/check_b39_save.gd -- --phase=read --slot=1 --no-opening
#   XDG_DATA_HOME=$D godot --headless --path game -s res://../tools/check_b39_save.gd -- --phase=read --slot=2 --no-opening
# Writes only user:// (use a temp XDG_DATA_HOME).
const DIFF := preload("res://content/difficulty.gd")
const EXPECT := "user://b39_save_expected.json"
var failures := 0

func check(ok: bool, text: String):
	print("B39_SAVE ", "PASS " if ok else "FAIL ", text)
	if not ok: failures += 1

func _initialize(): call_deferred("run")

func same_look(a, b) -> bool:  # JSON round trips turn ints into floats: compare per key, numbers as ints
	if not (a is Dictionary and b is Dictionary) or a.size() != b.size(): return false
	for k in a:
		if not b.has(k): return false
		var x = a[k]; var y = b[k]
		if (x is int or x is float) and (y is int or y is float):
			if int(x) != int(y): return false
		elif str(x) != str(y): return false
	return true

func arg(name: String, fallback := "") -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--%s=" % name): return a.get_slice("=", 1)
	return fallback

func wait_world() -> Node:
	var deadline := Time.get_ticks_msec() + 240000
	while Time.get_ticks_msec() < deadline:
		var s = current_scene
		if is_instance_valid(s) and s.get("world_ready") and not s.get("begin_pending") and s.me() != null: return s
		await process_frame
	return null

func boot() -> Node:
	load("res://world/env.gd").save_quality("Basic")
	var host: Node = load("res://main.tscn").instantiate()
	root.add_child(host)
	current_scene = host
	for i in 3: await process_frame
	return host

func run():
	if arg("phase") == "write": await write_phase()
	else: await read_phase(int(arg("slot", "1")))
	print("B39_SAVE COMPLETE failures=", failures)
	quit(int(failures > 0))

func write_phase():
	var plans := [
		{"slot": 1, "mode": "story", "level": 1, "bucks": 777, "owned": ["bike", "skateboard"], "time": {"hour": 9.25, "season": "spring", "day": 3},
		 "look": {"build": "female", "outfit": "cycling", "hair": "bob", "face": "oval", "skin_tone": 5, "hair_colour": 4}, "place": "story:mikes_pizza"},
		{"slot": 2, "mode": "story", "level": 2, "bucks": 4321, "owned": ["bike"], "time": {"hour": 21.5, "season": "winter", "day": 11},
		 "look": {"build": "male", "outfit": "furman", "hair": "crop", "face": "angular", "skin_tone": 1, "hair_colour": 0}, "place": "story:mikes_pizza"},
	]
	var expected := {}
	var host: Node = await boot()
	for plan in plans:
		host.menus.start_new_game(plan.slot, plan.mode, plan.level, plan.look)
		for i in 3: await process_frame
		host = await wait_world()
		check(host != null, "slot %d: new game reaches the world" % plan.slot)
		if host == null: return
		check(host.SAVE == "user://slot_%d.json" % plan.slot, "slot %d: playing its own file (%s)" % [plan.slot, host.SAVE])
		check(DIFF.level(host) == plan.level, "slot %d: difficulty chosen at New Game (%d)" % [plan.slot, DIFF.level(host)])
		var look: Dictionary = host.PLAYER.normalize(plan.look)
		check(same_look(host.PLAYER.normalize(host.save.get("appearance", {})), look), "slot %d: wardrobe look applied" % plan.slot)
		host.save.bucks = plan.bucks
		for o in plan.owned:
			if o not in host.save.owned: host.save.owned.append(o)
		var at: Vector3 = host.content.place(plan.place) + Vector3(4 + plan.slot, 1, 2)
		host.me().global_position = at
		for i in 5: await physics_frame
		host.env.load_state(plan.time)
		host.save_time()
		var pos: Vector3 = host.me().global_position
		expected[str(plan.slot)] = {"bucks": plan.bucks, "owned": host.save.owned.duplicate(), "pos": [pos.x, pos.z], "time": host.env.state(), "level": plan.level, "look": look}
		var f := FileAccess.open(EXPECT, FileAccess.WRITE)
		f.store_string(JSON.stringify(expected))
		f.close()
		host.to_title()
		for i in 3: await process_frame

func read_phase(slot: int):
	var exp_all = JSON.parse_string(FileAccess.get_file_as_string(EXPECT))
	check(exp_all is Dictionary and exp_all.has(str(slot)), "slot %d: expectations written by the write phase" % slot)
	if not exp_all is Dictionary or not exp_all.has(str(slot)): return
	var e: Dictionary = exp_all[str(slot)]
	# The slot file is the truth for time: the clock keeps running after the write phase's save_time (to_title saves again).
	var file = JSON.parse_string(FileAccess.get_file_as_string("user://slot_%d.json" % slot))
	var saved_time: Dictionary = file.get("time", {}) if file is Dictionary else {}
	var host: Node = await boot()
	host.select_slot(slot)
	for i in 3: await process_frame
	host = await wait_world()
	check(host != null, "slot %d: Continue reaches the world in a fresh process" % slot)
	if host == null: return
	var t: Dictionary = host.env.state()  # read at once: the clock runs while the rest of the checks wait
	for i in 30: await process_frame
	check(host.SAVE == "user://slot_%d.json" % slot, "slot %d: loads its own file" % slot)
	check(int(host.save.bucks) == int(e.bucks), "slot %d: bucks %d (want %d)" % [slot, int(host.save.bucks), int(e.bucks)])
	var owned_ok := true
	for o in e.owned: owned_ok = owned_ok and o in host.save.owned
	check(owned_ok, "slot %d: owned %s" % [slot, str(host.save.owned)])
	var p: Vector3 = host.me().global_position
	var d := Vector2(p.x, p.z).distance_to(Vector2(e.pos[0], e.pos[1]))
	check(d < 3.0, "slot %d: position restored (%.2f m off)" % [slot, d])
	# Season is not a save value: events.gd sets it from the calendar month (season_for) on every load.
	# main.begin applies the saved clock as soon as the world exists, then the clock keeps running under the
	# loading still (ring wait, shader warm-up, map warm): ~0.4-1.3 game hours on this box. Allow 1.5 h (and a midnight roll).
	var drift := fposmod(float(t.hour) + 24.0 * (int(t.day) - int(saved_time.get("day", -1))) - float(saved_time.get("hour", -99)), 1000.0)
	print("B39_SAVE clock drift over the load: %.2f h" % drift)
	check(int(saved_time.get("day", -1)) == int(e.time.day) and drift >= 0.0 and drift < 1.5,
		"slot %d: day/hour %s (slot file %s)" % [slot, str(t), str(saved_time)])
	check(DIFF.level(host) == int(e.level), "slot %d: difficulty %s" % [slot, DIFF.name(DIFF.level(host))])
	check(same_look(host.PLAYER.normalize(host.save.get("appearance", {})), e.look), "slot %d: appearance %s" % [slot, str(host.save.get("appearance", {}))])
