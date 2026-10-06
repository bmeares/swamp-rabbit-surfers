# One peer of tools/check_net.sh: --role=host|c1|c2 --dir=<shared tmp dir>. The host hosts from the title
# screen, writes its join code, jumps the calendar into Fall for Greenville and waits for two riders, a
# client's bike ride and a quick phrase; clients join by code, check time sync (< 1 s), the replicated event
# banner, then c1 rides + sends phrase 1 and c2 waits to hear it; c1 then picks up the Unity Park trishaw
# passenger and the host and c2 must see the passenger NPC seated on c1's trishaw. Prints "NET ok|FAIL <what>".
# Run: godot --headless --path game -s res://net/net_check.gd -- --role=host --dir=/tmp/x
extends SceneTree

var main: Node
var net: Node
var ev: Node
var dir := ""
var role := ""
var bad := 0

func ok(what: String, pass_: bool, info := ""):
	print("NET %s %s %s  %s" % [role, "ok  " if pass_ else "FAIL", what, info])
	bad += int(not pass_)

func until(cond: Callable, secs: float) -> bool:
	var t := Time.get_ticks_msec() + secs * 1000
	while not cond.call():
		if Time.get_ticks_msec() > t:
			return false
		await process_frame
	return true

func _initialize():
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--role="): role = a.trim_prefix("--role=")
		if a.begins_with("--dir="): dir = a.trim_prefix("--dir=")
	for n in [["Weather", "res://weather/weather.gd"], ["Events", "res://events/events.gd"], ["Net", "res://net/net.gd"]]:  # until registered as autoloads
		if root.get_node_or_null(n[0]) == null:
			var x: Node = load(n[1]).new()
			x.name = n[0]
			root.add_child(x)
	ev = root.get_node("Events")
	net = root.get_node("Net")
	main = load("res://main.tscn").instantiate()
	root.add_child(main)
	ok("title", await until(func(): return main.menus != null and main.menus.title_ui != null, 250), "world built, title up")
	if role == "host":
		await _host()
	else:
		await _client()
	print("NET %s done bad=%d" % [role, bad])
	quit(1 if bad else 0)

func _host():
	net.my_name = "Host"
	ok("host", await net.host("127.0.0.1") == OK and net.code.length() == 6, "code=%s ip=%s" % [net.code, net.decode(net.code)])
	FileAccess.open(dir + "/code", FileAccess.WRITE).store_string(net.code)
	ev.set_date(2026, 10, 10, 12.0)  # second Saturday of October 2026: Fall for Greenville
	ok("banner", ev.banner == "This weekend: Fall for Greenville", ev.banner)
	root.get_node("Weather").force("rain")
	ok("joined", await until(func(): return main.econ.size() >= 3 and main.players.get_child_count() >= 3, 250), "econ peers=%s" % [main.econ.keys()])
	var ride := func():
		for p in main.players.get_children():
			if p.name != "1" and p.mode == "bike" and p.has_meta("x0") and absf(p.position.x - p.get_meta("x0")) > 10.0:
				return true
			if p.name != "1" and not p.has_meta("x0"):
				p.set_meta("x0", p.position.x)
		return false
	ok("ride_visible", await until(ride, 90), "players=%s modes=%s" % [main.players.get_children().map(func(p): return p.name), main.players.get_children().map(func(p): return p.mode)])
	ok("phrase_host", await until(func(): return net.chat.any(func(c): return c[2] == net.PHRASES[0]), 60), str(net.chat))
	await _passenger_seen()
	FileAccess.open(dir + "/host.ok", FileAccess.WRITE).store_string("ok")
	await until(func(): return FileAccess.file_exists(dir + "/c1.done") and FileAccess.file_exists(dir + "/c2.done"), 90)

