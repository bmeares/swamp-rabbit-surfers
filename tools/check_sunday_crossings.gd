# SRS-CHECK: input - requires a graphics display and absolute output directory.
# Run in a disposable imported game copy with a fresh XDG_DATA_HOME.
# godot --path COPY --rendering-method gl_compatibility --script ABSOLUTE_SCRIPT -- OUTPUT
# Pass an absolute, existing output directory after --. Drives the actual
# player's collision at 9 m/s in each direction, then captures rider views.
extends SceneTree
var failures := 0
var dest = OS.get_cmdline_user_args()[0].trim_prefix("--out=") if OS.get_cmdline_user_args().size() else ""
var host
var w
var rider
var eye = Camera3D.new()
var xf: Transform3D

func check(ok, label):
	if not ok:
		failures += 1
		push_error(label)

func _initialize():
	run.call_deferred()

func shot(tag, from, to, lens = 55):
	eye.fov = lens
	eye.look_at_from_position(xf * from, xf * to)
	eye.reset_physics_interpolation()
	w.apply_night(host.env.night, eye.global_position)
	for i in 3: await process_frame
	await RenderingServer.frame_post_draw
	print("PHOTO ", tag)
	check(root.get_texture().get_image().save_png(dest.path_join(tag + ".png")) == OK, tag)

func pose(at, dir):
	rider.global_position = xf * at
	var d = xf.basis * dir
	rider.rotation.y = atan2(-d.x, -d.z)
	rider.reset_physics_interpolation()
	rider.show()

# Move camera and actor first so the previous focus cannot evict the GLB
# while the terrain proxy catches up with a long jump between sites.
func site(node):
	xf = node.global_transform
	var p = Vector2(xf.origin.x, xf.origin.z)
	eye.global_position = xf * Vector3(0, 2, 1)
	rider.global_position = xf * Vector3(0.85, 0.29, 0.85)
	eye.reset_physics_interpolation()
	rider.reset_physics_interpolation()
	w.stream([p], -1.0)
	w.terrain.stream(p)
	for i in 6: await process_frame
	print("SITE ", node.name, " ", xf)

# Use the actual movement resolver with fixed steering. Start off the
# deck and clear the bollard in both travel directions.
func motion(half: int, tunnel: bool):
	var along = Vector3.BACK if tunnel else Vector3.RIGHT
	var side = Vector3.RIGHT if tunnel else Vector3.BACK
	var y = 0.16 if tunnel else 0.2
	for sign_dir in [-1, 1]:
		var heading = along * sign_dir
		var d = xf.basis * heading
		d.y = 0.0
		d = d.normalized()
		pose(-heading * (half + 1.2) + side * sign_dir * 0.85 + Vector3.UP * (y + 0.15), heading)
		rider.velocity = Vector3.ZERO
		await physics_frame
		var gap = 0.0
		var forward = -float(half)
		var dt = 1.0 / Engine.physics_ticks_per_second
		for i in 720:
			rider.velocity = d * 9.0 + Vector3.UP * (rider.velocity.y - 24.0 * dt)
			rider._move_with_curb_step(dt, rider.is_on_floor())
			var local = xf.affine_inverse() * rider.global_position
			forward = local.dot(heading)
			if absf(forward) < half - 0.6:
				gap = maxf(gap, absf(local.y - y))
			if forward > half + 1.0 or local.y < -2.0: break
		check(forward > half and gap < 0.2, "Rider lost contact at %d m" % (2 * half))
		print("MOTION ", half, " ", sign_dir, " reached ", forward, " max gap ", gap)
		rider.velocity = Vector3.ZERO

