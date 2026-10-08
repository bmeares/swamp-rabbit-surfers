extends SceneTree
# b40 CAMTUNE stills and headless asserts (docs/CHECKPOINT-b40-camtune.md).
#   canopy: the bike on the SRT under crowns at Falls Park and Unity Park, "before" (FEEL/MOVE dip + duck, no shader
#           clearance) and "after" (normal height and distance, leaf blobs near the lens and on the sight line shrink away)
#   ride:   a short bike turn at speed with a full stick (roll, lean)
#   tips:   the four tutorial tips in a new story at 1280x800 (keyboard)
# Headless:  tools/run_check.sh --fps --timeout=400 game/camera/tests/render_b40_camtune.gd
# Mac:       ... -s res://camera/tests/render_b40_camtune.gd -- --render --out=/abs/dir [--only=canopy,tips]
var CANOPY: GDScript
var PL: GDScript
var main: Node
var p: CharacterBody3D
var render := false
var out_dir := "user://b40_camtune"
var only := ""
var fails := 0

func check(ok: bool, label: String):
	print("CAMT ", "PASS " if ok else "FAIL ", label)
	fails += int(not ok)

func frames(n: int):
	for i in n: await physics_frame

func shot(name: String, settle := 10):
	if not render: return
	for i in settle: await process_frame
	await RenderingServer.frame_post_draw
	root.get_viewport().get_texture().get_image().save_png(out_dir.path_join(name + ".png"))
	print("CAMT still ", name)

func place(at: Vector3, yaw: float, mode := "bike"):
	for a in ["move_forward", "move_left", "move_right", "sprint", "jump"]: Input.action_release(a)
	p.mode = mode
	p.speed = 0.0
	p.velocity = Vector3.ZERO
	p.rotation = Vector3(0, yaw, 0)
	p.global_position = at + Vector3.UP * 0.3
	p.cam_yaw = 0.0
	p.cam_pitch = deg_to_rad(PL.CAM_PITCH0)
	p._cam_fresh = true
	await frames(30)

func go(xz: Vector2):
	await main.teleport(main.ground(xz) + Vector3.UP)
	await frames(240)

func want(n: String) -> bool:
	return only == "" or n in only.split(",")

func _initialize(): call_deferred("run")

func run():
	for a in OS.get_cmdline_user_args():
		if a == "--render": render = true
		elif a.begins_with("--out="): out_dir = a.trim_prefix("--out=")
		elif a.begins_with("--only="): only = a.trim_prefix("--only=")
	CANOPY = load("res://camera/canopy.gd")
	PL = load("res://player/player.gd")
	DirAccess.make_dir_recursive_absolute(out_dir if out_dir.is_absolute_path() else ProjectSettings.globalize_path(out_dir))
	load("res://world/env.gd").save_quality("High" if render else "Basic")
	if want("tips"):
		await tips()
	if want("canopy") or want("ride"):
		await world_shots()
	print("CAMT done fails=%d" % fails)
	quit(int(fails > 0))

