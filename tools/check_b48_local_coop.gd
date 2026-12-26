# b48 LOCAL CO-OP (coop/coop.gd): a second pad (device 1) joins from Pause > Add player, both riders move from their own
# devices only, split views with distinct cameras, one picture for both that divides when they are far apart and comes
# together again (coop/shared_view.gd), fast travel brings everyone, leaving restores the single view, and single-player
# input is unchanged. A pad joins with Start, takes the first choice with A and keeps its look with B (2.62.2).
# Run: tools/run_check.sh --timeout=300 check_b48_local_coop -- --cam   (without --cam player 1 has no camera in a text run)
# b51: 3 and 4 players (drop-in: an extra pad's Start during play shows a toast picker), Pause > Friends (its real
# pressed signals: Add player, Remove, Invite online friends, Stop inviting against a local relay), and no
# "freed while a signal is being emitted" error anywhere (the 2.24.0 Deck crash on Remove).
extends SceneTree
var fails := 0
var errors: Array = []

class ErrLog extends Logger:
	var sink: Array
	func _log_error(function: String, file: String, line: int, code: String, rationale: String, editor_notify: bool, error_type: int, script_backtrace: Array[ScriptBacktrace]) -> void:
		sink.append("%s %s" % [code, rationale])
	func _log_message(message: String, error: bool) -> void:
		if error: sink.append(message)
func ok(c: bool, what: String):
	print(("PASS " if c else "FAIL ") + what)
	if not c: fails += 1

func _initialize(): call_deferred("run")

func pad(device: int, button: int, down: bool):
	var e := InputEventJoypadButton.new()
	e.device = device
	e.button_index = button
	e.pressed = down
	Input.parse_input_event(e)

func stick(device: int, axis: int, v: float):
	var e := InputEventJoypadMotion.new()
	e.device = device
	e.axis = axis
	e.axis_value = v
	Input.parse_input_event(e)

func tap(device: int, button: int):
	pad(device, button, true)
	await process_frame
	await process_frame
	pad(device, button, false)
	await process_frame

func frames(n: int):
	for i in n: await physics_frame

func seconds(s: float):
	await frames(int(s * Engine.physics_ticks_per_second))

# Whoever has joined sees the wardrobe first; B leaves it as it is.
func dressed(device: int, coop: Node):
	await create_timer(.4).timeout
	ok(is_instance_valid(coop.guest_wardrobe), "pad %d: the wardrobe opens for the new rider" % device)
	await tap(device, JOY_BUTTON_B)
	await create_timer(.4).timeout
	ok(not is_instance_valid(coop.guest_wardrobe), "pad %d: B keeps the look and closes it" % device)

func pictures(coop: Node) -> Array:
	return coop._views.get_children().filter(func(c): return str(c.name).begins_with("View") and c.visible)

func flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()

func drive(device: int, secs: float):
	stick(device, JOY_AXIS_LEFT_Y, -1.0)
	await frames(int(secs * Engine.physics_ticks_per_second))
	stick(device, JOY_AXIS_LEFT_Y, 0.0)
	await frames(10)

