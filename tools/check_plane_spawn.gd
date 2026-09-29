# Exercises the live world-data clear-run search at named real places.
# Run with a fresh XDG_DATA_HOME: godot --headless --path game -s ../tools/check_plane_spawn.gd
extends SceneTree

const MAIN = preload("res://main.gd")
const PLAYER = preload("res://player/player.gd")
const FOCUS = preload("res://world/focus.gd")

var bad := 0

func _initialize():
	call_deferred("run")

func run():
	var main: Node3D = MAIN.new()
	main.name = "Main"
	root.add_child(main)
	# The title builds the same WorldBuilder and indices used in play.
	while not main.has_node("World") or main.get_node("World").get("terrain") == null:
		await process_frame
	var p: CharacterBody3D = PLAYER.new()
	p.name = "1"
	p.position = main.ground(Vector2(main.lm.hyatt_regency.x, main.lm.hyatt_regency.z)) + Vector3.UP
	main.players.add_child(p)
	main.menus.hide_title()
	await process_frame
	var downtown: Vector3 = main.lm.hyatt_regency
	var furman: Vector3 = main.lm.furman_lake
	var edge: Vector2 = FOCUS.nearest(Vector2(furman.x - 2000.0, furman.z - 2000.0), 25.0)
	for where in [
		["downtown", Vector2(downtown.x, downtown.z)],
		["Furman", Vector2(furman.x, furman.z)],
		["boundary", edge],
	]:
		main.save.free_play = true
		p.mode = "walk"
		p.global_position = main.ground(where[1]) + Vector3.UP
		var start_ms := Time.get_ticks_msec()
		main._spawn_free_plane(p)
		var elapsed := Time.get_ticks_msec() - start_ms
		var origin: Vector2 = where[1]
		var dest := Vector2(p.global_position.x, p.global_position.z)
		var clear_run := false
		var gear_gap_min := INF
		var gear_gap_max := -INF
		if p.mode == "plane":
			var direction := Vector2(-sin(p.rotation.y), -cos(p.rotation.y))
			var world: Node3D = main.get_node("World")
			var right := direction.orthogonal()
			for tire in [dest + direction * 2.75, dest + right * 1.12, dest - right * 1.12]:
				var gap: float = p.global_position.y + 0.007 - world.ground_y(tire)
				gear_gap_min = minf(gear_gap_min,gap)
				gear_gap_max = maxf(gear_gap_max,gap)
			clear_run = true
			for along in range(0, 91, 10):
				for side in [-6.0, 0.0, 6.0]:
					var sample_at: Vector2 = dest + direction * along + direction.orthogonal() * side
					clear_run = clear_run and FOCUS.contains(sample_at) and world._free_spot(sample_at, false)
					clear_run = clear_run and world.trees_near(sample_at, 3.2).is_empty()
			var base_y: float = world.ground_y(dest)
			clear_run = clear_run and absf(world.ground_y(dest + direction * 85.0) - base_y) < 5.45
		var gear_contact: bool = gear_gap_min >= -0.04 and gear_gap_max <= 0.18
		var valid: bool = p.mode == "plane" and clear_run and gear_contact and FOCUS.contains(dest) and dest.distance_to(origin) <= 1000.0
		print("%-10s %s mode=%s distance=%.1f m clear_90m=%s gear_gap=[%.3f,%.3f] m search=%d ms stream=%d ms total=%d ms" % [where[0], "ok" if valid else "FAIL", p.mode, dest.distance_to(origin), clear_run, gear_gap_min, gear_gap_max, int(p.get_meta("plane_search_ms", -1)), int(p.get_meta("plane_stream_ms", -1)), elapsed])
		bad += int(not valid)
	main.save.free_play = false
	main.save.owned = []
	p.mode = "walk"
	p.global_position = main.apron.origin + Vector3.UP
	var plane: Node3D = main.planes[0]
	plane.visible = true
	p.global_position = plane.global_position + Vector3.RIGHT
	var gated: bool = main._plane_use(p) and p.mode == "walk" and main.msg.contains("pilot licence")
	var before: Vector3 = p.global_position
	main._spawn_free_plane(p)
	gated = gated and p.mode == "walk" and p.global_position == before
	main.save.owned = ["plane"]
	var licensed: bool = main._plane_use(p) and p.mode == "plane"
	print("story gate  %s locked=%s licensed=%s" % ["ok" if gated and licensed else "FAIL", gated, licensed])
	bad += int(not gated or not licensed)
	print("PLANE SPAWN %s" % ("PASS" if bad == 0 else "FAIL (%d)" % bad))
	quit(bad)
