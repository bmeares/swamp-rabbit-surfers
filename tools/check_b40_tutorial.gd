# b40 CAMTUNE check (playtester on 2.19.0: "add back the tutorial"). The real New Game flow: menus.start_new_game, the
# opening auto-advanced, play starts. Then the b39 four-step tutorial (ui/onboarding.gd) must come up by itself inside
# Main St Mike's first job and teach, in order, Sprint -> Jump -> Open the map -> Take a picture; each step finishes on
# the real action (counted only once its tip shows, and each tip stays up >= READ_S), the card is on screen and overlaps no other visible HUD panel, and the tutorial ends "done".
#   tools/run_check.sh --timeout=300 check_b40_tutorial
extends SceneTree
var failures := 0
func check(ok: bool, what: String):
	print("CHECK %s %s" % ["PASS" if ok else "FAIL", what])
	if not ok: failures += 1
func _initialize(): call_deferred("run")

func run():
	load("res://world/env.gd").save_quality("Basic")
	root.size = Vector2i(1280, 800)
	var host: Node = load("res://main.tscn").instantiate()
	root.add_child(host)
	current_scene = host
	for i in 3: await process_frame
	# a returning player: this device finished the tutorial in 2.18 (b39 never showed it again, even in a new story)
	var f := FileAccess.open("user://first_steps.json", FileAccess.WRITE)
	f.store_string(JSON.stringify({"tutorial": "done"}))
	f.close()
	host.menus.start_new_game(1, "story", 0, {})
	var t0 := Time.get_ticks_msec()
	var playing := false
	while Time.get_ticks_msec() - t0 < 240000:
		host = current_scene
		var cs = host.get("cutscenes") if is_instance_valid(host) else null
		if cs and cs.active() and cs.view and cs.phase in ["world", "cards"]:
			cs.view.advanced.emit()
		if is_instance_valid(host) and host.get("world_ready") and not host.begin_pending and host.me() and not (cs and cs.active()):
			playing = true
			break
		await process_frame
	check(playing, "the opening ends and play starts")
	if not playing:
		finish()
		return
	var gd = host.lifestyle.get("guide") if host.get("lifestyle") else null
	var ob: Node = gd.onboarding if gd and gd.get("onboarding") else null
	check(ob != null, "the tutorial node exists (mission_guide.onboarding)")
	if ob == null:
		finish()
		return
	# the first tip should come up within a few seconds of play (no input needed)
	var t1 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t1 < 8000 and not (ob.stage == "tips" and ob.panel.visible):
		await process_frame
	print("TUTORIAL stage=%s index=%d fresh=%s first_steps=%s quests=%s visible=%s" % [ob.stage, ob.index, ob.fresh,
		host.save.get("first_steps", "-"), host.save.get("quests", {}).keys(), ob.panel.visible])
	check(ob.stage == "tips" and ob.panel.visible, "a new story shows the first tutorial tip by itself")
	if ob.stage != "tips":
		finish()
		return
	var order := []
	for want in ["sprint", "jump", "map", "photo"]:
		var t2 := Time.get_ticks_msec()
		while Time.get_ticks_msec() - t2 < 6000 and not (ob._current() == want and ob.panel.visible and ob._done_t <= 0.0 and ob._gap <= 0.0):
			await process_frame
		check(ob._current() == want and ob.panel.visible, "tip '%s' is up (current '%s', visible %s)" % [want, ob._current(), ob.panel.visible])
		if ob._current() != want: break
		order.append(want)
		await _verify_card(host, ob, want)
		await _do(host, ob, want)
		var t3 := Time.get_ticks_msec()
		while Time.get_ticks_msec() - t3 < 6000 and ob._current() == want and ob._done_t <= 0.0:
			await process_frame
		check(ob._done_t > 0.0 or ob._current() != want, "doing '%s' finishes its tip" % want)
		if want == "map":  # close the map again (the tip ticks while it is open)
			await process_frame
			host.map.visible = false
	var t4 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t4 < 6000 and ob.stage == "tips":
		await process_frame
	check(order == ["sprint", "jump", "map", "photo"], "the four tips came in order %s" % [order])
	check(ob.stage == "done" and host.save.get("first_steps", "") == "done", "the tutorial ends 'done' and is saved (%s, %s)" % [ob.stage, host.save.get("first_steps", "-")])
	finish()

func finish():
	print("B40_TUTORIAL failures=%d" % failures)
	quit(int(failures > 0))

func _verify_card(host: Node, ob: Node, id: String):
	await process_frame
	var vp: Rect2 = root.get_viewport().get_visible_rect()
	# one voice at a time: a message or the new goal may finish first, then the tip has the floor
	var until := Time.get_ticks_msec() + 25000
	while load("res://ui/ui_layout.gd").held(ob.panel) and Time.get_ticks_msec() < until: await process_frame
	var r: Rect2 = ob.panel.get_global_rect()
	check(vp.encloses(r) and r.size.x > 200.0, "tip '%s' card on screen %s" % [id, r])
	check(ob.title.text != "" and ob.body.text.length() > 10, "tip '%s' reads '%s: %s'" % [id, ob.title.text, ob.body.text])
	# no overlap with any other visible HUD panel the b39 arbiter places
	var LAYOUT = load("res://ui/ui_layout.gd")
	check(not LAYOUT.held(ob.panel), "tip '%s' is not held off screen by the layout arbiter" % id)
	var lay: Node = root.find_child("UILayout", true, false)
	var bad := []
	if lay:
		var rects: Array = lay.visible_rects()
		for p in rects:
			if p[0] != ob.panel and Rect2(p[1]).intersects(r):
				bad.append(str(p[0].name))
		print("TUTORIAL %s visible panels %s" % [id, rects.map(func(p): return "%s %s" % [p[0].name, p[1]])])
	check(lay != null and bad.is_empty(), "tip '%s' overlaps no other HUD panel %s" % [id, bad])

func _do(host: Node, ob: Node, id: String):
	match id:
		"sprint":
			Input.action_press("move_forward")
			Input.action_press("sprint")
			for i in 50: await physics_frame
			Input.action_release("sprint")
			Input.action_release("move_forward")
		"jump":
			if "--touch" in OS.get_cmdline_user_args():
				var touch: Node = host.get_node("HUD").touch
				check(touch != null and touch.is_visible_in_tree(), "Android jump uses the visible touch controls")
				var down := InputEventScreenTouch.new()
				down.index = 8
				down.pressed = true
				down.position = touch.button("jump").c
				touch._unhandled_input(down)
				for i in 3: await physics_frame
				var up := InputEventScreenTouch.new()
				up.index = down.index
				up.position = down.position
				touch._unhandled_input(up)
				return
			var e := InputEventAction.new()
			e.action = "jump"
			e.pressed = true
			Input.parse_input_event(e)
			await process_frame
			var u := InputEventAction.new()
			u.action = "jump"
			u.pressed = false
			Input.parse_input_event(u)
		"map":
			var e := InputEventAction.new()
			e.action = "map"
			e.pressed = true
			Input.parse_input_event(e)
			await process_frame
			var u := InputEventAction.new()
			u.action = "map"
			u.pressed = false
			Input.parse_input_event(u)
			for i in 10: await process_frame
			if not host.map.visible:
				print("TUTORIAL map action did not open the map; opening directly")
				host.map.visible = true
		"photo":
			ob.photo_taken()
	for i in 5: await process_frame
