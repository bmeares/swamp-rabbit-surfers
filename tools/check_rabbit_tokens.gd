extends SceneTree
# Use fresh XDG_DATA_HOME. --footing also checks streamed collision and capsule
# clearance at each authored discovery, not just analytical terrain heights.
var failures := 0
func check(ok: bool, label: String):
	print("RABBIT_TOKENS ", "PASS " if ok else "FAIL ", label)
	if not ok: failures += 1
func _initialize(): call_deferred("run")
func run():
	var script = load("res://content/rabbit_tokens.gd")
	check(script != null, "collectibles module parses")
	if script == null: quit(1); return
	load("res://world/env.gd").save_quality("Basic")
	var main = load("res://main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	main._offline()
	await process_frame
	main.menus.hide_title()
	var life = main.lifestyle
	life.director.set_process(false)
	if life.director.panel: life.director.finish(false)
	life.director.queue.clear()
	life.close_panel()
	main.content.close_talk()
	main.content.set_physics_process(false)
	main.content.zones_enabled = false
	var tokens = life.get_node_or_null("RabbitTokens")
	if tokens == null:
		tokens = script.new(); tokens.life = life; life.add_child(tokens)
	tokens.set_process(false)
	var player: CharacterBody3D = main.me()
	player.set_physics_process(false)
	player.parked = false; player.mode = "walk"
	main.save = {"bucks": 25, "owned": [], "found": [], "free_play": true}
	main.econ[1] = main.save.duplicate(true)
	main.SAVE = "user://rabbit_fixture_slot_a.json"
	var world = main.get_node("World")
	tokens.positions.clear()
	tokens.nearest_hint(player.global_position)
	check(tokens.positions.is_empty(), "radar never samples distant terrain heights")
	check(tokens.tokens.size() == 12 and tokens.remaining() == 12, "12 initially undiscovered treasures")
	var seen := []
	for token in tokens.tokens:
		check(token.id not in seen, "stable unique ID " + token.id)
		seen.append(token.id)
		var at: Vector3 = tokens.position_for(token)
		var q := Vector2(at.x, at.z)
		check(at.is_finite() and not world._wet_at(q) and world._poly_at(q).is_empty(), "dry exterior position " + token.id)
		print("TOKEN_SITE ", token.id, " position=", at)
		if "--footing" in OS.get_cmdline_user_args():
			world.terrain.stream(q); world.stream([q], -1.0)
			player.global_position = at + Vector3.UP * 0.1
			world.terrain.cam.global_position = at + Vector3.UP
			for f in 45:
				world.update_colliders([player.global_position])
				await physics_frame
			var space: PhysicsDirectSpaceState3D = world.get_world_3d().direct_space_state
			var ray := PhysicsRayQueryParameters3D.create(at + Vector3.UP * 8, at - Vector3.UP * 4, 1)
			ray.exclude = [player.get_rid()]
			var hit := preload("res://world/ground_ray.gd").intersect(space, ray)
			check(not hit.is_empty(), "physical surface " + token.id)
			if not hit.is_empty():
				var capsule := CapsuleShape3D.new(); capsule.radius = 0.36; capsule.height = 1.8
				var shape := PhysicsShapeQueryParameters3D.new(); shape.shape = capsule
				shape.collision_mask = 1; shape.exclude = [player.get_rid()]
				shape.transform.origin = hit.position + Vector3.UP * 1.0
				var clear := space.intersect_shape(shape, 1).is_empty()
				print("TOKEN_FOOTING ", token.id, " ground=", at.y, " support=", hit.position, " normal=", hit.normal, " clear=", clear)
				check(absf(hit.position.y - at.y) < 0.6 and hit.normal.y > 0.55 and clear, "walkable support and clearance " + token.id)
	var first: Dictionary = tokens.tokens[0]
	var position: Vector3 = tokens.position_for(first)
	player.global_position = position + Vector3.RIGHT * 10
	tokens.positions[first.id] = position + Vector3.UP * 30
	tokens.refresh_at[first.id] = -1.0
	tokens._process(0.2)
	check(tokens.positions[first.id].distance_to(position) < 0.01, "nearby streamed ground refresh replaces stale height")
	check(tokens.visuals.has(first.id), "nearby uncollected coin has visual")
	player.global_position = Vector3(100000,0,100000)
	tokens._process(0.2)
	check(tokens.visuals.is_empty(), "distant coin visuals are culled")
	player.global_position = position
	check(tokens._can_collect(), "outdoor pickup allowed")
	paused = true; tokens.claim(first.id)
	check(main.save.bucks == 25, "pause blocks collection"); paused = false
	life.inside = true; tokens.claim(first.id)
	check(main.save.bucks == 25, "interior blocks collection"); life.inside = false
	main.travel_pending = true; tokens.claim(first.id)
	check(main.save.bucks == 25, "travel blocks collection"); main.travel_pending = false
	life.show_panel("Fixture", "Collectibles wait while a menu is open."); tokens.claim(first.id)
	check(main.save.bucks == 25, "menu blocks collection"); life.close_panel()
	var photo = main.content._photo()
	if photo:
		photo.active = true; tokens.claim(first.id)
		check(main.save.bucks == 25, "photo mode blocks collection"); photo.active = false
	player.global_position = position + Vector3.UP * 5; tokens.claim(first.id)
	check(main.save.bucks == 25, "roof or airborne player cannot collect below")
	player.global_position = position + Vector3.RIGHT * 20; tokens.claim(first.id)
	check(main.save.bucks == 25, "distant claim rejected")
	player.global_position = position; tokens.claim("unknown_token")
	check(main.save.bucks == 25, "unknown ID rejected")
	tokens.claim(first.id)
	check(main.save.bucks == 225 and main.econ[1].bucks == 225, "exact 200 reward and matching host account")
	tokens.claim(first.id)
	check(main.save.bucks == 225 and tokens.remaining() == 11, "duplicate claim is idempotent")
	var persisted: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(main.SAVE))
	check(persisted.bucks == 225 and first.id in persisted.rabbit_tokens, "wallet and token persisted together")
	main.save = persisted; main.econ[1] = persisted.duplicate(true)
	tokens.claim(first.id)
	check(main.save.bucks == 225, "reload cannot award twice")
	main.SAVE = "user://rabbit_fixture_slot_b.json"
	main.save = {"bucks": 0, "owned": [], "found": [], "free_play": true}; main.econ[1] = main.save.duplicate(true)
	tokens.claim(first.id)
	check(main.save.bucks == 200 and tokens.remaining() == 11, "separate slot may discover same token")
	for token in tokens.tokens:
		player.global_position = tokens.position_for(token); tokens.claim(token.id)
	check(main.save.bucks == 2400 and tokens.remaining() == 0, "12 finds award exactly 2400")
	check("all 12" in tokens.nearest_hint(player.global_position), "radar collection complete")
	main.save.rabbit_tokens = []; main.econ[1] = main.save
	check("N " in tokens.nearest_hint(position + Vector3(0,0,10)), "radar north direction and imperial distance")
	check("remain" in tokens.nearest_hint(Vector3(100000,0,100000)), "radar handles no nearby discovery")
	print("RABBIT_TOKENS COMPLETE failures=", failures)
	main.queue_free(); await process_frame
	quit(int(failures > 0))
