# b33 visual acceptance (docs/CHECKPOINT-b33-visual.md): night windows and the road guidance arrows on the real game.
# Needs a GPU (the Mac Mini). From game/:
#   Godot --path . --rendering-driver metal -s ../tools/render_b33_visual.gd -- --out=/abs/dir [--tag=after]
# Shots (<tag>_*.png): Main St at night (eye level, fall 21:15) and three frames 0.1 s apart while the camera dollies
# forward (flicker shows as frame-to-frame sparkle in the windows); downtown from 45 m up (window cells at distance);
# the Falls Tower curtain wall; a house-kit street (the windows overlay); dusk (19:10, lights switching on); then the
# guide arrows on S Main St, three frames 0.25 s apart while the rider walks the route, and one from above.
extends SceneTree

var main: Node
var w: Node3D
var p: Node3D
var cam: Camera3D
var out := "/tmp/b33"
var tag := "after"

func frames(n: int):
	for i in n:
		await process_frame

func settle(secs: float):
	var t := Time.get_ticks_msec() + secs * 1000.0
	while Time.get_ticks_msec() < t:
		await process_frame
	var t2 := Time.get_ticks_msec() + 20000
	while w.stream_pending() > 0 and Time.get_ticks_msec() < t2:
		await process_frame

func shot(name: String):
	var img := root.get_viewport().get_texture().get_image()
	img.save_png(out.path_join("%s_%s.png" % [tag, name]))
	print("B33SHOT %s_%s" % [tag, name])

func g(xz: Vector2) -> Vector3:
	return main.ground(xz)

func pose(at: Vector3, look: Vector3, fov := 65.0):
	var f := Vector2(look.x - at.x, look.z - at.z).normalized()
	p.global_position = g(Vector2(at.x, at.z) + Vector2(-f.y, f.x) * 6.0) + Vector3.UP * 0.1
	p.velocity = Vector3.ZERO
	cam.fov = fov
	cam.global_transform = Transform3D(Basis.looking_at(look - at, Vector3.UP), at)
	cam.make_current()

func state(season: String, hour: float):
	main.env.load_state({"season": season, "hour": hour, "frozen": true})
	root.get_node("Weather").force("clear")

func get_viewport_3d_on():
	root.disable_3d = false

func _hide_ui():
	for c in root.find_children("*", "CanvasLayer", true, false):
		c.visible = false

func _initialize():
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="): out = a.trim_prefix("--out=")
		elif a.begins_with("--tag="): tag = a.trim_prefix("--tag=")
	DirAccess.make_dir_recursive_absolute(out)
	main = load("res://main.tscn").instantiate()
	root.add_child(main)
	while main.menus == null or main.menus.title_ui == null:
		await process_frame
	var tw := Time.get_ticks_msec() + 5000  # like debug/bench.gd: let the title's threaded loads finish before Continue
	while Time.get_ticks_msec() < tw:
		await process_frame
	main.save = {"bucks": 0, "owned": [], "found": [], "free_play": false, "time": {"season": "fall", "hour": 21.25, "frozen": true}}
	var done := [false]
	var go := func(): await main.begin(false); done[0] = true
	go.call()
	var tb := Time.get_ticks_msec()
	var tlog := 0
	while not done[0] and Time.get_ticks_msec() - tb < 150000:
		await process_frame
		if Time.get_ticks_msec() - tlog > 5000:
			tlog = Time.get_ticks_msec()
			var r = main.me()
			w = main.get_node_or_null("World")
			if w == null:
				print("B33 begin wait: no world yet"); continue
			print("B33 begin wait %d s: world_ready=%s me=%s ring=%s pending=%s" % [(tlog - tb) / 1000, main.world_ready, r != null,
				w.ring_progress(Vector2(r.global_position.x, r.global_position.z), 100.0, false) if r else -1.0, w.stream_pending()])
	print("B33 begin %s after %d s" % ["done" if done[0] else "TIMED OUT", (Time.get_ticks_msec() - tb) / 1000])
	w = main.get_node("World")
	w.visible = true
	get_viewport_3d_on()
	RenderingServer.frame_pre_draw.connect(_hide_ui)
	p = main.me()
	p.parked = true
	if p.visual: p.visual.visible = false
	cam = p.cam
	cam.far = 4000.0
	var guide = main.lifestyle.guide if main.get("lifestyle") and main.lifestyle.get("guide") else null
	if guide:
		guide.set_process(false)  # driven below
		if is_instance_valid(guide.road_arrows): guide.road_arrows.visible = false
	# Main St at night, eye level (render_stills main_street_night)
	state("fall", 21.25)
	var at := g(Vector2(190.5, -560.0)) + Vector3.UP * 1.7
	var look := g(Vector2(149.2, -461.6)) + Vector3.UP * 4.0
	pose(at, look)
	await settle(7.0)
	shot("main_night")
	# b33 QA: a second angle from the street (the first sits behind a kerbside block), storefronts on both sides
	var at2 := g(Vector2(178.0, -536.0)) + Vector3.UP * 2.2
	pose(at2, g(Vector2(146.0, -452.0)) + Vector3.UP * 5.0, 62.0)
	await settle(3.0)
	shot("main_night_b")
	pose(at, look)
	await frames(4)
	var fwd := (look - at).normalized()
	for i in 3:  # dolly: 0.1 s apart, 0.5 m each (5 m/s)
		cam.global_position += fwd * 0.5
		var t := Time.get_ticks_msec() + 100
		while Time.get_ticks_msec() < t: await process_frame
		shot("dolly%d" % i)
	# downtown from 45 m up: window cells a few pixels wide (the distance fade)
	pose(g(Vector2(230.0, -640.0)) + Vector3.UP * 45.0, g(Vector2(120.0, -380.0)) + Vector3.UP * 20.0, 60.0)
	await settle(5.0)
	shot("downtown_high")
	cam.global_position += Vector3(0.6, 0, 0)
	await frames(6)
	shot("downtown_high_b")
	# the Falls Tower curtain wall (hero_glass)
	var tower: Node3D = null
	for n in w.find_children("hero_facade_*", "Node3D", true, false):
		if "tower" in String(n.name): tower = n; break
	if tower:
		var twp := tower.global_position
		pose(twp + Vector3(110, 40, 120), twp + Vector3(0, 50, 0), 55.0)
		await settle(5.0)
		shot("tower")
	# a house-kit street (the windows.gdshader overlay): the nearest house MultiMesh instance to downtown
	var best := INF
	var hx := Transform3D()
	for mm: MultiMeshInstance3D in w.find_children("house*", "MultiMeshInstance3D", true, false):
		if mm.multimesh == null: continue
		for i in mini(mm.multimesh.instance_count, 64):
			var tr := mm.global_transform * mm.multimesh.get_instance_transform(i)
			var d := Vector2(tr.origin.x, tr.origin.z).distance_to(Vector2(150, -450))
			if d < best: best = d; hx = tr
	if best < INF:
		var hp := hx.origin
		pose(hp + hx.basis.z.normalized() * 22.0 + Vector3(6, 3.0, 0), hp + Vector3.UP * 3.0, 60.0)
		await settle(5.0)
		shot("houses")
		print("B33 houses at %s (%.0f m from downtown)" % [hp, best])
	# dusk: lights switching on, staggered. Fall: 19.0 sun +0.3 deg (night 0.28), 19.1 -0.9 deg (night 0.48), 19.25 -2.7 deg
	# (night 0.79), 19.4 full night (env.gd night = clamp((2 - elevation) / 6)). 18.6 was still daylight.
	for dh in [[19.1, "dusk"], [19.25, "dusk_late"]]:
		state("fall", dh[0])
		pose(at2, g(Vector2(146.0, -452.0)) + Vector3.UP * 5.0, 62.0)
		await settle(3.0)
		print("B33 %s hour=%.2f elev=%.2f night=%.2f" % [dh[1], dh[0], main.env.sun_elevation(), float(main.env.night)])
		shot(dh[1])
	# guide arrows: route north up S Main St; the rider walks it at 5 m/s. Day (17:00) then night (21:15).
	for pass_i in 2:
		await _arrows(guide, "" if pass_i == 0 else "night_", 17.0 if pass_i == 0 else 21.25)
	print("B33 DONE")
	quit()

