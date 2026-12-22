# Actual-host activity fixture: isolated user data, real input and round execution.
extends "res://../tools/check_b24_world_missions.gd"
var batting
var original_camera: Camera3D
var gate: Vector3
var old_frozen: bool
func open_batting(saved: Dictionary = {}, practice := false):
	life.show_panel("Batting fixture", "")
	module.session = {"quest":"q_shannon_tour","step":0,"practice":practice,"spec":{"activity":"batting"},"saved":saved,"dirty":false}
	module.session_panel = life.panel
	module.session_panel.tree_exiting.connect(module._panel_exiting.bind(module.session_panel))
	batting = load("res://content/mission_batting.gd").new(module)
	module.batting_game = batting
	batting.build()
	batting.set_process(false)

func deliver_pitch(hit: bool, kind := "keyboard"):
	await process_frame
	await process_frame
	batting._process(1.01)
	await process_frame
	check(batting.phase == "pitch" and not batting.swing_button.disabled, "windup reveals incoming pitch and enables swing")
	batting._process(batting.duration(batting.pitch))
	check(batting.ball.position.distance_to(batting.target(batting.pitch)) < .02, "visible ball arrives at actual timing ring")
	if hit:
		var before: int = batting.contacts
		check(batting.swing_button.get_global_rect().size.y >= 44, "touch swing has a readable target")
		if kind == "keyboard":
			var event := InputEventKey.new()
			event.pressed = true
			event.keycode = KEY_SPACE
			Input.parse_input_event(event)
		elif kind == "gamepad":
			var event := InputEventJoypadButton.new()
			event.pressed = true
			event.button_index = JOY_BUTTON_A
			Input.parse_input_event(event)
		else:
			var down := InputEventScreenTouch.new()
			down.index = 2
			down.pressed = true
			down.position = batting.swing_button.get_global_rect().get_center()
			root.push_input(down, true)
			await process_frame
			var up := InputEventScreenTouch.new()
			up.index = 2
			up.position = down.position
			root.push_input(up, true)
		await process_frame
		if not is_instance_valid(batting):
			check(false,"input unexpectedly closed activity")
			quit(1)
			return
		check(batting.contacts == before + 1 and batting.phase == "flight", kind + " input actually hits incoming pitch")
		batting.swing()
		check(batting.contacts == before + 1, "one swing cannot duplicate contact")
		var ball_at: Vector3 = batting.ball.position
		batting._process(.2)
		check(batting.ball.position.z < ball_at.z and batting.follow > 0, "contact sends ball away and bat follows through")
		batting._process(1.5)
	else: batting._process(.3)
	batting._process(.91)

