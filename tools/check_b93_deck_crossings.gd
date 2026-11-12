extends SceneTree
# b93 root-cause regression: the real Player body (its own capsule, layers, mask and kerb-step move, in the
# real streamed Story world: Terrain3D's collider, the deck colliders) crosses every deck the terrain used to poke
# through - the Eugenia Duke bridge and the SRT trusses - both ways, at a walk and at riding speed, starting on the
# approach 3 m before the deck and ending 3 m past it. tools/b93_deck_audit.gd lists the decks.
#   tools/run_check.sh --timeout=1500 check_b93_deck_crossings        (-- --only=eugenia for one deck)
var checks := 0
var failures := 0
var host: Node
func check(ok: bool, text: String, detail: Variant = ""):
	checks += 1; failures += int(not ok)
	print("B93_DECKS ", "PASS " if ok else "FAIL ", text, " ", detail)
func _initialize(): call_deferred("run")
func frames(n := 3):
	for i in n: await process_frame
func run():
	var only := ""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--only="): only = arg.trim_prefix("--only=")
	load("res://world/env.gd").save_quality("High")
	host = load("res://main.tscn").instantiate(); host.SAVE = "user://b93-decks.json"; root.add_child(host); await frames(2)
	host.save.free_play = true; host.save.new_slot = false; host.save.done = ["q_mike_pizza"]; host.save.story_completed = ["q_mike_pizza"]; host.save.owned = ["bike"]
	await host.begin(false)
	var deadline := Time.get_ticks_msec() + 400000
	while not (host.world_ready and host.me() != null and host.content != null) and Time.get_ticks_msec() < deadline: await process_frame
	check(host.world_ready and host.me() != null, "Story world boots")
	if not host.world_ready or host.me() == null: quit(1); return
	if host.menus.title_ui: host.menus.hide_title()
	var world: Node = host.get_node("World")
	var rider: CharacterBody3D = host.me()
	var audit = load("res://../tools/b93_deck_audit.gd")
	var result: Dictionary = audit.audit(world)
	check(result.over.is_empty(), "no terrain above any deck in the live world (%d decks)" % int(result.decks), result.over)
	var crossed := 0
	for d: Array in audit.decks(world):
		var name := str(d[0])
		if not (name == "eugenia_duke" or name.begins_with("srt_bridge")) or (only != "" and not name.contains(only)): continue
		var a := Vector3(d[1].x, d[3], d[1].y); var b := Vector3(d[2].x, d[4], d[2].y)
		var L := Vector2(a.x, a.z).distance_to(Vector2(b.x, b.z))
		for reverse in [false, true]:
			var start: Vector3 = b if reverse else a
			var goal: Vector3 = a if reverse else b
			var forward := Vector3(goal.x - start.x, 0, goal.z - start.z).normalized()
			for speed in [4.5, 9.0]:
				var from := start - forward * 3.0
				var began := Time.get_ticks_msec()
				host.teleport(Vector3(from.x, 0, from.z))
				await frames(2)
				while host.travel_pending and Time.get_ticks_msec() - began < 60000: await process_frame
				world.update_colliders([rider.global_position])
				rider.set_physics_process(false)
				rider.global_position = Vector3(from.x, world.ground_y(Vector2(from.x, from.z)) + 0.15, from.z)
				for i in 6: await physics_frame
				var off_deck := 0.0
				var progress := 0.0
				var dt := 1.0 / Engine.physics_ticks_per_second
				rider.velocity = Vector3.ZERO
				for frame in 1500:
					await physics_frame
					# the Player's own move: its capsule, floor snap and kerb step (player.gd _move_with_curb_step), as
					# tools/check_b85_trail_bridge_motion.gd rides it; a truss deck stands the trail's 0.2 m lift over its approach
					rider.velocity = Vector3(forward.x * speed, rider.velocity.y - 24.0 * dt, forward.z * speed)
					rider._move_with_curb_step(dt, rider.is_on_floor())
					progress = (rider.global_position - from).dot(forward)
					if progress > 3.5 and progress < L + 2.5:  # on the deck: the body rides the deck's line, not a mound over it
						off_deck = maxf(off_deck, absf(rider.global_position.y - lerpf(start.y, goal.y, clampf((progress - 3.0) / L, 0.0, 1.0))))
					if progress > L + 6.0: break
				rider.set_physics_process(true)
				crossed += int(progress > L + 6.0)
				check(progress > L + 6.0 and off_deck < 0.45, "%s %s at %.1f m/s: the Player crosses from the approach to 3 m past the deck" % [name, "east to west" if reverse else "west to east", speed], [snappedf(progress, .1), "of", snappedf(L + 6.0, .1), "off deck line", snappedf(off_deck, .01), rider.global_position.snapped(Vector3.ONE * .1)])
	print("B93_DECKS RESULT checks=", checks, " failures=", failures, " crossings=", crossed)
	host.free(); await frames()
	quit(int(failures > 0))
