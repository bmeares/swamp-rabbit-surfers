extends SceneTree

func _initialize() -> void:
	call_deferred("_run")

func _check(ok: bool, message: String) -> bool:
	if not ok:
		push_error("COMPACT_CHUNKS_FAIL: " + message)
		quit(1)
		return false
	return true

func _wait_for_chunk(game: Node, id: Vector2i) -> void:
	for _frame in 300:
		game._update_chunks(game.rider.global_position)
		if game._chunks.has(id): return
		await physics_frame
	if not _check(game._chunks.has(id), "chunk %s asynchronously loads" % [id]): return

func _run() -> void:
	var packed := load("res://compact_main.tscn") as PackedScene
	if not _check(packed != null, "compact scene loads"): return
	var game := packed.instantiate()
	root.add_child(game)
	await process_frame
	await game._start_game()
	if not _check(game.world_ready and game._chunks.size() >= 9, "initial chunk ring is ready before play"): return
	var start_ids: Array = game._loaded_chunk_ids.duplicate()
	var rider = game.rider
	rider.set_physics_process(false)
	rider.mode = "bike"
	rider.speed = 0.0
	rider.velocity = Vector3.ZERO
	rider.rotation.y = -PI / 2.0
	rider.global_position = Vector3(-99.0, 1.0, -150.0)
	await _wait_for_chunk(game, Vector2i(-1, -2))
	rider.set_physics_process(true)
	Input.action_press("move_forward")
	for _frame in 50: await physics_frame
	Input.action_release("move_forward")
	print("CURB_TEST position=%s on_floor=%s" % [rider.global_position, rider.is_on_floor()])
	if not _check(rider.global_position.x > -94.0 and rider.global_position.x < -88.0, "bike rides across curb and rests on asphalt"): return
	if not _check(rider.is_on_floor() and rider.global_position.y > 0.04, "bike capsule is supported at the raised road surface"): return

	rider.set_physics_process(false)
	rider.mode = "ebike"
	rider.speed = 0.0
	rider.velocity = Vector3.ZERO
	rider.rotation.y = -PI / 2.0
	rider.global_position = Vector3(-132.0, 1.0, -192.0)
	await _wait_for_chunk(game, Vector2i(-2, -2))
	rider.set_physics_process(true)
	Input.action_press("move_forward")
	for _frame in 90: await physics_frame
	Input.action_release("move_forward")
	print("SEAM_TEST position=%s on_floor=%s" % [rider.global_position, rider.is_on_floor()])
	if not _check(rider.global_position.x > -128.0, "ebike crosses the physical chunk seam"): return
	if not _check(rider.is_on_floor() and rider.global_position.y > 0.04, "road collider supports the ebike across seam"): return
	var forward_ids: Array = game._loaded_chunk_ids.duplicate()
	rider.speed = 0.0
	rider.rotation.y = PI / 2.0
	Input.action_press("move_forward")
	for _frame in 90: await physics_frame
	Input.action_release("move_forward")
	if not _check(rider.global_position.x < -128.0, "ebike reverses across the seam"): return
	if not _check(game._loaded_chunk_ids.has(Vector2i(-2, -2)), "reverse chunk remains preloaded"): return

	rider.set_physics_process(false)
	rider.mode = "jetpack"
	rider.velocity = Vector3(20.0, 0.0, 0.0)
	rider.global_position = Vector3(127, 40, -64)
	game._update_chunks(rider.global_position)
	if not _check(game._stream_chunk == Vector2i(0, -1), "forward flight uses stable chunk id"): return
	await _wait_for_chunk(game, Vector2i(1, -1))
	rider.global_position = Vector3(129, 40, -64)
	game._update_chunks(rider.global_position)
	if not _check(game._stream_chunk == Vector2i(1, -1), "forward flight advances at seam"): return
	if not _check(game._loaded_chunk_ids.has(Vector2i(0, -1)), "crossed flight chunk retained"): return
	rider.velocity = Vector3(-20.0, 0.0, 0.0)
	rider.global_position = Vector3(127, 40, -64)
	game._update_chunks(rider.global_position)
	if not _check(game._stream_chunk == Vector2i(0, -1), "flight reversal returns to prior chunk"): return
	if not _check(game._chunks[Vector2i(0, -1)].visible, "nearby detail visible after reversal"): return
	print("COMPACT_CHUNKS_PASS start=%d forward=%d reverse=%d" % [start_ids.size(), forward_ids.size(), game._loaded_chunk_ids.size()])
	game.queue_free()
	await process_frame
	await process_frame
	quit()
