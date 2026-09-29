# P21 focused settings guard: live scale, persistence and native 2D viewport.
# Run with isolated XDG: godot --headless --path game -s ../tools/check_render_resolution.gd
extends SceneTree

const ENV = preload("res://world/env.gd")

func _initialize() -> void:
	root.size = Vector2i(1280, 720)
	root.content_scale_size = Vector2i(1280, 720)
	var setting := "user://settings.json"
	FileAccess.open(setting, FileAccess.WRITE).store_string(JSON.stringify({"test_sentinel": "retained", "quality": "Low"}))
	var e: Node3D = ENV.new()
	root.add_child(e)
	await process_frame
	var vp := root.get_viewport()
	var output: Vector2i = root.size
	var results := []
	for choice in ["Auto", "1080p", "720p", "480p"]:
		e.set_render_resolution(choice)
		var expected: float = ENV.render_resolution_scale(choice, e.quality, RenderingServer.get_current_rendering_method(), float(output.y), ENV._desktop())
		var actual: float = vp.scaling_3d_scale
		var stored: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(setting))
		var mode_ok: bool = RenderingServer.get_current_rendering_method() == "forward_plus" or vp.scaling_3d_mode == Viewport.SCALING_3D_MODE_BILINEAR
		var ok: bool = absf(actual - expected) < 0.001 and stored.get("render_resolution") == choice and stored.get("test_sentinel") == "retained" and root.size == output and mode_ok
		results.append(ok)
		print("RESOLUTION_ROW %s choice=%s output=%s internal_h=%.1f scale=%.4f mode=%d persisted=%s native_ui=%s" % [
			"PASS" if ok else "FAIL", choice, output, output.y * actual, actual, vp.scaling_3d_mode,
			stored.get("render_resolution"), root.size == output])
	# Headless root windows stay 64x64 regardless of requested size. Exercise
	# the exact visible-window ratios separately while the live setter above
	# proves persistence and the supported Mobile bilinear mode.
	for row in [["1080p", 1080.0, 1.0], ["720p", 1080.0, 2.0 / 3.0], ["480p", 1080.0, 4.0 / 9.0],
		["1080p", 720.0, 1.5], ["720p", 720.0, 1.0], ["480p", 720.0, 2.0 / 3.0]]:
		var actual: float = ENV.render_resolution_scale(row[0], "Low", "mobile", row[1], true)
		var ok: bool = absf(actual - float(row[2])) < 0.001
		results.append(ok)
		print("RESOLUTION_RATIO %s choice=%s output_h=%.0f scale=%.4f" % ["PASS" if ok else "FAIL", row[0], row[1], actual])
	for row in [["Low", 1080.0, 5.0 / 9.0], ["High", 1080.0, 5.0 / 6.0], ["High", 720.0, 1.0]]:
		var actual: float = ENV.render_resolution_scale("Auto", row[0], "mobile", row[1], false)
		var ok: bool = absf(actual - float(row[2])) < 0.001
		results.append(ok)
		print("MOBILE_AUTO %s quality=%s output_h=%.0f scale=%.4f" % ["PASS" if ok else "FAIL", row[0], row[1], actual])
	print("RESOLUTION_RESULT failures=%d" % results.count(false))
	quit(0 if results.all(func(v): return v) else 1)