func run():
	load("res://world/env.gd").save_quality("Basic")
	host = load("res://main.tscn").instantiate()
	root.add_child(host)
	await process_frame
	host._offline()
	await process_frame
	host.menus.hide_title()
	host.save.free_play = false
	host.save.done = ["q_mike_pizza"]
	host.save.story_completed = ["q_mike_pizza"]
	host.save.owned = ["bike"]
	host.save.quests = {"q_shannon_tour":{"step":0,"n":0.0}}
	host.econ[1] = host.save
	content = host.content
	life = host.lifestyle
	module = host.world_missions
	player = host.me()
	player.set_physics_process(false)
	content.set_physics_process(false)
	module.set_process(false)
	content.zones_enabled = false
	life.director.set_process(false)
	life.director.queue.clear()
	original_camera = root.get_camera_3d()
	player.global_position = content.place("story:world_fluor_coach")
	gate = player.global_position
	old_frozen = host.env.frozen
	root.disable_3d = false
	open_batting()
	check(batting.phase == "intro" and host.env.frozen and player.visible and not player.is_physics_processing(), "teaching intro parks player and freezes clock")
	check(player.global_position.distance_to(batting.to_global(batting.BOX)) < .01 and is_instance_valid(batting.coach), "she stands in the batter's box herself, and the coach on the mound")
	check(batting.camera.current, "stadium camera takes control")
	for size in [Vector2i(720,1280),Vector2i(1280,720),Vector2i(1280,800)]:
		root.size = size
		await process_frame
		await process_frame
		for button in [batting.start_button, batting.close_button]:
			check(root.get_visible_rect().encloses(button.get_global_rect()), "activity button fits " + str(size))
		for panel in [batting.top_panel, batting.bottom_panel]:
			check(root.get_visible_rect().encloses(panel.get_global_rect()), "activity panel fits " + str(size))
	if "--render" in OS.get_cmdline_user_args():
		for shape in [Vector2i(1280,720),Vector2i(720,1280)]:
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
			DisplayServer.window_set_size(shape)
			root.size = shape
			batting.begin()
			batting._process(1.01)
			batting._process(batting.duration(0) * .72)
			for frame in 40: await process_frame
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png("res://../build/b28-batting-qa/action-%dx%d.png" % [shape.x,shape.y])
			batting.phase = "intro"
			batting._update_ui()
	batting.begin()
	await deliver_pitch(true)
	await deliver_pitch(true,"gamepad")
	var saved: Dictionary = JSON.parse_string(JSON.stringify(host.save.quests.q_shannon_tour.world_activity))
	check(saved.pitch == 2 and saved.contacts == 2, "completed pitches serialize as checkpoint")
	batting._close()
	await process_frame
	check(player.visible and player.global_position == gate and host.env.frozen == old_frozen and not player.parked, "cancel restores player position visibility clock and movement")
	check(root.get_camera_3d() == original_camera, "cancel restores original camera")
	open_batting(saved)
	check(batting.pitch == 2 and batting.contacts == 2 and batting.phase == "intro", "JSON reload resumes between pitches")
	batting.begin()
	await deliver_pitch(true,"touch")
	await deliver_pitch(true)
	for i in 6: await deliver_pitch(false)
	check(batting.phase == "results" and batting.contacts == 4 and batting.complete_button.visible, "four contacts in ten pitches passes generous goal")
	await process_frame
	await process_frame
	for shown in [batting.top_panel, batting.bottom_panel, batting.start_button, batting.complete_button, batting.close_button]:
		check(root.get_visible_rect().encloses(shown.get_global_rect()), "the result and its three buttons stay on the screen")
	check(host.save.quests.q_shannon_tour.step == 0, "results await explicit acceptance")
	var old_round = batting
	batting.complete()
	old_round.complete()
	check(host.save.quests.q_shannon_tour.step == 1, "accepted result advances exact step once")
	check(not host.save.quests.q_shannon_tour.has("world_activity"), "completion clears round checkpoint")
	await process_frame
	host.save.quests.q_shannon_tour.step = 0
	open_batting()
	batting.begin()
	batting._process(1.01)
	batting.swing()
	check(batting.contacts == 0 and batting.feedback.text.contains("Early"), "early swing is a real miss with teaching feedback")
	batting._process(3.0)
	batting._process(1.0)
	for i in 9: await deliver_pitch(false)
	check(batting.phase == "results" and not batting.complete_button.visible, "failed round cannot advance mission")
	batting.begin()
	check(batting.pitch == 0 and batting.contacts == 0 and batting.score == 0, "retry starts a fresh round")
	batting._close()
	await process_frame
	host.save.quests.q_shannon_tour.step = 0
	open_batting()
	var accept := InputEventJoypadButton.new()
	accept.pressed = true
	accept.button_index = JOY_BUTTON_A
	Input.parse_input_event(accept)
	await process_frame
	check(batting.phase == "ready", "gamepad A begins teaching intro")
	Input.parse_input_event(accept)
	await process_frame
	check(is_instance_valid(batting) and batting.phase == "ready", "A during windup cannot accidentally activate Close")
	batting._process(1.01)
	batting._process(batting.duration(0))
	batting.swing()
	batting._close()
	await process_frame
	var disk: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(host.SAVE))
	var contact_save: Dictionary = disk.quests.q_shannon_tour.world_activity
	check(contact_save.pitch == 1 and contact_save.contacts == 1, "disk save mid-flight consumes contacted pitch exactly once")
	open_batting(contact_save)
	check(batting.pitch == 1 and batting.contacts == 1, "mid-flight disk resume retains contact and skips original pitch")
	batting._close()
	await process_frame
	host.save.done.append("q_shannon_tour")
	host.save.story_completed.append("q_shannon_tour")
	var bucks_before: int = host.save.bucks
	var step_before: int = host.save.quests.q_shannon_tour.step
	open_batting({},true)
	batting.begin()
	for index in 10: await deliver_pitch(index < 4, "touch" if index == 0 else "keyboard")
	check(batting.phase == "results" and batting.complete_button.visible,"completed quest can replay real batting round")
	batting.complete()
	check(host.save.bucks == bucks_before and host.save.quests.q_shannon_tour.step == step_before,"practice result never repeats payout or advances story")
	var best_disk: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(host.SAVE))
	check(int(best_disk.batting_best.q_shannon_tour.score) >= 400,"personal best persists on disk through replay")
	await process_frame
	host.queue_free()
	await process_frame
	print("B28_BATTING COMPLETE assertions=",assertions," failures=",failures)
	quit(int(failures > 0))
