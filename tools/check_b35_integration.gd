extends SceneTree
# b35 integration: the Actions "Wave hello" plays the baked one-arm wave clip; Reedy Rides sells the Swamp Rabbit ears
# (call_group("rabbit_ears", "buy")) and the Collection lists ears, caches and secrets; the overlook prompt owns F over
# the Liberty Bridge lore card; the Falls Tower has exactly one collider (the world's own), a dressed roof, and its cache
# and overlook still work; the race rabbit has two ears, sits on the ground with a shadow, and hops.
# XDG_DATA_HOME=$(mktemp -d /tmp/srs-data.XXXXXX) godot --headless --path game -s res://../tools/check_b35_integration.gd
# Stills (a GPU: the Mac): add `-- --render --out=/abs/dir`.
var main: Node
var p: CharacterBody3D
var sec: Node
var ears: Node
var fails := 0
var passes := 0
var render := false
var out_dir := "user://b35_integration"

func check(ok: bool, label: String):
	print("B35I ", "PASS " if ok else "FAIL ", label)
	if ok: passes += 1
	else: fails += 1

func frames(n: int):
	for i in n: await physics_frame

func settle(secs := 3.0):
	if not render: return
	var t := Time.get_ticks_msec() + secs * 1000.0
	while Time.get_ticks_msec() < t: await process_frame
	var wb: Node = main.get_node_or_null("World")
	var t2 := Time.get_ticks_msec() + 20000
	while wb and wb.has_method("stream_pending") and wb.stream_pending() > 0 and Time.get_ticks_msec() < t2:
		await process_frame

var hud_off := false
func shot(name: String):
	if not render: return
	for c in root.find_children("*", "CanvasLayer", true, false):
		if hud_off and c.visible:
			c.set_meta("b35i_was", true)
			c.visible = false
	for i in 12: await process_frame
	await RenderingServer.frame_post_draw
	var img := root.get_viewport().get_texture().get_image()
	img.save_png(out_dir.path_join(name + ".png"))
	print("B35I still ", name)
	for c in root.find_children("*", "CanvasLayer", true, false):
		if c.has_meta("b35i_was"):
			c.visible = true
			c.remove_meta("b35i_was")

func look(from: Vector3, at: Vector3):
	if not render: return
	var cam := Camera3D.new()
	cam.name = "b35i_cam"
	cam.fov = 55
	main.add_child(cam)  # main's viewport (not root: the 3D renders in main's)
	cam.global_position = from
	cam.look_at(at, Vector3.UP)
	cam.make_current()

func unlook():
	var cam = main.get_node_or_null("b35i_cam")
	if cam:
		cam.queue_free()
		if p and p.get("cam"): p.cam.make_current()

func go(at: Vector3, exact := true):
	await main.teleport(at + Vector3.UP * 0.25, exact)
	p.velocity = Vector3.ZERO
	p.speed = 0.0
	await frames(30)

func _initialize(): call_deferred("run")