func run():
	if DisplayServer.get_name() == "headless" or not dest.is_absolute_path() \
			or not DirAccess.dir_exists_absolute(dest) or FileAccess.file_exists("user://slots.json"):
		quit(2)
		return
	root.mode = Window.MODE_WINDOWED
	root.size = Vector2i(1280, 800)
	host = load("res://main.tscn").instantiate()
	root.add_child(host)
	current_scene = host
	for i in 8: await process_frame
	host.save.new_slot = true
	host.save.position = [65.0, -0.1, 831.8]
	host.save.free_play = true
	host.save.calendar_month = 4
	host.save.time = {"hour":10.167, "season":"spring", "day":0}
	await host.begin(false)
	w = host.get_node("World")
	w.set_process(false)
	w.tier = w.tier.duplicate()
	w.tier.stream = 195.0
	host.set_process(false)
	host.set_physics_process(false)
	rider = host.me()
	rider.set_physics_process(false)
	rider.mode = "bike"
	print("RIDER ", rider)
	for layer in root.find_children("*", "CanvasLayer", true, false):
		layer.set_process(false)
		layer.hide()
	root.add_child(eye)
	eye.process_mode = Node.PROCESS_MODE_ALWAYS
	eye.current = true
	eye.far = 600.0
	host.env.frozen = true
	host.env.set_hour(11.4)
	var tunnel = w.landmarks.springer_street_tunnel
	await site(tunnel)
	check(tunnel.find_children("*", "OmniLight3D", true, false).size() == 5, "Tunnel light pool")
	check(tunnel.has_node("pickup") and tunnel.get_node("pickup").position == Vector3.UP, "Stash position")
	var murals = tunnel.find_children("mural", "MeshInstance3D", true, false)
	check(murals.size() == 2 and murals.all(func(m): return not m.visible), "Mural visibility")
	await motion(20, true)
	pose(Vector3(-1, 0.18, -19), Vector3.BACK)
	await shot("north", Vector3(-1, 2.3, -25), Vector3(0, 1.65, -18))
	await shot("over", Vector3(4, 7, -31), Vector3(0, 2, -18))
	await shot("wing", Vector3(3.5, 2, -25), Vector3(0, 2, -19))
	pose(Vector3(-1, 0.18, -6), Vector3.BACK)
	await shot("inner", Vector3(-1, 2.1, -11), Vector3(0, 1.5, -2))
	await shot("light", Vector3(1.6, 1.55, 4), Vector3(-2.7, 2.4, 1))
	pose(Vector3(1, 0.18, 18), Vector3.FORWARD)
	await shot("south", Vector3(1, 2.3, 24), Vector3(0, 1.6, 18))
	await shot("return", Vector3(2.3, 5.4, 29), Vector3(0, 1.8, 19))
	host.env.set_hour(21.3)
	await shot("dark", Vector3(1, 2.3, 24), Vector3(0, 1.6, 18))
	pose(Vector3(1, 0.18, 5), Vector3.FORWARD)
	await shot("stash", Vector3(1, 2.1, 10), Vector3(0, 1.5, 1))
	# Sample both banks of every site. Ride the single long truss and
	# bridge 8, whose raised approach is supplied separately by the world.
	# The fifth truss also needs to carry riders without a bank step.
	await site(w.landmarks.srt_bridge_5)
	await motion(15,false)
	var choices = {}
	for i in w.trail_bridges.size():
		var b = w.trail_bridges[i]
		var node = w.landmarks.get("srt_bridge_%d" % i)
		if not node or not node.get_node_or_null("rails"): continue
		var bank = []
		for s in [-1, 1]:
			for z in [-1.5, 0, 1.5]:
				var at = b[0] * Vector3(s * b[1] / 2.0, 0.2, z)
				bank.append(snappedf(at.y - w.terrain.height(at.x, at.z), 0.001))
		print("BANK ", i, " ", bank)
		# The world places the local deck top 20 cm above the trail bed.
		for center in [bank[1], bank[4]]:
			check(absf(center - 0.2) < 0.025, "Bridge %d bank contact" % i)
		if not choices.has(b[1]) or i == 8: choices[b[1]] = node
	check(choices.has(30.0) and choices.has(60.0), "Both truss variants in city")
	for span in choices:
		var a = span / 2.0
		var tag = str(int(span))
		host.env.set_hour(11.4)
		await site(choices[span])
		await motion(int(a), false)
		pose(Vector3(-a + 1, 0.22, 0.72), Vector3.RIGHT)
		await shot(tag + "enter", Vector3(-a - 5, 2.3, 0.62), Vector3(-a + 3, 1.4, 0))
		pose(Vector3(1, 0.22, 0.72), Vector3.RIGHT)
		await shot(tag + "ride", Vector3(-4, 2.3, 0.72), Vector3(4, 1.5, 0))
		await shot(tag + "side", Vector3(-6, 5, -16), Vector3(0, 1, 0), 41)
		await shot(tag + "bank", Vector3(-a - 4, 1, -4), Vector3(-a + 1, 0.7, 0), 44)
		await shot(tag + "post", Vector3(-a + 3, 1.76, 0.35), Vector3(-a + 5, 1.45, 2.1), 44)
		await shot(tag + "above", Vector3(4, span * 0.56, span * 0.48), Vector3(0, 1, 0))
		await shot(tag + "low", Vector3(a - 3, 0.8, -6), Vector3(a - 5, 1.9, 1))
		pose(Vector3(a - 2, 0.22, -0.72), Vector3.LEFT)
		await shot(tag + "exit", Vector3(a + 4, 2.1, -0.72), Vector3(a - 4, 1.3, 0))
		await shot(tag + "back", Vector3(a - 6, 1.9, 0.51), Vector3(a + 5, 1, 0))
		await shot(tag + "badge", Vector3(-a - 2, 2.55, -0.25), Vector3(-a, 3.1, 0), 40)
		host.env.set_hour(21.3)
		await shot(tag + "night", Vector3(a + 2, 2, -0.72), Vector3(a - 5, 1.4, 0))
		pose(Vector3(-a + 2, 0.22, 0.72), Vector3.RIGHT)
		await shot(tag + "moon", Vector3(-a - 4, 2.25, 0.6), Vector3(-a + 4, 1.55, 0))
	host.queue_free()
	eye.queue_free()
	for i in 3: await process_frame
	print("CROSSINGS failures=", failures)
	quit(int(failures > 0))