func _client():
	net.my_name = "Rider_" + role
	ok("code", await until(func(): return FileAccess.file_exists(dir + "/code"), 250))
	var c := FileAccess.get_file_as_string(dir + "/code")
	ok("join", net.join(c) == OK, "code=%s -> %s" % [c, net.decode(c)])
	ok("spawned", await until(func(): return main.me() != null and not net.last_world.is_empty() and main.world_ready and not main.begin_pending, 400), "id=%d" % main.multiplayer.get_unique_id())
	if main.content: main.content.zones_enabled = false  # ponytail: content.gd on clients commits via the host-only set_save (hook); b36: content exists once the world is built
	await create_timer(2.0).timeout
	net.ping_rpc.rpc_id(1)
	await until(func(): return net.time_delta_s >= 0.0, 10)
	ok("time_sync", net.time_delta_s >= 0.0 and net.time_delta_s < 1.0, "delta=%.3f s real (host %.3f h, here %.3f h)" % [net.time_delta_s, net.last_world.hour, main.env.hour])
	ok("banner", await until(func(): return ev.banner == "This weekend: Fall for Greenville", 10), "'%s' active=%s tents=%d" % [ev.banner, ev.active, ev.props.get("fall_for_greenville", []).size()])
	ok("weather", await until(func(): return root.get_node("Weather").state == "rain" and root.get_node("Weather").wetness > 0.9, 10), "host's light rain: wet %.2f" % root.get_node("Weather").wetness)
	if role == "c1":
		var p: Node3D = main.me()
		p.mode = "bike"
		var x0 := p.position.x
		for i in 120:
			p.position.x = x0 + 25.0
			await process_frame
		net.phrase(0)
		ok("phrase_sent", true, net.PHRASES[0])
		p.mode = "trishaw"
		for i in 30:  # stand at the waiting passenger (server checks the synced position), then F
			p.position = main.passenger + Vector3.UP * 0.3
			p.velocity = Vector3.ZERO
			await process_frame
		for k in 5:  # F; again if the host hasn't seen the trishaw yet (mode syncs on its own channel), like a player would
			main.use_action.rpc_id(1)
			if await until(func(): return main.ride_host == main.multiplayer.get_unique_id(), 4):
				break
		ok("ride_started", main.ride_host == main.multiplayer.get_unique_id(), "ride_host=%d, host says \"%s\"; %.1f m from the passenger, trial checkpoint 0 %.1f m" % [
			main.ride_host, main.msg, main._flat(p.global_position, main.passenger), main._flat(p.global_position, main.checkpoints[0])])
		for i in 60:
			p.position = main.passenger + Vector3(12.0, 0.3, 0.0)  # pedal away: the passenger rides along
			await process_frame
		ok("passenger_seated_c1", main.ride_npc.global_position.distance_to(p.global_position) < 2.5 and not main.ride_tag.visible,
			"npc %.2f m from my trishaw" % main.ride_npc.global_position.distance_to(p.global_position))
	else:
		ok("phrase_heard", await until(func(): return net.chat.any(func(c): return c[2] == net.PHRASES[0] and c[1] == "Rider_c1"), 60), str(net.chat))
		await _passenger_seen()
	await until(func(): return FileAccess.file_exists(dir + "/host.ok"), 120)
	FileAccess.open(dir + "/%s.done" % role, FileAccess.WRITE).store_string("ok")

# Host and c2: the passenger NPC sits on c1's trishaw (its replicated seat), away from the waiting spot.
func _passenger_seen():
	var c1 := func() -> Node3D:
		for q in main.players.get_children():
			if q.name != "1" and q.name != str(main.multiplayer.get_unique_id()) and q.mode == "trishaw":
				return q
		return null
	var seated := func() -> bool:
		var q: Node3D = c1.call()
		return q != null and main.ride_host == q.name.to_int() and main.ride_npc.global_position.distance_to(q.global_position) < 2.5 \
			and main.ride_npc.global_position.distance_to(main.passenger) > 6.0 and not main.ride_tag.visible
	ok("passenger_seen", await until(seated, 90), "ride_host=%d npc=%s passenger=%s" % [main.ride_host, main.ride_npc.global_position.snappedf(0.1), main.passenger.snappedf(0.1)])
