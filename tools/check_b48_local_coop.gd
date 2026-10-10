# b48 LOCAL CO-OP (coop/coop.gd): a second pad (device 1) joins from Pause > Add player, both riders move from their own
# devices only, split views with distinct cameras, the shared camera toggle (and its calm hop back), fast travel brings
# everyone, leaving restores the single view, and single-player input is unchanged.
# Run: XDG_DATA_HOME=$(mktemp -d /tmp/srs-data.XXXXXX) godot --headless --path game -s ../tools/check_b48_local_coop.gd -- --cam
extends SceneTree
var fails := 0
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

func flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()

func drive(device: int, secs: float):
	stick(device, JOY_AXIS_LEFT_Y, -1.0)
	await frames(int(secs * Engine.physics_ticks_per_second))
	stick(device, JOY_AXIS_LEFT_Y, 0.0)
	await frames(10)

func run():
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
	var add: Button = main.menus.pause_ui.find_child("AddPlayer", true, false) if main.menus.pause_ui else null
	ok(add != null and not add.disabled, "Pause has Add player")
	if add: add.pressed.emit()
	await process_frame
	var coop: Node = main.coop
	ok(coop != null and is_instance_valid(coop.join_panel), "Add player opens the join panel")
	ok(root.get_node("ControllerUI").screen() == coop.join_panel, "the join panel is the controller screen (B closes it)")
	await tap(1, JOY_BUTTON_A)
	ok(coop._choosers.has(1), "pad 1 pressing A starts choosing (guest / slot)")
	ok(not Input.is_action_pressed("jump"), "pad 1's A is not player 1's jump")
	await tap(1, JOY_BUTTON_A)  # first choice: Guest
	ok(coop.members.size() == 1 and coop.members[0].device == 1 and coop.members[0].slot == 0, "pad 1 joined as a guest")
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
	await frames(int(2.0 * Engine.physics_ticks_per_second))
	ok(flat(p2.global_position, p1.global_position) < 8.0, "a rider who drifts too far hops back beside player 1")
	coop.set_shared(false)
	await frames(5)
	await process_frame
	ok(coop.split_active() and p2.cam != null and p2.cam.get_viewport() is SubViewport, "split again with player 2's camera")
	# --- a third player on a game slot: the party's Rabbit Bucks reach that slot ------------------------------
	ok(main.create_slot(3, "story"), "slot 3 created")
	var before := int(JSON.parse_string(FileAccess.get_file_as_string("user://slot_3.json")).bucks)
	var m3: Dictionary = coop.join(2, 3)
	await frames(5)
	await process_frame
	ok(not m3.is_empty() and m3.slot == 3 and is_instance_valid(m3.rider), "pad 2 joined on game slot 3")
	ok(coop.split_active() and coop._views.get_children().filter(func(c): return c is SubViewportContainer and c.visible).size() == 3, "three views on a desktop")
	main.save.bucks = int(main.save.get("bucks", 0)) + 50
	coop.save_profiles()
	var after := int(JSON.parse_string(FileAccess.get_file_as_string("user://slot_3.json")).bucks)
	ok(after == before + 50, "player 1 earns 50: slot 3 gets 50 too (%d -> %d)" % [before, after])
	ok(coop.members[0].earned >= 50, "the guest's session earnings count too")
	coop.leave(3)
	await frames(3)
	await process_frame
	ok(coop.members.size() == 1 and coop.split_active(), "player 3 left: two views again")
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
	print("LOCAL_COOP %s (%d failed)" % ["PASS" if fails == 0 else "FAIL", fails])
	quit(1 if fails else 0)
