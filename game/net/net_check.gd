# One peer of tools/check_net.sh: --role=host|c1|c2 --dir=<shared tmp dir>. The host hosts from the title
# screen, writes its join code, jumps the calendar into Fall for Greenville and waits for two riders, a
# client's bike ride and a quick phrase; clients join by code, check time sync (< 1 s), the replicated event
# banner, then c1 rides + sends phrase 1 and c2 waits to hear it; c1 then picks up the Unity Park trishaw
# passenger and the host and c2 must see the passenger NPC seated on c1's trishaw. Prints "NET ok|FAIL <what>".
# b48 online (tools/check_online.sh): with --relay=ws://... the host opens a room on the relay and the clients join by
# room code; then the host quits and both clients must land on the title with "The host left". Role "old" pretends
# to be an older build (version 0.0.1) and must be turned away with "Update to play together" (relay check, or the
# SceneMultiplayer auth handshake on LAN).
# Run: godot --headless --path game -s res://net/net_check.gd -- --role=host --dir=/tmp/x [--relay=ws://127.0.0.1:8771/]
extends SceneTree

var main: Node
var net: Node
var ev: Node
var dir := ""
var role := ""
var bad := 0
var relay := ""
var guests := 2   # --guests=N: clients c1..cN (b51: 3 checks a room of four)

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
		if a.begins_with("--relay="): relay = a.trim_prefix("--relay=")
		if a.begins_with("--guests="): guests = int(a.trim_prefix("--guests="))
	if role == "old":
		ProjectSettings.set_setting("application/config/version", "0.0.1")  # this process only; never saved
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
	elif role == "old":
		await _old()
	else:
		await _client()
	print("NET %s done bad=%d" % [role, bad])
	quit(1 if bad else 0)

func _host():
	net.my_name = "Host"
	if relay != "":
		# b51: a game invites from its own loaded save: Pause > Friends > Invite online friends (real pressed signals)
		await main.begin(not FileAccess.file_exists(main.SAVE))
		ok("in_game", await until(func(): return main.me() != null and main.world_ready and not main.begin_pending, 300), "")
		main.menus.open_pause()
		await process_frame
		main.menus.open_friends()
		await process_frame
		var inv: Button = main.menus.friends_ui.find_child("Invite", true, false) if main.menus.friends_ui else null
		ok("invite_button", inv != null and not inv.disabled, "")
		if inv: inv.pressed.emit()
		await until(func(): return net.room != "", 30)
		await process_frame
		var shown: Label = main.menus.friends_ui.find_child("RoomCode", true, false) if main.menus.friends_ui else null
		ok("host_room", net.online() and net.room.length() == 5 and net.code == net.room and shown != null and shown.text == net.room, "room=%s status=%s" % [net.room, net.status])
		main.menus.close_pause()
	else:
		ok("host", await net.host("127.0.0.1") == OK and net.code.length() == 6, "code=%s ip=%s" % [net.code, net.decode(net.code)])
	FileAccess.open(dir + "/code", FileAccess.WRITE).store_string(net.code)
	ev.set_date(2026, 10, 10, 12.0)  # second Saturday of October 2026: Fall for Greenville
	ok("banner", ev.banner == "This weekend: Fall for Greenville", ev.banner)
	root.get_node("Weather").force("rain")
	ok("joined", await until(func(): return main.econ.size() >= guests + 1 and main.players.get_child_count() >= guests + 1, 250), "econ peers=%s" % [main.econ.keys()])
	if relay != "":
		ok("room_pill", await until(func(): return net.info.text.begins_with("Room %s · %d riders" % [net.room, guests + 1]), 10), net.info.text)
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
	await until(func():
		for k in range(1, guests + 1):
			if not FileAccess.file_exists(dir + "/c%d.done" % k): return false
		return true, 90)
	if relay != "":
		ok("old_refused_host", main.econ.size() == guests + 1, "econ peers=%s (the old build never got in)" % [main.econ.keys()])
	# leaving: the clients check they land on the title with a clear message (process exit closes the room)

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
	if relay != "":
		ok("host_left", await until(func(): return not net.online() and main.menus.title_ui != null and net.notice.contains("host left"), 60),
			"online=%s title=%s notice='%s'" % [net.online(), main.menus.title_ui != null, net.notice])
		ok("coop_panel_says_why", await until(func():
			var st: Label = main.menus.title_ui.find_child("CoopStatus", true, false) if main.menus.title_ui else null
			return st != null and st.is_visible_in_tree() and st.text.contains("host left"), 20), "")

# An older build: turned away before it ever joins, with the update message (and never counted by the host).
func _old():
	ok("code", await until(func(): return FileAccess.file_exists(dir + "/code"), 250))
	var c := FileAccess.get_file_as_string(dir + "/code")
	net.join(c)
	ok("version_refused", await until(func(): return net.status.begins_with("Update to play together") and not net.online(), 120),
		"status='%s' online=%s" % [net.status, net.online()])
	ok("still_title", main.menus.title_ui != null and main.me() == null, "")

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
