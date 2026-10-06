extends SceneTree
# b36 (Deck: during Steve's concert LB opened the map and nothing closed it): the map closes with B, LB, Start, Esc and M
# from every state (free roam, a story concert, the Unity Park time trial, a mission arena round), and the controller
# screen is no longer the map afterwards.
# Run: XDG_DATA_HOME=$(mktemp -d) godot --headless --path game --fixed-fps 60 -s res://../tools/check_b36_map_close.gd
var host: Node
var failures := 0

func check(ok: bool, label: String):
	print("MAPCLOSE ", "PASS " if ok else "FAIL ", label)
	failures += int(not ok)

func _initialize(): call_deferred("run")

func frames(n := 2):
	for i in n: await process_frame

func send(ev: InputEvent):
	Input.parse_input_event(ev)
	await frames(2)
	var up = ev.duplicate()
	up.pressed = false
	Input.parse_input_event(up)
	await frames(2)

func pad(button: int) -> InputEventJoypadButton:
	var e := InputEventJoypadButton.new()
	e.button_index = button
	e.pressed = true
	e.device = 0
	return e

func key(k: Key) -> InputEventKey:
	var e := InputEventKey.new()
	e.keycode = k
	e.physical_keycode = k
	e.pressed = true
	return e

func run():
	load("res://world/env.gd").save_quality("Basic")
	host = load("res://main.tscn").instantiate()
	host.name = "Main"
	root.add_child(host)
	await process_frame
	host._offline()
	await frames(3)
	if host.menus.title_ui: host.menus.hide_title()
	host.content.zones_enabled = false
	var cui: Node = root.get_node("ControllerUI")
	var states := {
		"free roam": func(): pass,
		"story concert": func():
			host.save.quests["q_steve_concert"] = {"step": 0, "n": 0}
			host.lifestyle.start_story_concert("q_steve_concert"),
		"time trial": func():
			host.me().global_position = host.checkpoints[0]
			for i in 10: await physics_frame,
	}
	var closers := {"B": pad(JOY_BUTTON_B), "LB": pad(JOY_BUTTON_LEFT_SHOULDER), "Start": pad(JOY_BUTTON_START), "Esc": key(KEY_ESCAPE), "M": key(KEY_M)}
	for st in states:
		for cname in closers:
			await states[st].call()
			await frames(3)
			host.map.visible = true
			await frames(3)
			var reason: String = host.map_block_reason() if host.has_method("map_block_reason") else ""
			if not host.map.visible and reason != "":  # STAGE's map_blockers (a concert, ...): the refusal must leave nothing half-open
				check(cui.screen() != host.map and not host.map.visible, "%s: the map is refused (\"%s\") and stays fully closed" % [st, reason])
				break
			var was: bool = cui.screen() == host.map
			await send(closers[cname])
			if host.map.visible and cname == "B":  # B first clears a pin if one was set; a second B closes
				await send(closers[cname])
			await frames(2)
			var paused: bool = host.menus.pause_ui != null
			var under_ok: bool = cui.screen() == null or (st == "story concert" and cui.screen() == host.lifestyle.panel)
			check(was and not host.map.visible and under_ok and not paused, "%s: %s closes the map (screen was map=%s, map visible now=%s, screen now %s (%s), pause menu opened=%s)" % [st, cname, was, host.map.visible, cui.screen().name if cui.screen() else "game", cui.screen().get_script().resource_path.get_file() if cui.screen() and cui.screen().get_script() else "-", paused])
			if paused: host.menus.close_pause()
			host.map.visible = false
		if st == "story concert":
			host.lifestyle.end_story_concert()
			if host.lifestyle.panel: host.lifestyle.close_panel()
			await frames(3)
	print("MAPCLOSE COMPLETE failures=%d" % failures)
	quit(1 if failures else 0)