func _arrows(guide, pre: String, hour: float):
	state("fall", hour)
	if guide:
		guide.arrows.clear()
		guide._arrow_ver = -1
		guide.target = g(Vector2(96.6, -212.3))
		var road = guide.road
		road.destination = Vector2(1e6, 1e6)  # a fresh solve from the start of the walk on every pass
		var pos := Vector2(186.0, -560.0)
		var tgt := Vector2(guide.target.x, guide.target.z)
		var dt := 1.0 / 60.0
		if is_instance_valid(guide.road_arrows): guide.road_arrows.visible = true
		var steps := 0
		var rt := 0.0
		for f in 600:
			road.update(pos, tgt, dt)
			if road.ready and road.path.size() > 1:
				var aim: Vector2 = road.sample(road.progress + 6.0, 3.0)[0] if road.has_method("sample") else road.update(pos, tgt, 0.0)
				pos = pos.move_toward(aim, 5.0 * dt)
			p.global_position = g(pos)
			if guide.has_method("_tick_arrows"): guide._tick_arrows(dt, pos)
			else:
				rt -= dt
				if rt <= 0: rt = 0.3; guide._update_road_arrows(pos)
			var dir := Vector2(0, -1)
			if road.ready and road.path.size() > 1 and road.has_method("sample"): dir = road.sample(road.progress, 3.0)[1]
			cam.global_transform = Transform3D(Basis.looking_at(Vector3(dir.x, -0.35, dir.y), Vector3.UP), g(pos - dir * 6.0) + Vector3.UP * 3.2)
			cam.make_current()
			await process_frame
			steps += 1
			if f >= 240 and f % 15 == 0 and f <= 270:
				shot(pre + "arrows%d" % ((f - 240) / 15))
		cam.global_transform = Transform3D(Basis.looking_at(Vector3(0.0, -1.0, -0.6), Vector3.UP), g(pos) + Vector3.UP * 28.0)
		await frames(4)
		var mm: MultiMesh = guide.road_arrows.multimesh
		var ps := []
		for i in mm.visible_instance_count: ps.append("%s a=%.2f" % [mm.get_instance_transform(i).origin.snapped(Vector3.ONE * 0.1), mm.get_instance_custom_data(i).r])
		print("B33 arrows_top cam=%s pos=%s n=%d vis=%s %s" % [cam.global_position, pos, mm.visible_instance_count, guide.road_arrows.is_visible_in_tree(), ps.slice(0, 5)])
		shot(pre + "arrows_top")
		# a three-quarter view from 12 m: the run of chevrons along the lane
		var d2: Vector2 = road.sample(road.progress, 3.0)[1]
		cam.global_transform = Transform3D(Basis.looking_at(Vector3(d2.x, -0.75, d2.y), Vector3.UP), g(pos - d2 * 4.0) + Vector3.UP * 12.0)
		await frames(4)
		shot(pre + "arrows_high")
