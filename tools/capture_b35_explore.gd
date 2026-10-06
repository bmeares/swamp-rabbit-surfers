extends SceneTree
# b35 EXPLORE stills (needs a GPU: the Mac Mini). The rider wearing Swamp Rabbit ears (all lit, then mid-hop with
# some spent), an ear pickup's glint from Liberty Bridge and from far off at dusk, the Falls Tower rooftop cache,
# the Ear Keeper's Cart, the golden rabbit of the day and the trail race rabbit.
# Run from game/: Godot --path . --rendering-driver metal --resolution 1600x900 -s ../tools/capture_b35_explore.gd -- --out=/abs/dir
var main: Node
var p: CharacterBody3D
var cam: Camera3D
var sec: Node
var out := "/tmp/srs-b35-explore"

func frames(n: int):
	for i in n: await process_frame

func _initialize(): call_deferred("run")

func settle(secs := 4.0):
	var t := Time.get_ticks_msec() + secs * 1000.0
	while Time.get_ticks_msec() < t: await process_frame
	var wb: Node = main.get_node_or_null("World")
	var t2 := Time.get_ticks_msec() + 20000
	while wb and wb.has_method("stream_pending") and wb.stream_pending() > 0 and Time.get_ticks_msec() < t2:
		await process_frame
	await frames(20)

func shot(name: String):
	for c in root.find_children("*", "CanvasLayer", true, false): c.visible = false
	await frames(3)
	var img := root.get_viewport().get_texture().get_image()
	img.save_png(out.path_join(name + ".png"))
	print("SHOT ", out.path_join(name + ".png"))

func pose(rider: Vector3, yaw: float, eye: Vector3, look: Vector3, hour := 12.0, secs := 4.0):
	main.env.set_hour(hour)
	await main.teleport(rider + Vector3.UP * 0.3, true)
	p.parked = true
	p.velocity = Vector3.ZERO
	p.global_position = rider
	p.rotation.y = yaw
	cam.global_position = eye
	cam.look_at(look, Vector3.UP)
	cam.make_current()
	p.parked = false  # caches and the cart draw only while the rider is free
	await settle(secs)
	p.global_position = rider
	cam.make_current()
	var ears = sec.ears
	print("POSE pickups=%s tokens_visible=%s" % [ears.pickups.keys(), main.lifestyle.rabbit_tokens.visible])

func run():
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="): out = a.trim_prefix("--out=")
	DirAccess.make_dir_recursive_absolute(out)
	main = load("res://main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	var nt := 0
	while (main.menus == null or main.menus.title_ui == null) and not main.world_ready and nt < 1200:
		await process_frame
		nt += 1
	await main.begin(true)  # a GPU build waits for New Game: build the world, spawn the rider, leave the title
	if main.me() == null: main._offline()
	await frames(10)
	p = main.me()
	main.env.frozen = true
	main.set_season("summer")
	sec = get_first_node_in_group("secrets")
	main.save.rabbit_ears = []
	for i in 14: sec.ears.grant("shot_%d" % i)
	main.save.rabbit_ears = main.save.rabbit_ears.slice(0, 14)
	cam = Camera3D.new()
	cam.fov = 50.0
	cam.far = 4000.0
	root.add_child(cam)
	var lawn: Vector3 = main.ground(Vector2(-56.0, 112.0))
	# 1. ears, all fourteen beads lit (the rider faces the camera: yaw 0 faces -Z)
	await pose(lawn, 0.0, lawn + Vector3(0.6, 1.95, -1.9), lawn + Vector3(0, 1.75, 0), 10.5, 6.0)
	await shot("01_ears_front")
	cam.global_position = lawn + Vector3(1.7, 2.1, 0.9)
	cam.look_at(lawn + Vector3(0, 1.8, 0), Vector3.UP)
	await frames(10)
	await shot("02_ears_side")
	# 2. mid-chain: five hops spent (top beads dim)
	p.parked = true  # hold the spent hops (landing would refresh them)
	p.air_hops_used = 5
	await frames(10)
	await shot("03_ears_five_spent")
	p.air_hops_used = 0
	# 3. the ear under Liberty Bridge, seen from the bridge deck
	var deck := Vector3(10.0, 2.45, 96.0)
	main.save.rabbit_ears = main.save.rabbit_ears.slice(0, 3)
	await pose(deck, PI, deck + Vector3(3.0, 2.6, -1.5), Vector3(19.0, -9.0, 80.0), 17.5, 6.0)
	await shot("04_ear_pickup_under_liberty_bridge")
	# 4. far glint at dusk: the Cafe roof ear from up the trail
	var trail: Vector3 = main.ground(Vector2(-1855.0, -2655.0))
	await pose(trail, 0.0, trail + Vector3(0, 2.5, 0), Vector3(-1886.0, 16.5, -2703.0), 19.6, 6.0)
	await shot("05_ear_glint_cafe_roof_dusk")
	# 5. the Falls Tower rooftop cache (jetpack-only)
	var roof := Vector3(51.0, 76.68, -87.0)
	await pose(main.ground(Vector2(80.0, -60.0)), 0.0, Vector3(70, 30, -40), Vector3(51, 40, -87), 17.0, 3.0)
	p.mode = "jetpack"
	await pose(roof + Vector3(3.5, 0, 3.0), 0.8, roof + Vector3(8.0, 4.5, 9.0), roof + Vector3(0, 1.0, 0), 17.2, 6.0)
	await shot("06_falls_tower_rooftop_cache")
	cam.global_position = Vector3(10.0, 95.0, 20.0)
	cam.look_at(roof, Vector3.UP)
	await frames(10)
	await shot("07_falls_tower_roof_from_above")
	p.mode = "walk"
	# 6. the Ear Keeper's Cart outside Reedy Rides
	var cart: Vector3 = sec._v3(sec.data.shop.pos)
	main.save.rabbit_ears = []
	await pose(cart + Vector3(2.5, 0, -3.0), 2.4, cart + Vector3(5.0, 2.2, -5.0), cart + Vector3(0, 1.2, 0), 11.0, 5.0)
	await shot("08_ear_keeper_cart")
	# 7. the golden rabbit of the day and the race rabbit
	var gr: Vector3 = sec.daily_pos()
	await pose(gr + Vector3(4.0, 0, 4.0), 0.8, gr + Vector3(3.0, 1.6, 3.5), gr + Vector3(0, 0.5, 0), 9.0, 5.0)
	await shot("09_golden_rabbit_of_the_day")
	var rs: Vector3 = sec.race.start
	await pose(rs + Vector3(3.0, 0, 3.0), 0.8, rs + Vector3(2.5, 1.4, 2.5), rs + Vector3(0, 0.4, 0), 8.5, 5.0)
	var rab = sec.race.rabbit
	if rab:
		cam.look_at(rab.global_position + Vector3.UP * 0.4, Vector3.UP)
		await frames(5)
	await shot("10_race_rabbit")
	print("CAPTURE done")
	quit(0)
