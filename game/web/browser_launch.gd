extends Node
## Web-stage autoload. startGame() can resolve before the first menu has been drawn.

func _ready():
	set_process("--web-smoke" in OS.get_cmdline_user_args())
	await get_tree().process_frame
	await RenderingServer.frame_post_draw
	print("WEB first_frame")


# A browser cannot present an updated loading card until Wasm relinquishes
# the main thread. This runs only inside the staged cold world build.
var _last_frame_ms := 0

func frame_due() -> bool:
	return Time.get_ticks_msec() - _last_frame_ms >= 100

func next_frame():
	await get_tree().process_frame
	# Slow renders and time in background tabs don't count as build work.
	_last_frame_ms = Time.get_ticks_msec()


# Opt-in, read-only observations for test_web.py. The browser sends all input.
var _last := {}

func _process(_delta):
	var scene = get_tree().current_scene
	if scene == null: return
	var state := {}
	var focus := get_viewport().gui_get_focus_owner()
	if focus: state.focus = str(focus.name)
	var actor: Node3D
	if scene.scene_file_path == "res://main.tscn":
		if scene.begin_pending and scene.has_node("World"):
			state.built = roundi(scene.get_node("World").load_progress * 100)
		if scene.menus and is_instance_valid(scene.menus.wardrobe_ui):
			var start: Control = scene.menus.wardrobe_ui.footer.get_node_or_null("Start")
			if start:
				var point := start.get_global_transform_with_canvas() * (start.size / 2)
				var view := start.get_viewport().get_visible_rect().size
				state.start = [point.x, point.y]
				state.viewport = [view.x, view.y]
		if scene.world_ready and not scene.begin_pending and scene.me():
			if scene.cutscenes and scene.cutscenes.active():
				state.mode = "opening"
			else:
				state.mode = "free" if scene.free_play() else "story"
				actor = scene.me()
				state.vehicle = scene.me().mode
				state.input = Input.is_action_pressed("move_forward")
	elif scene.scene_file_path == "res://games/show.tscn":
		state.phase = scene.phase
		state.game = scene.game
		# The card phase starts while the curtain still covers the lobby.
		if scene.phase == "card": state.card_ready = is_instance_valid(scene.stage)
		if scene.phase == "lobby" and scene.place and not scene.curtain.closed:
			state.lobby = scene.place.step
			state.joined = not scene.humans().is_empty()
			if state.lobby == "what": state.choice = scene.place._modes()[scene.place._mode][0]
		if scene.phase == "play" and scene.stage and scene.leader():
			var player = scene.leader()
			actor = scene.stage.av.get(player.id)
			state.input = player.move.x > 0
			if scene.game == "soccer":
				state.charging = scene.stage._charge.get(player.id, 0.0) > 0
				state.kick = scene.stage._kick.get(player.id, [0, 0])[1]
				state.sliding = scene.stage._slide.get(player.id, [0])[0] > 0
	if is_instance_valid(actor):
		var point := actor.global_position
		state.position = [snappedf(point.x, 0.1), snappedf(point.z, 0.1)]
	if state != _last:
		_last = state
		print("WEB smoke ", JSON.stringify(state))