func run():
	for a in OS.get_cmdline_user_args():
		if a == "--render": render = true
		elif a.begins_with("--out="): out_dir = a.trim_prefix("--out=")
	DirAccess.make_dir_recursive_absolute(out_dir if out_dir.is_absolute_path() else ProjectSettings.globalize_path(out_dir))
	load("res://world/env.gd").save_quality("High" if render else "Basic")
	main = load("res://main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	var deadline := Time.get_ticks_msec() + 240000
	while not main.world_ready and Time.get_ticks_msec() < deadline: await process_frame
	var nt := 0
	while (main.menus == null or main.menus.title_ui == null) and nt < 600:
		await process_frame
		nt += 1
	if main.menus and main.menus.title_ui: main.menus.hide_title()
	main._offline()
	root.disable_3d = false  # the title screen turns 3D off (main.begin); the stills need it
	await frames(5)
	p = main.me()
	main.env.frozen = true
	main.env.set_hour(15.5)
	sec = get_first_node_in_group("secrets")
	ears = get_first_node_in_group("rabbit_ears")
	check(sec != null and ears != null, "EXPLORE's secrets + rabbit_ears nodes are present")
	var life = main.lifestyle

	# ------------------------------------------------------------------ 1. Actions: Wave hello
	await go(main.ground(Vector2(-56.0, 112.0)), false)
	p.mode = "walk"
	await frames(5)
	var wave_item: Array = []
	for it in life.actions.ITEMS:
		if it[3] == "wave": wave_item = it
	life.actions.start(wave_item)
	await frames(10)
	check(p.hold_clip == "wave" and p.rider_anim and p.rider_anim.current_animation == "wave", "Wave hello plays the baked one-arm wave clip (hold %s, playing %s)" % [p.hold_clip, p.rider_anim.current_animation if p.rider_anim else "?"])
	if render:
		var f: Vector3 = -p.global_basis.z
		look(p.global_position + f * 2.6 + Vector3(0.8, 0.4, 0), p.global_position + Vector3.UP * 1.2)
		hud_off = true
		await settle(4.0)
		await shot("01_wave_hello_a")
		await create_timer(0.45).timeout
		await shot("01_wave_hello_b")
		unlook()
		hud_off = false
	life.actions.stop()
	await frames(5)
	check(p.hold_clip != "wave", "stopping the action ends the wave")

	# ------------------------------------------------------------------ 3. Reedy Rides sells ears; the Collection lists secrets
	main.save.rabbit_ears = []
	main.save.bucks = 2000
	main.econ[1] = main.save
	life.shop()
	await frames(3)
	var store = life.panel
	check(is_instance_valid(store) and store.name == "ReedyRides", "Reedy Rides opens")
	store.category = "Gear"
	store.index = 0
	store.refresh()
	check(not store.items.is_empty() and store.items[0].kind == "legs", "Steve's first pair leads Gear")
	store.index = store.items.find_custom(func(item): return item.kind == "ear")
	store.refresh()
	var ear: Dictionary = store.items[store.index]
	check(ear.kind == "ear" and int(ear.price) == 300, "First Swamp Rabbit ear costs 300")
	check(store.detail.text.contains("midair hop") and store.detail.text.contains("15"), "the store states the rule: %s" % store.detail.text.replace("\n", " / "))
	await shot("03_store_ear")
	store._primary()
	await frames(2)
	check(ears.count() == 1 and int(main.save.bucks) == 1700 and int(store.items[store.index].price) == 600, "buying in the store goes through rabbit_ears.buy (count %d, bucks %d, next %d)" % [ears.count(), int(main.save.bucks), int(store.items[store.index].price)])
	store._primary()
	store._primary()
	store._primary()
	await frames(2)
	check(ears.count() == 3 and int(main.save.bucks) == 200 and store.items[store.index].sold_out and store.purchase.disabled, "three ears, then sold out (count %d, bucks %d)" % [ears.count(), int(main.save.bucks)])
	check(ears.next_price() == -1, "the Ear Keeper's Cart shares the same three ears")
	life.open_collection("Secrets")
	await frames(3)
	var coll = life.panel
	var keys: Array = coll.entries.keys()
	var secret_rows := keys.filter(func(k): return str(k).begins_with("secret:")).size()
	var ear_rows := keys.filter(func(k): return str(k).begins_with("ear:")).size()
	check(coll.name == "Collection" and coll.tab == "Secrets" and keys.has("ears") and keys.has("explore_extras"), "the Collection has a Secrets tab with the ears and the explorer's log")
	check(ear_rows == 9 and secret_rows == sec.collection().size(), "story + shop ears (%d) and every cache / secret (%d of %d)" % [ear_rows, secret_rows, sec.collection().size()])
	check(coll.entries.ears.status.begins_with("3 / 14"), "ears count in the Collection: %s" % coll.entries.ears.status)
	check(coll.summary.text.contains("EARS 3 / 14") and coll.summary.text.contains("SECRETS"), "the summary counts ears and secrets: %s" % coll.summary.text)
	var hidden_named: int = sec.collection().filter(func(r): return not r.revealed and r.name != "???").size()
	check(hidden_named == 0, "unrevealed secrets stay ??? in the Collection")
	coll.select("ears")
	await shot("03_collection_secrets")
	life.close_panel()
	await frames(3)

	# ------------------------------------------------------------------ 4. the overlook prompt owns F over the lore card
	var lore = root.get_node_or_null("Events/Lore")
	var o: Dictionary = sec.data.overlooks.filter(func(x): return x.id == "look_liberty")[0]
	var deck: Vector3 = sec._v3(o.pos)
	await go(deck)
	p.parked = false
	await frames(20)
	sec.process_mode = Node.PROCESS_MODE_DISABLED
	sec.prompt = ""
	await frames(10)
	var lore_alone: String = lore.prompt.text if lore else ""
	sec.process_mode = Node.PROCESS_MODE_INHERIT
	await frames(10)
	check(lore_alone.begins_with("F: read about"), "without EXPLORE the bridge offers its lore card (%s)" % lore_alone)
	check(sec.prompt.contains("view") and lore.prompt.text == "", "with the overlook prompt up, the lore card yields (overlook '%s', lore '%s')" % [sec.prompt, lore.prompt.text])
	Input.action_press("use")
	await process_frame
	await process_frame
	Input.action_release("use")
	await frames(5)
	check(not sec.look.is_empty() and not lore.card.visible, "F starts the view pan and does not open the lore card")
	check(lore.prompt.text == "", "no lore prompt during the pan either")
	sec.look = {}
	p.parked = false
	await frames(5)

	# ------------------------------------------------------------------ 5. the Falls Tower: one collider, a real roof, cache + overlook
	await go(main.ground(Vector2(80.0, -60.0)), false)
	await frames(120)
	var bodies: Array = get_nodes_in_group("falls_tower_collision")
	var b35_copy = main.get_node("World").get_node_or_null("b35_falls_tower_collision")
	check(bodies.size() == 1 and b35_copy == null, "one Falls Tower collider, the world's own (%d world, EXPLORE copy %s)" % [bodies.size(), b35_copy != null])
	var roof = main.find_child("falls_tower_roof", true, false)
	var roof_col = main.find_child("falls_tower_roof_collision", true, false)
	var tris: int = (roof.mesh.get_faces().size() / 3) if roof else 0
	check(roof != null and roof_col != null and roof_col.get_child_count() >= 20, "the roof is dressed (%d triangles, %d colliders)" % [tris, roof_col.get_child_count() if roof_col else 0])
	check(tris > 500 and tris < 12000, "and cheap: one mesh, %d triangles" % tris)
	var space := p.get_world_3d().direct_space_state
	var cache_e: Dictionary = sec.all_secrets().filter(func(e): return e.id == "cache_falls_tower")[0]
	var cache_at: Vector3 = sec.secret_pos(cache_e)
	var rq := PhysicsRayQueryParameters3D.create(cache_at + Vector3.UP * 3.0, cache_at + Vector3.DOWN * 3.0)
	rq.exclude = [p.get_rid()]
	var hit := space.intersect_ray(rq)
	check(not hit.is_empty() and absf(hit.position.y - cache_at.y) < 0.3, "the cache spot is open roof (hit %s)" % [hit.get("position", "-")])
	var parapet_hits := 0
	var tower: Node3D = bodies[0].get_parent() if bodies.size() > 0 else null
	if tower:
		for k in 8:
			var lp: Vector3 = preload("res://world/falls_tower_roof.gd").A + preload("res://world/falls_tower_roof.gd").U * (3.0 + 6.0 * k) + preload("res://world/falls_tower_roof.gd").V * 0.2
			var wp: Vector3 = tower.global_transform * (lp + Vector3.UP * 80.0)
			var r2 := PhysicsRayQueryParameters3D.create(wp, wp + Vector3.DOWN * 10.0)
			var h2 := space.intersect_ray(r2)
			if not h2.is_empty() and h2.position.y > cache_at.y + 0.9: parapet_hits += 1
	check(parapet_hits == 8, "a solid parapet runs round the roof edge (%d / 8 samples)" % parapet_hits)
	main.save.rabbit_caches = []
	p.mode = "jetpack"
	p.global_position = cache_at + Vector3.UP * 0.2
	p.velocity = Vector3.ZERO
	await frames(60)
	check(sec.is_found(cache_e), "the rooftop cache is still collected by standing on it")
	p.mode = "walk"
	p.global_position = cache_at + Vector3.UP * 0.2
	await frames(30)
	p.parked = false
	await frames(10)
	check(sec.prompt.contains("Falls Tower"), "the Falls Tower overlook still offers its view (%s)" % sec.prompt)
	if render:
		var tf: Transform3D = tower.global_transform
		var R = preload("res://world/falls_tower_roof.gd")
		hud_off = true
		look(tf * (R.A + R.U * 46.0 + R.V * 29.0 + Vector3.UP * 81.0), tf * (R.A + R.U * 18.0 + R.V * 12.0 + Vector3.UP * 74.5))
		await settle(4.0)
		await shot("05_falls_tower_roof_terrace")
		look(tf * (R.A + R.U * -14.0 + R.V * -18.0 + Vector3.UP * 98.0), tf * (R.A + R.U * 25.0 + R.V * 18.0 + Vector3.UP * 70.0))
		await settle(2.0)
		await shot("05_falls_tower_roof_from_above")
		look(tf * (R.A + R.U * 24.0 + R.V * 21.0 + Vector3.UP * 75.6), tf * (R.A + R.U * 10.0 + R.V * 4.0 + Vector3.UP * 75.0))
		await settle(2.0)
		await shot("05_falls_tower_roof_penthouse")
		unlook()
		hud_off = false

	# ------------------------------------------------------------------ 6. the race rabbit: two ears, on the ground, hopping
	var race = sec.race
	await go(main.ground(Vector2(race.start.x + 3.0, race.start.z + 3.0)), false)
	await frames(60)
	check(race.rabbit != null, "the race rabbit is out")
	if race.rabbit:
		var parts: Array = race.rabbit.get_node("Body").find_children("*", "MeshInstance3D", true, false)
		var ear_parts := parts.filter(func(m): return m.position.y > 0.5 and absf(m.position.x) > 0.06)
		var left := ear_parts.filter(func(m): return m.position.x < 0).size()
		var right := ear_parts.filter(func(m): return m.position.x > 0).size()
		check(left >= 1 and right >= 1 and ear_parts[0].position.distance_to(ear_parts[ear_parts.size() - 1].position) > 0.15, "two splayed ears (%d left, %d right)" % [left, right])
		check(race._shadow != null and race._shadow.is_inside_tree(), "a blob shadow under it")
		var lowest := INF
		var highest := -INF
		var ground_y := INF
		for f in 180:
			await process_frame
			var rp: Vector3 = race.rabbit.global_position
			var r3 := PhysicsRayQueryParameters3D.create(rp + Vector3.UP * 1.5, rp + Vector3.DOWN * 2.0)
			r3.exclude = [p.get_rid()]
			var h3 := space.intersect_ray(r3)
			if not h3.is_empty():
				ground_y = h3.position.y
				lowest = minf(lowest, rp.y - ground_y)
				highest = maxf(highest, rp.y - ground_y)
		check(absf(lowest) < 0.06, "it sits on the ground between hops (lowest %.3f m over the surface)" % lowest)
		check(highest > 0.2 and highest < 0.6, "and hops (peak %.2f m)" % highest)
		if render:
			var rr: Vector3 = race.rabbit.global_position
			var side: Vector3 = race.rabbit.global_basis.x
			hud_off = true
			look(rr + side * 2.2 + Vector3.UP * 0.9, rr + Vector3.UP * 0.35)
			await settle(3.0)
			await shot("06_race_rabbit_side")
			look(rr - race.rabbit.global_basis.z * 2.4 + Vector3.UP * 1.0, rr + Vector3.UP * 0.4)
			await shot("06_race_rabbit_front")
			race.start_race()
			await create_timer(3.4).timeout
			for k in 3:
				await create_timer(0.13).timeout
				var q: Vector3 = race.rabbit.global_position
				look(q + race.rabbit.global_basis.x * 3.0 + Vector3.UP * 0.9, q + Vector3.UP * 0.4)
				await shot("06_race_rabbit_hop_%d" % k)
			unlook()
	print("B35I RESULT %d passed, %d failed" % [passes, fails])
	quit(1 if fails > 0 else 0)
