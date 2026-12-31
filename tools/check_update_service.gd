extends SceneTree
# Uses an isolated XDG_DATA_HOME. Never point this probe at a player's saves.
func _initialize(): call_deferred("run")
func run():
	# Let one frame finish before starting the eight-second HTTP timer.
	# A cold source checkout can spend longer than that loading the autoloads.
	await process_frame
	await process_frame
	var update: Node = root.get_node("GameUpdate")
	update.check_now()
	while update.checking: await process_frame
	if not update.status.contains("up to date"):
		push_error(update.status)
		quit(1)
		return
	print("UPDATE_HTTPS current-version check PASS: ", update.status)
	# Exercise the actual HTTPS content download without changing the public
	# release or production save data. Download goes only to this probe's userdata.
	update.running = "0.0.0"
	update.check_now()
	while update.checking: await process_frame
	if update.manifest.is_empty():
		push_error(update.status)
		quit(1)
		return
	update.download()
	while update.checking: await process_frame
	if not update.ready_to_restart:
		push_error(update.status)
		quit(1)
		return
	print("UPDATE_HTTPS full download PASS: ", update.artifact.bytes, " bytes, verified and selected atomically")
	if "--keep-update" not in OS.get_cmdline_user_args(): update.restore_bundled()
	quit()