func world_shots():
	main = load("res://main.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	await process_frame
	main._offline()
	await process_frame
	if main.menus and main.menus.title_ui: main.menus.hide_title()
	var deadline := Time.get_ticks_msec() + 240000
	while not main.world_ready and Time.get_ticks_msec() < deadline: await process_frame
	if render:
		root.disable_3d = false
		var wn := main.get_node_or_null("World")
		if wn: wn.visible = true
	await frames(10)
	p = main.me()
	main.env.frozen = true
	main.env.set_hour(16.5)
	main.save.allowed = ["walk", "bike", "ebike"]
	p.allowed = ["walk", "bike", "ebike"]
	var w: Node = main.get_node("World")
	var falls := Vector2(main.lm.reedy_river_falls.x, main.lm.reedy_river_falls.z)
	if want("canopy"):
		var segs: Array = w.seg_entries().filter(func(e): return e[3])
		var areas := {"falls": falls}
		if main.lm.has("unity_park"): areas["unity"] = Vector2(main.lm.unity_park.x, main.lm.unity_park.z)
		for area in areas:
			var c: Vector2 = areas[area]
			await go(c)
			var found := []
			for e in segs:
				var a: Vector2 = e[0]
				var b: Vector2 = e[1]
				if a.distance_to(c) > 380.0 and b.distance_to(c) > 380.0: continue
				var n := maxi(1, int(a.distance_to(b) / 8.0))
				for i in n:
					var q := a.lerp(b, float(i) / n)
					if found.any(func(f): return f[0].distance_to(q) < 45.0): continue
					var d := (b - a).normalized()
					var yaw := atan2(-d.x, -d.y)
					var pivot: Vector3 = main.ground(q) + Vector3.UP * (PL.CAM_HIP + PL.CAM_LIFT)
					var back := Basis(Vector3.UP, yaw) * Vector3(0, sin(deg_to_rad(PL.CAM_PITCH0)), cos(deg_to_rad(PL.CAM_PITCH0)))
					if CANOPY.is_in_canopy(pivot + back * PL.CAM_DIST.bike, w) or CANOPY.occluded_by_canopy(pivot + back * PL.CAM_DIST.bike, pivot + back * 0.6, w):
						found.append([q, yaw])
				if found.size() >= 3: break
			print("CAMT %s: %d canopy spots on the trail" % [area, found.size()])
			var k := 0
			for f in found:
				k += 1
				for after in [false, true]:
					PL.CAMTUNE_ON = after
					if not after: CANOPY.set_clearance(false, 6.0)
					await place(main.ground(f[0]), f[1], "bike")
					await frames(60)
					var lens: Vector3 = p.cam_xf.origin
					var arm := lens.distance_to(p.cam_pivot)
					var up := lens.y - p.global_position.y
					var pitch := rad_to_deg(asin(clampf((lens - p.cam_pivot).normalized().y, -1.0, 1.0)))
					print("CAMT %s %d %s: arm %.1f m, lens %.2f m up, pitch %.1f deg, dip %.1f deg, duck %.2f m" % [area, k, "after" if after else "before", arm, up, pitch, rad_to_deg(p._canopy_dip), p._canopy_duck])
					if after:
						check(p._canopy_dip == 0.0 and p._canopy_duck == 0.0 and arm >= PL.CAM_DIST.bike * (1.0 - PL.CANOPY_PULL) - 0.05 or arm < PL.CANOPY_PULL_MIN,
							"%s %d: no dip or duck, arm %.1f m of %.1f, pitch %.1f deg" % [area, k, arm, PL.CAM_DIST.bike, pitch])
					await shot("canopy_%s_%d_%s" % [area, k, "after" if after else "before"], 4)
		PL.CAMTUNE_ON = true
	if want("ride"):
		await go(falls + Vector2(60, 0))
		for after in [false, true]:
			PL.CAMTUNE_ON = after
			await place(main.ground(falls + Vector2(60, 0)), 0.0, "bike")
			Input.action_press("move_forward")
			await frames(150)
			Input.action_press("move_left")
			var max_roll := 0.0
			for i in 50:
				await frames(1)
				max_roll = maxf(max_roll, absf(p.lean * (PL.CAM_ROLL if after else 0.18)))
			print("CAMT ride %s: lean %.1f deg, roll %.2f deg, speed %.1f" % ["after" if after else "before", rad_to_deg(p.lean), rad_to_deg(max_roll), p.speed])
			if after: check(rad_to_deg(max_roll) <= 1.0, "ride: camera roll %.2f deg <= 1" % rad_to_deg(max_roll))
			await shot("ride_turn_%s" % ("after" if after else "before"), 1)
			Input.action_release("move_left")
			Input.action_release("move_forward")
		PL.CAMTUNE_ON = true
	main.queue_free()
	await frames(5)

func tips():
	root.size = Vector2i(1280, 800)
	var host: Node = load("res://main.tscn").instantiate()
	root.add_child(host)
	current_scene = host
	for i in 3: await process_frame
	host.menus.start_new_game(1, "story", 0, {})
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 240000:
		host = current_scene
		var cs = host.get("cutscenes") if is_instance_valid(host) else null
		if cs and cs.active() and cs.view and cs.phase in ["world", "cards"]: cs.view.advanced.emit()
		if is_instance_valid(host) and host.get("world_ready") and not host.begin_pending and host.me() and not (cs and cs.active()): break
		await process_frame
	var ob = host.lifestyle.guide.onboarding
	for id in ["sprint", "jump", "map", "photo"]:
		var t := Time.get_ticks_msec()
		while Time.get_ticks_msec() - t < 8000 and not (ob._current() == id and ob.panel.visible and ob._gap <= 0.0 and ob._done_t <= 0.0): await process_frame
		check(ob._current() == id and ob.panel.visible, "tips: '%s' is up" % id)
		await shot("tip_%s" % id, 20)
		match id:
			"sprint":
				Input.action_press("move_forward"); Input.action_press("sprint")
				await frames(60)
				Input.action_release("sprint"); Input.action_release("move_forward")
			"jump":
				ob._jumped = true
			"map":
				host.map.visible = true
				await frames(10)
				host.map.visible = false
			"photo":
				ob.photo_taken()
		var t2 := Time.get_ticks_msec()
		while Time.get_ticks_msec() - t2 < 4000 and ob._done_t <= 0.0 and ob._current() == id: await process_frame
		await shot("tip_%s_done" % id, 4)
	var t3 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t3 < 5000 and ob.stage == "tips": await process_frame
	check(ob.stage == "done", "tips: the tutorial finished (%s)" % ob.stage)
	host.queue_free()
	await frames(5)
