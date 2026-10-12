extends SceneTree
# tools/run_check.sh check_vehicle_selector_layout
# Native screenshot fixture: godot --path game -s ../tools/check_vehicle_selector_layout.gd -- --render=/tmp/ride-picker
const SELECTOR_PATH := "res://ui/vehicle_selector.gd"
const CONFIGS := [
	["deck_standard", Vector2i(1280, 800), 1.2],
	["deck_large", Vector2i(1280, 800), 1.44],
	["deck_larger", Vector2i(1280, 800), 1.584],
	["phone_portrait", Vector2i(390, 844), 1.15],
	["phone_landscape", Vector2i(844, 390), 1.15],
]
var fails := 0
var render_dir := ""
class Rider extends Node:
	var _mode_armed := true
	var mode := "walk"
	func select_vehicle(id: String): mode = id

func _initialize(): call_deferred("run")
func frames(count := 5):
	for i in count: await process_frame
func ok(condition: bool, label: String):
	print("VEHICLE_LAYOUT ", "PASS " if condition else "FAIL ", label)
	if not condition: fails += 1
func action(selector: Node, name: String):
	var event := InputEventAction.new()
	event.action = name
	event.pressed = true
	selector._unhandled_input(event)
	await frames()
func run():
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--render="): render_dir = arg.trim_prefix("--render=")
	if render_dir != "": DirAccess.make_dir_recursive_absolute(render_dir)
	for child in root.get_children(): child.process_mode = Node.PROCESS_MODE_DISABLED
	var rider := Rider.new()
	root.add_child(rider)
	var script: Script = load(SELECTOR_PATH)
	var selector: CanvasLayer = script.new(rider)
	root.add_child(selector)
	await frames()
	var options := []
	for id in script.NAMES:
		options.append({"id": id, "available": id != "ebike", "current": id == "walk"})
	for cfg in CONFIGS:
		root.size = cfg[1]
		root.content_scale_factor = cfg[2]
		load("res://ui/input_prompts.gd").last_device = "pad" if String(cfg[0]).begins_with("deck") else "touch"
		if render_dir != "":
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
			DisplayServer.window_set_size(cfg[1])
		selector.open_selector(options)
		await frames(10)
		var bounds := Rect2(Vector2.ZERO, root.get_visible_rect().size)
		ok(bounds.grow(-8).encloses(selector.panel.get_global_rect()), "%s: full panel fits with safe margins %s in %s" % [cfg[0], selector.panel.get_global_rect(), bounds])
		ok(bounds.encloses(selector.title.get_global_rect()) and bounds.encloses(selector.hint.get_global_rect()), "%s: heading and hold/release hint stay on screen" % cfg[0])
		var visible_scroll: Rect2 = selector.ride_scroll.get_global_rect().grow(1)
		var start: int = selector.selected
		var reached := {}
		for step in options.size():
			await action(selector, "ui_down")
			var selected: Button = selector.buttons[selector.selected]
			reached[selector.selected_id()] = true
			ok(selector.choices[selector.selected].available and visible_scroll.encloses(selected.get_global_rect()), "%s: controller selection %s scrolls fully into view" % [cfg[0], selector.selected_id()])
		ok(reached.size() == options.size() - 1 and selector.selected != start, "%s: every unlocked ride is reachable and locked rides are skipped" % cfg[0])
		if render_dir != "" and DisplayServer.get_name() != "headless":
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png(render_dir.path_join(cfg[0] + ".png"))
		await action(selector, "ui_cancel")
		ok(not selector.is_open, "%s: B/Esc cancels the chooser" % cfg[0])
	# The same chooser adjusts when the window changes while the button remains held.
	root.size = Vector2i(1280, 800)
	root.content_scale_factor = 1.2
	selector.open_selector(options)
	await frames()
	root.size = Vector2i(640, 360)
	await frames(10)
	ok(Rect2(Vector2.ZERO, root.get_visible_rect().size).grow(-8).encloses(selector.panel.get_global_rect()), "open chooser refits after viewport resize")
	selector.hide_selector()
	selector.open_selector(options.slice(0, 2))
	await frames()
	ok(selector.rows.get_child_count() == 2 and selector.buttons.size() == 2, "reopening removes stale rows before measuring layout")
	print("VEHICLE_LAYOUT COMPLETE failures=", fails)
	quit(int(fails > 0))