func run():
	var lg := ErrLog.new()
	lg.sink = errors
	OS.add_logger(lg)
	load("res://world/env.gd").save_quality("Basic")
	var main: Node = load("res://main.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	await process_frame
	main._offline()
	main.menus.hide_title()
	main.get_viewport().disable_3d = false  # as main.begin() leaves it
	await frames(30)
	var p1: Node3D = main.me()
	ok(p1 != null and main.world_ready, "world ready, player 1 spawned")
	# settle player 1 on the ground, out of any opening card
	await frames(60)
	# --- single player baseline ------------------------------------------------------------------------------------
	var a0 := p1.global_position
	await drive(0, 1.5)
	var p1_moved := flat(p1.global_position, a0)
	ok(p1_moved > 1.0, "single player: pad 0 drives player 1 (%.1f m)" % p1_moved)
	ok(not main.get_viewport().disable_3d, "single player: the root viewport draws 3D")
	# --- join ------------------------------------------------------------------------------------------------------
	main.menus.open_pause()
	for i in 6: await process_frame
	ok(main.menus.pause_ui != null, "pause menu open")
	var fr: Button = main.menus.pause_ui.find_child("Friends", true, false) if main.menus.pause_ui else null
	ok(fr != null, "Pause has Friends")
	if fr: fr.pressed.emit()
	await process_frame
	await process_frame
	var page: Control = main.menus.friends_ui
	ok(is_instance_valid(page) and root.get_node("ControllerUI").screen() == page, "Friends opens as its own screen")
	var add: Button = page.find_child("AddPlayer", true, false) if is_instance_valid(page) else null
	ok(add != null and not add.disabled, "Friends has Add a player on this screen")
	if add: add.pressed.emit()
	await process_frame
	var coop: Node = main.coop
	ok(coop != null and is_instance_valid(coop.join_panel), "Add player opens the join panel")
	ok(root.get_node("ControllerUI").screen() == coop.join_panel, "the join panel is the controller screen (B closes it)")
	ok(coop.join_panel.find_child("Seat%d" % coop.max_players(), true, false) != null, "the join panel shows a seat for each of %d players" % coop.max_players())
	await tap(1, JOY_BUTTON_START)
	ok(coop._choosers.has(1), "pad 1 pressing Start starts choosing (guest / slot), host is pad %d" % coop.host_device())
	ok(not Input.is_action_pressed("jump"), "pad 1's A is not player 1's jump")
	await tap(1, JOY_BUTTON_A)  # first choice: Guest
	ok(coop.members.size() == 1 and coop.members[0].device == 1 and coop.members[0].slot == 0, "pad 1 joined as a guest")
	await dressed(1, coop)
	var p2: Node3D = coop.members[0].rider if coop.members.size() > 0 else null
	ok(p2 != null and p2.is_inside_tree() and p2.is_multiplayer_authority(), "player 2's rider spawned on this instance")
	ok(main.me() == p1 and main.players.get_child_count() == 1, "online roster untouched: Players holds one rider, me() is player 1")
	ok(p2 != null and flat(p2.global_position, p1.global_position) < 6.0, "player 2 starts beside player 1")
	coop.close_join()
	main.menus.close_pause()
	await frames(20)
	await process_frame
	# --- split views ------------------------------------------------------------------------------------------------
	ok(coop.split_active(), "split screen on by default")
	ok(main.get_viewport().disable_3d, "split: the root viewport draws only 2D")
	var c1: Camera3D = coop._p1.get("cam")
	var c2: Camera3D = p2.cam if p2 else null
	ok(c1 != null and c2 != null and c1 != c2, "two cameras")
	ok(c1 != null and c2 != null and c1.get_viewport() != c2.get_viewport() and c1.get_viewport() is SubViewport and c2.get_viewport() is SubViewport, "each camera in its own SubViewport")
	ok(c1 != null and c1.get_viewport().get_camera_3d() == c1 and c2 != null and c2.get_viewport().get_camera_3d() == c2, "each view's current camera is its own")
	ok(c1 != null and c2 != null and c1.get_viewport().find_world_3d() == main.get_viewport().find_world_3d() and c2.get_viewport().find_world_3d() == main.get_viewport().find_world_3d(), "the views share the world")
	var b1: Control = coop._p1.box
	var b2: Control = coop.members[0].view.box
	ok(b1.size.x > 10 and b2.size.x > 10 and b1.position.x < b2.position.x and absf(b1.size.x - b2.size.x) < 2.0, "side-by-side halves (%s / %s)" % [b1.get_rect(), b2.get_rect()])
	var hud: Node = main.get_node_or_null("HUD")
	ok(hud != null and hud.area.has_area() and hud.area.size.x < main.get_viewport().get_visible_rect().size.x * 0.6, "player 1's HUD sits in player 1's view")
	# --- independent input ------------------------------------------------------------------------------------------
	var s1 := p1.global_position
	var s2 := p2.global_position
	if OS.has_environment("DBG"):
		stick(1, JOY_AXIS_LEFT_Y, -1.0)
		for i in 20:
			await physics_frame
			if i % 5 == 0: print("DEBUG t=%d sp=%.2f thr=%.2f v=%s fl=%s pos=%s p1=%s n=%d blocks=%s proc=%s pm=%d" % [i, p2.speed, p2.throttle, p2.velocity, p2.is_on_floor(), p2.global_position, p1.global_position, p2.get_slide_collision_count(), root.get_node("ControllerUI").blocks_gameplay(), p2.is_physics_processing(), p2.process_mode])
			if i == 10:
				for k in p2.get_slide_collision_count(): print("DEBUG coll ", p2.get_slide_collision(k).get_collider(), p2.get_slide_collision(k).get_normal())
		stick(1, JOY_AXIS_LEFT_Y, 0.0)
	await drive(1, 1.5)
	ok(flat(p2.global_position, s2) > 1.0 and flat(p1.global_position, s1) < 0.3, "pad 1 moves only player 2 (p2 %.1f m, p1 %.2f m)" % [flat(p2.global_position, s2), flat(p1.global_position, s1)])
	s1 = p1.global_position
	s2 = p2.global_position
	await drive(0, 1.5)
	ok(flat(p1.global_position, s1) > 1.0 and flat(p2.global_position, s2) < 0.3, "pad 0 moves only player 1 (p1 %.1f m, p2 %.2f m)" % [flat(p1.global_position, s1), flat(p2.global_position, s2)])
	ok(c2.global_position.distance_to(p2.global_position) < 15.0 and c2.global_position.distance_to(c1.global_position) > 0.5, "player 2's camera follows player 2")
	# --- full screen while a menu is up ---------------------------------------------------------------------------
	main.map.visible = true
	await process_frame
	await process_frame
	ok(not coop.split_active() and not main.get_viewport().disable_3d, "the map goes full screen (player 1's)")
	main.map.visible = false
	await process_frame
	await process_frame
	ok(coop.split_active(), "split again after the map")
	# --- fast travel brings everyone -----------------------------------------------------------------------------
	var far := p1.global_position + Vector3(120, 0, 0)
	p1.global_position = main.ground(Vector2(far.x, far.z)) + Vector3.UP * 0.1
	await frames(3)
	ok(flat(p2.global_position, p1.global_position) < 8.0, "player 1 travels: player 2 comes along")
	# A guest waiting at the next stop keeps the delivery instead of being yanked
	# across a road to P1 when P1 arrives by fast travel.
	var meet := p2.global_position
	coop._p1_last = p1.global_position + Vector3.RIGHT * 100.
	p1.global_position = meet + Vector3.RIGHT * 12.
	p2.velocity = Vector3.ZERO
	await frames(2)
	ok(flat(p2.global_position, meet) < 1.0, "P1 arrives at the stop where P2 is already waiting")
	# --- shared camera ------------------------------------------------------------------------------------------------
	coop.set_shared(true)
	await frames(10)
	await process_frame
	ok(not coop.split_active() and not main.get_viewport().disable_3d, "shared camera: one view")
	ok(p2.cam == null, "shared camera: player 2 has no camera of its own")
	var mid := (p1.global_position + p2.global_position) * 0.5
	ok(p1.cam != null and p1.cam.global_position.distance_to(mid) < 40.0 and p1.cam.global_position.distance_to(p1.cam_xf.origin) > 0.05, "shared camera frames the group (not player 1's follow pose)")
	var away := p1.global_position + Vector3(0, 0, 70)
	p2.global_position = main.ground(Vector2(away.x, away.z)) + Vector3.UP * 0.1
	await seconds(4.0)
	await process_frame
	ok(coop.split_active() and flat(p2.global_position, p1.global_position) > 40.0, "far apart each of them has a picture, and nobody is called back (%.0f m)" % flat(p2.global_position, p1.global_position))
	coop.place_beside(p2)
	await seconds(4.0)
	await process_frame
	ok(not coop.split_active() and not main.get_viewport().disable_3d, "together again: one picture")
	coop.set_shared(false)
	await frames(5)
	await process_frame
	ok(coop.split_active() and p2.cam != null and p2.cam.get_viewport() is SubViewport, "split again with player 2's camera")
	# --- players 3 and 4 drop in during play (b51) ----------------------------------------------------------------
	ok(main.create_slot(3, "story"), "slot 3 created")
	var before := int(JSON.parse_string(FileAccess.get_file_as_string("user://slot_3.json")).bucks)
	await tap(2, JOY_BUTTON_START)
	await process_frame
	ok(coop.toast_text().contains("Controller 3: press A to join as Player 3"), "pad 2's Start during play: toast '%s'" % coop.toast_text().get_slice("\n", 0))
	var choices: Array = coop._choosers[2].choices if coop._choosers.has(2) else []
	var want := choices.map(func(c): return int(c.slot)).find(3)
	for k in want: await tap(2, JOY_BUTTON_DPAD_DOWN)
	await tap(2, JOY_BUTTON_A)
	await dressed(2, coop)
	await frames(5)
	await process_frame
	var m3: Dictionary = coop.members.filter(func(m): return m.device == 2).front() if coop.members.any(func(m): return m.device == 2) else {}
	ok(not m3.is_empty() and m3.index == 3 and m3.slot == 3 and is_instance_valid(m3.rider), "pad 2 joined as player 3 on game slot 3 (%s)" % [m3.get("slot")])
	ok(coop.toast_text() == "", "the toast closes once player 3 is in")
	await tap(3, JOY_BUTTON_START)
	await tap(3, JOY_BUTTON_A)
	await dressed(3, coop)
	await frames(5)
	await process_frame
	var m4: Dictionary = coop.members.filter(func(m): return m.device == 3).front() if coop.members.any(func(m): return m.device == 3) else {}
	ok(not m4.is_empty() and m4.index == 4 and m4.slot == 0 and is_instance_valid(m4.rider), "pad 3 joined as player 4 (guest)")
	await frames(3)
	await process_frame
	var boxes := pictures(coop)
	ok(coop.split_active() and boxes.size() == 4, "four views (%d)" % boxes.size())
	var vs: Vector2 = main.get_viewport().get_visible_rect().size
	ok(boxes.all(func(b): return b.size.x < vs.x * 0.55 and b.size.y < vs.y * 0.55), "quadrants")
	var cams := {}
	for m in coop.members: if m.get("cam"): cams[m.cam] = m.cam.get_viewport()
	ok(cams.size() == 3 and cams.keys().all(func(c): return c.get_viewport().get_camera_3d() == c), "players 2-4 each have their own camera")
	var pill: Label = m4.view.box.get_node_or_null("Pill/Text") if not m4.is_empty() else null
	ok(pill != null and pill.text.begins_with("P4"), "player 4's own seat is labeled")
	ok(pill != null and pill.get_parent().get_rect().end.x < m4.view.box.size.x, "the pill fits its view")
	ok(absf(m4.view.vp.scaling_3d_scale - main.get_viewport().scaling_3d_scale) < .01, "each of the four views is as sharp as the one picture (2.62.3)")
	# Each rider has a map in their own pane. The solo map yields while split.
	var hud4: Node = main.get_node_or_null("HUD")
	ok(hud4 != null and hud4.root.scale.x < 0.7, "split: the co-op HUD is small (%.2f)" % (hud4.root.scale.x if hud4 else 0.0))
	var mm: Control = hud4.minimap if hud4 else null
	ok(mm != null and not mm.is_visible_in_tree() and boxes.all(func(box):
		var local_map: Control = box.get_node_or_null("Minimap")
		return local_map and local_map.is_visible_in_tree() and box.get_global_rect().encloses(local_map.get_global_rect())
	), "split: four local maps, none on the divider")
	var party: Array = main.map.party().map(func(q): return q.label)
	ok(party.size() == 3 and "P2 Guest" in party and "P3 Slot 3" in party and "P4 Guest" in party, "the map lists every rider %s" % [party])
	var seats: Control = coop.pad_row()
	ok(seats.get_child_count() == coop.max_players() and seats.get_children().filter(func(g): return g.joined).size() == 4, "seats: four taken, the others open")
	seats.free()
	var q3: Vector3 = m3.rider.global_position
	var q4: Vector3 = m4.rider.global_position
	s1 = p1.global_position
	s2 = p2.global_position
	await drive(3, 1.5)
	ok(flat(m4.rider.global_position, q4) > 1.0 and flat(m3.rider.global_position, q3) < 0.3 and flat(p1.global_position, s1) < 0.3 and flat(p2.global_position, s2) < 0.3, "pad 3 moves only player 4")
	q3 = m3.rider.global_position
	q4 = m4.rider.global_position
	await drive(2, 1.5)
	ok(flat(m3.rider.global_position, q3) > 1.0 and flat(m4.rider.global_position, q4) < 0.3, "pad 2 moves only player 3")
	main.save.bucks = int(main.save.get("bucks", 0)) + 50
	coop.save_profiles()
	var after := int(JSON.parse_string(FileAccess.get_file_as_string("user://slot_3.json")).bucks)
	ok(after == before + 50, "player 1 earns 50: slot 3 gets 50 too (%d -> %d)" % [before, after])
	ok(coop.members[0].earned >= 50, "the guest's session earnings count too")
	# Remove by the real pressed signals (2.24.0 crashed here: the panel freed its own Remove button mid-signal)
	main.menus.open_pause()
	await frames(3)
	main.menus.open_friends()
	await frames(3)
	var rm4: Button = main.menus.friends_ui.find_child("Remove4", true, false)
	ok(rm4 != null, "Friends lists player 4 with Remove")
	if rm4: rm4.pressed.emit()
	await frames(4)
	ok(coop.members.size() == 2 and is_instance_valid(main.menus.friends_ui), "Friends > Remove: player 4 left, the page is still up")
	var add2: Button = main.menus.friends_ui.find_child("AddPlayer", true, false)
	if add2: add2.pressed.emit()
	await frames(3)
	var rm3: Button = coop.join_panel.find_child("Remove3", true, false) if is_instance_valid(coop.join_panel) else null
	ok(rm3 != null, "the join panel lists player 3 with Remove")
	if rm3: rm3.pressed.emit()
	await frames(4)
	ok(coop.members.size() == 1 and is_instance_valid(coop.join_panel), "join panel > Remove: player 3 left, the panel is still up")
	await tap(1, JOY_BUTTON_BACK)  # View on a joined pad leaves (from the join panel)
	await frames(3)
	ok(coop.members.is_empty(), "View on player 2's pad in the join panel leaves")
	await tap(1, JOY_BUTTON_START)
	await tap(1, JOY_BUTTON_A)
	await dressed(1, coop)
	ok(coop.members.size() == 1 and coop.members[0].device == 1, "player 2 joins again")
	p2 = coop.members[0].rider if coop.members.size() > 0 else null
	coop.close_join()
	main.menus.close_pause()
	await frames(5)
	await process_frame
	ok(coop.split_active() and pictures(coop).size() == 2, "back to two views")
	var seats2: Control = coop.pad_row()
	ok(seats2.get_children().filter(func(g): return g.joined).size() == 2 and seats2.get_child(3).label == "Press Start", "seats: two taken, the rest say Press Start")
	seats2.free()
	coop.set_stacked_pref(true)
	await frames(3)
	await process_frame
	var sb1: Control = coop._p1.box
	var sb2: Control = coop.members[0].view.box
	ok(sb1.position.y < sb2.position.y and absf(sb1.size.x - sb2.size.x) < 2.0 and sb1.size.x > vs.x * 0.9, "stacked: top and bottom (%s / %s)" % [sb1.get_rect(), sb2.get_rect()])
	coop.set_stacked_pref(false)
	await frames(3)
	await process_frame
	ok(coop._p1.box.position.x < coop.members[0].view.box.position.x, "side by side again")
	ok(not main.leave_online(), "offline: Leave co-op has nothing to close")
	# --- leave ------------------------------------------------------------------------------------------------------
	coop.leave(2)
	await frames(5)
	await process_frame
	ok(coop.members.is_empty() and not is_instance_valid(p2) or p2.is_queued_for_deletion(), "player 2 left")
	ok(not coop.split_active() and not main.get_viewport().disable_3d, "single view restored")
	ok(not InputMap.has_action("p2_jump") and not Engine.has_meta("coop_pads"), "player 2's actions and pad released")
	ok(hud != null and not hud.area.has_area(), "HUD back to the whole screen")
	s1 = p1.global_position
	await drive(0, 1.5)
	ok(flat(p1.global_position, s1) > 1.0, "single player again: pad 0 drives player 1")
	# --- Pause > Friends > Invite online friends / Stop inviting (a local relay) --------------------------------------
	var port := 18000 + randi() % 2000
	var relay_pid := OS.create_process("python3", [ProjectSettings.globalize_path("res://../server/relay/relay.py"), "--port", str(port)])
	OS.set_environment("SRS_RELAY_URL", "ws://127.0.0.1:%d/" % port)
	await create_timer(1.5).timeout
	main.menus.open_pause()
	await frames(3)
	main.menus.open_friends()
	await frames(3)
	var inv: Button = main.menus.friends_ui.find_child("Invite", true, false)
	ok(inv != null and not inv.disabled, "Friends has Invite online friends")
	if inv: inv.pressed.emit()
	var net: Node = root.get_node("Net")
	var t0 := Time.get_ticks_msec()
	while net.room == "" and Time.get_ticks_msec() - t0 < 20000: await process_frame
	await frames(4)
	var code_l: Label = main.menus.friends_ui.find_child("RoomCode", true, false) if is_instance_valid(main.menus.friends_ui) else null
	ok(net.online() and net.room.length() == 5 and code_l != null and code_l.text == net.room, "Invite: room %s open, its code shown big" % net.room)
	ok(main.me() != null and main.me().name == "1", "player 1 rides on as the room's first rider")
	main.menus.close_pause()
	await frames(4)
	ok(net.info.visible and net.info.text.begins_with("Room %s · 1 rider" % net.room), "the room pill: '%s'" % net.info.text.get_slice("\n", 0))
	await tap(1, JOY_BUTTON_START)
	await frames(2)
	ok(coop._choosers.is_empty() and coop.members.is_empty(), "online: an extra pad's Start does not join")
	main.menus.open_pause()
	await frames(3)
	main.menus.open_friends()
	await frames(3)
	var stop: Button = main.menus.friends_ui.find_child("StopInviting", true, false)
	ok(stop != null, "Friends has Stop inviting")
	if stop: stop.pressed.emit()
	await frames(6)
	ok(not net.online() and main.me() != null and is_instance_valid(main.menus.friends_ui) and main.menus.friends_ui.find_child("Invite", true, false) != null, "Stop inviting: solo again, Invite offered again")
	main.menus.close_pause()
	await frames(10)
	s1 = main.me().global_position
	await drive(0, 1.5)
	ok(flat(main.me().global_position, s1) > 1.0, "after inviting: pad 0 drives player 1")
	OS.kill(relay_pid)
	var bad := errors.filter(func(e): return "signal is being emitted" in e or "Lambda capture" in e or "was freed" in e)
	ok(bad.is_empty(), "no freed-while-emitting errors %s" % [bad.slice(0, 3)])
	print("LOCAL_COOP %s (%d failed)" % ["PASS" if fails == 0 else "FAIL", fails])
	quit(1 if fails else 0)
