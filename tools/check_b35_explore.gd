extends SceneTree
# b35 EXPLORE: Swamp Rabbit ears (0 ears = one jump, 14 = 15 chained hops, apex heights, refresh on landing), the Ear
# Keeper's three rising prices, save/load of ears + caches + secrets, every secret (ears, golden caches, the tunnel
# stash, overlooks, golden-rabbit spots, the cart, the race start) standing on real collision and not inside geometry,
# collected by standing on it, each hops:N claim within the hop model, the secrets API (neighborhood_progress,
# map_markers, collection), gossip, an overlook pan revealing markers, the golden rabbit of the day, the race (lose +
# win), the Mice on Main prize, and a glide launch with ears.
# XDG_DATA_HOME=$(mktemp -d /tmp/srs-data.XXXXXX) godot --headless --path game -s res://../tools/check_b35_explore.gd
var PLAYER: GDScript
var main: Node
var p: CharacterBody3D
var sec: Node
var ears: Node
var fails := 0
var passes := 0
var report := []

func check(ok: bool, label: String):
	print("B35 ", "PASS " if ok else "FAIL ", label)
	if ok: passes += 1
	else: fails += 1

func frames(n: int):
	for i in n: await physics_frame

func _initialize(): call_deferred("run")

func go(at: Vector3, exact := true):
	await main.teleport(at + Vector3.UP * 0.25, exact)
	p.velocity = Vector3.ZERO
	p.speed = 0.0
	await frames(30)

# --- hops -------------------------------------------------------------------------------------------------
var _hops := 0
func _on_hop(_i): _hops += 1

# Hold each jump until just before its apex. A two-frame tap is an
# intentionally smaller hop, while these checks cover full-height reach.
func chain_hops(n_frames: int) -> Array:
	_hops = 0
	var y0 := p.global_position.y
	var top := y0
	var remaining: int = p.air_hops_max
	var rising := false
	Input.action_press("jump")
	for f in n_frames:
		await physics_frame
		top = maxf(top, p.global_position.y)
		if f > 2 and p.is_on_floor(): break
		if Input.is_action_pressed("jump"):
			if p.velocity.y > 1.5: rising = true
			elif rising and not p.is_on_floor():
				rising = false
				Input.action_release("jump")
		elif remaining > 0:
			Input.action_press("jump")
			remaining -= 1
	Input.action_release("jump")
	await frames(10)
	return [_hops, top - y0]

# --- geometry ---------------------------------------------------------------------------------------------
func support(at: Vector3) -> Dictionary:  # the surface under a pickup point
	var space := p.get_world_3d().direct_space_state
	var rq := PhysicsRayQueryParameters3D.create(at + Vector3.UP * 2.5, at + Vector3.DOWN * 3.0)
	rq.exclude = [p.get_rid()]
	return space.intersect_ray(rq)

func blocked(at: Vector3) -> Array:  # colliders overlapping a standing capsule on this point
	var space := p.get_world_3d().direct_space_state
	var q := PhysicsShapeQueryParameters3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.3
	cap.height = 1.6
	q.shape = cap
	q.transform = Transform3D(Basis(), at + Vector3.UP * 0.95)
	q.exclude = [p.get_rid()]
	return space.intersect_shape(q, 4).map(func(h): return str(h.collider.name))

# the highest surface within 3-11 m that is at least 0.6 m lower: where a hop toward this point starts
func launch_from(at: Vector3) -> float:
	var space := p.get_world_3d().direct_space_state
	var best := -INF
	for r in [3.0, 5.0, 7.0, 9.0, 11.0]:
		for i in 16:
			var d: Vector2 = Vector2.from_angle(i * TAU / 16.0) * float(r)
			var a := Vector3(at.x + d.x, at.y + 1.0, at.z + d.y)
			var rq := PhysicsRayQueryParameters3D.create(a, a + Vector3.DOWN * 120.0)
			rq.exclude = [p.get_rid()]
			var hit := space.intersect_ray(rq)
			if not hit.is_empty() and hit.position.y < at.y - 0.6:
				best = maxf(best, hit.position.y)
	return best

func run():
	load("res://world/env.gd").save_quality("Basic")
	PLAYER = load("res://player/player.gd")
	main = load("res://main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	# The title defers city loading until a mode has been chosen.
	main.save.new_slot = false
	main.save.free_play = false
	await main.begin(false)
	await frames(5)
	p = main.me()
	main.env.frozen = true
	main.env.set_hour(12.0)
	sec = get_first_node_in_group("secrets")
	ears = get_first_node_in_group("rabbit_ears")
	check(sec != null and ears != null, "secrets + rabbit_ears groups present")
	if sec == null: return finish()
	p.air_hopped.connect(_on_hop)
	var late := "--late" in OS.get_cmdline_user_args()  # skip 1-5 (hops, shop, every pickup)
	if not late:
		main.save.rabbit_ears = []
		# 1. hops on the flat Fluor Field outfield grass
		# A new slot now starts on a bike. These apexes use the on-foot jump.
		p.mode = "walk"
		await go(main.ground(Vector2(-640.0, 330.0)), false)
		await frames(30)
		check(ears.count() == 0 and ears.max_hops() == 1, "0 ears: count 0, max_hops 1")
		var r0 := await chain_hops(200)
		report.append("0 ears: %d air hops, apex %.2f m" % r0)
		check(r0[0] == 0 and r0[1] > PLAYER.reach_height(0) * 0.8 and r0[1] < PLAYER.reach_height(0) * 1.2,  # b38 JUMP_H 1.9: bounds follow the model
			 "0 ears -> a single jump (%d midair hops, apex %.2f m)" % r0)
		# 2. the Ear Keeper: three ears at rising prices
		main.save.bucks = 2000
		var b0 := int(main.save.bucks)
		var ok1: bool = ears.buy()
		var ok2: bool = ears.buy()
		var ok3: bool = ears.buy()
		var ok4: bool = ears.buy()
		check(ok1 and ok2 and ok3 and not ok4 and ears.count() == 3 and b0 - int(main.save.bucks) == 1800 and ears.next_price() == -1,
			"Ear Keeper sells 3 ears at 300/600/900 (spent %d, count %d), a 4th refused" % [b0 - int(main.save.bucks), ears.count()])
		await frames(3)  # gear recalculates the new allowance on the next tick
		var r3 := await chain_hops(260)
		report.append("3 ears: %d air hops, apex %.2f m (model %.2f)" % [r3[0], r3[1], PLAYER.reach_height(3)])
		check(r3[0] == 3, "3 ears -> %d midair hops (apex %.2f m)" % r3)
		# 3. story grants (STORY's call) up to 14 total; idempotent; capped
		for q in ["q_a", "q_b", "q_c", "q_d", "q_e", "q_f", "q_a"]:
			call_group("rabbit_ears", "grant", q)
		check(ears.count() == 9, "6 story grants (+1 repeat ignored) -> 9 ears (got %d)" % ears.count())
		for e in ["x1", "x2", "x3", "x4", "x5", "x6"]: ears.grant(e)
		check(ears.count() == 14 and ears.max_hops() == 15 and ears.owned().size() == 14, "capped at 14 ears, max_hops 15")
		await frames(5)
		check(p.air_hops_max == 14, "player.air_hops_max follows the ears (%d)" % p.air_hops_max)
		var r14 := await chain_hops(600)
		report.append("14 ears: %d air hops, apex %.2f m (model %.2f)" % [r14[0], r14[1], PLAYER.reach_height(14)])
		check(r14[0] == 14 and r14[1] > PLAYER.reach_height(14) * 0.8 and r14[1] < PLAYER.reach_height(14) * 1.2,  # b38 JUMP_H 1.9
			 "14 ears -> 15 chained hops (14 midair), apex %.2f m" % r14[1])
		await frames(20)
		check(p.is_on_floor() and p.air_hops_used == 0, "landing refreshes every hop")
		# 4. save / load
		var disk = JSON.parse_string(FileAccess.get_file_as_string(main.SAVE))
		check(disk is Dictionary and disk.get("rabbit_ears", []).size() == 14, "ears persisted in the save file (%s)" % str(disk.get("rabbit_ears", []).size() if disk is Dictionary else "?"))
		# keep three real (shop) ears for the reach checks below: hidden ears must be collectable
		main.save.rabbit_ears = ["shop_1", "shop_2", "shop_3"]
		main.econ[1] = main.save
		# 5. every secret: supported, clear, collected by standing on it, hops claim within the model
		var p_mode: String = p.mode
		for e in sec.all_secrets():
			var at: Vector3 = sec.secret_pos(e)
			if e.id == "cache_falls_tower":
				await go(main.ground(Vector2(80.0, -60.0)), false)
				await frames(30)
				at = sec.secret_pos(e)
			await go(at)
			await frames(20)
			var hit := support(at)
			var sup: bool = not hit.is_empty() and absf(hit.position.y - at.y) < 0.45
			var clear := blocked(at + Vector3.UP * 0.1)
			var needs := str(e.get("needs", "walk"))
			var src := launch_from(at)
			var rise := at.y - src if src > -INF else 0.0
			var hops: int = sec.hops_needed(needs)
			var model_ok := true
			if needs.begins_with("hops:"):
				model_ok = hops <= 14 and rise <= PLAYER.reach_height(hops) + 1.75
			p.mode = "jetpack" if needs == "jetpack" else "walk"
			p.global_position = at + Vector3.UP * 0.2
			p.velocity = Vector3.ZERO
			await frames(45)
			var stood := absf(p.global_position.y - at.y) < 1.2
			var got: bool = sec.is_found(e)
			var line := "%-20s %-8s y %.2f on %s, rise %.1f m from %.1f, clear %s, stood %s, found %s, %s" % [e.id, needs, at.y,
				str(hit.collider.name) if not hit.is_empty() else "NOTHING", rise, src, str(clear), stood, got, sec.hood(e)]
			report.append(line)
			check(sup and clear.is_empty() and stood and got and model_ok, line)
	p.mode = "walk"
	# 6. overlooks, golden-rabbit spots, cart, race start: on real ground, dry, clear
	var ix := root.get_node("Interact")
	for o in sec.data.overlooks:
		var at: Vector3 = sec._v3(o.pos)
		await go(at)
		var hit := support(at)
		check(not hit.is_empty() and absf(hit.position.y - at.y) < 0.6 and blocked(at + Vector3.UP * 0.1).is_empty(), "overlook %s stands at y %.1f on %s" % [o.id, at.y, str(hit.collider.name) if hit else "NOTHING"])
	for d in sec.data.daily:
		var q := Vector2(float(d.xz[0]), float(d.xz[1]))
		await go(main.ground(q), false)
		var at: Vector3 = main.ground(q)
		var dry: bool = ix.swim.water_at(q).depth == 0.0
		check(dry and blocked(at + Vector3.UP * 0.1).is_empty() and not support(at).is_empty(), "golden-rabbit spot %s dry and clear (y %.1f)" % [d.id, at.y])
	var cart: Vector3 = sec._v3(sec.data.shop.pos)
	await go(cart, false)
	check(blocked(cart + Vector3.UP * 0.1).is_empty() and not support(cart).is_empty(), "Ear Keeper's Cart on open sidewalk at %s" % str(cart.round()))
	# 7. secrets API
	var hp: Dictionary = sec.neighborhood_progress()
	var tot := 0
	var fnd := 0
	for k in hp:
		tot += hp[k][1]
		fnd += hp[k][0]
	report.append("neighborhood_progress: " + JSON.stringify(hp))
	check(tot == sec.all_secrets().size() and (late or fnd >= sec.all_secrets().size() - 1), "neighborhood_progress covers all %d secrets (%d found)" % [tot, fnd])
	# Alternate locations remain discoverable after the 14-hop cap.
	var rows: Array = ears.entries()
	var slots: int = sec.data.story_ears + sec.data.shop.prices.size()
	var available := 0
	for e in sec.data.ears:
		if preload("res://content/difficulty.gd").pickup_available(main, e):
			available += 1
			check(rows.any(func(row): return row.id == e.id), "collection includes " + e.id)
	check(sec.collection().size() == tot and rows.size() == slots + available, "collection rows: %d secrets, %d ear rows" % [sec.collection().size(), ears.entries().size()])
	# fresh secrets state for the reveal checks
	main.save.rabbit_caches = []
	main.save.rabbit_ears = []
	main.save.secrets = {}
	main.econ[1] = main.save
	var pick: Dictionary = sec.gossip_pick(Vector2(0, 0))
	sec.daily_override = "2026-10-05"
	pick = sec.gossip_pick(Vector2(0, 0))
	check(pick.id == "daily:2026-10-05", "gossip tells of today's golden rabbit first (%s)" % pick.get("line", ""))
	sec.reveal(pick.id)
	pick = sec.gossip_pick(Vector2(0, 0))
	check(pick.id in ["ear_liberty_rocks", "cache_falls_rock", "springer_tunnel", "cache_honor_deck", "ear_paris_summit"], "then the nearest secret reachable with 0 ears (%s)" % pick.id)
	# 8. an overlook pan reveals markers
	await go(sec._v3(sec.data.overlooks[0].pos))
	var before: int = sec.map_markers().size()
	check(sec.start_overlook("look_liberty") and p.parked, "overlook starts, rider held")
	await frames(60 * 17)
	var after: Array = sec.map_markers()
	check(sec.look.is_empty() and not p.parked and after.size() > before, "pan ends, %d -> %d map markers" % [before, after.size()])
	report.append("markers after Liberty Bridge: " + ", ".join(after.map(func(m): return "%s %s" % [m.kind, m.label])))
	check(after.all(func(m): return m.pos is Vector3 and m.kind is String and m.label is String), "map_markers rows are {pos, kind, label}")
	# 9. golden rabbit of the day
	var b1 := int(main.save.bucks)
	await go(sec.daily_pos())
	await frames(30)
	check(sec.daily_found() and int(main.save.bucks) - b1 == sec.DAILY_BUCKS and int(sec.state().streak) == 1, "golden rabbit of the day: +%d, streak %s" % [int(main.save.bucks) - b1, str(sec.state().get("streak"))])
	# 10. race: stand still and lose, then win
	var race: Node = sec.race
	await go(race.start + Vector3(2, 0, 0), false)
	await frames(30)
	check(race._built and race.length_m > 380.0, "race path on the SRT, %.0f m" % race.length_m)
	if not race._built: return finish()
	race.start_race()
	await frames(60 * 3 + int(60.0 * race.length_m / float(race.cfg.speed)) + 30)
	check(race.phase in ["done", "idle"] and int(sec.state().race.get("wins", 0)) == 0, "standing still, the rabbit wins")
	await frames(60 * 4)
	var b2 := int(main.save.bucks)
	race.start_race()
	await frames(60 * 3 + 30)
	p.global_position = race.end_pos() + Vector3.UP * 0.3
	await frames(10)
	check(int(sec.state().race.get("wins", 0)) == 1 and int(main.save.bucks) - b2 == int(race.cfg.prize_first), "beating it pays %d" % (int(main.save.bucks) - b2))
	# 11. Mice on Main prize, once
	var b3 := int(main.save.bucks)
	sec.activity_complete("mice_on_main")
	sec.activity_complete("mice_on_main")
	check(int(main.save.bucks) - b3 == int(sec.data.mice_prize), "Mice on Main prize paid once (+%d)" % (int(main.save.bucks) - b3))
	# 12. glide still launches from the Honor Tower deck with ears
	for i in 14: ears.grant("g%d" % i)
	ix.enabled = true
	await go(Vector3(-1130.5, 37.89, -607.0))
	await frames(20)
	Input.action_press("jump")
	await frames(3)
	Input.action_release("jump")
	await frames(10)
	check(ix.glide.active, "glide launches from the Honor Tower deck with 14 ears")
	if ix.glide.active: ix.glide.land()
	ix.enabled = false
	# 13. saved secrets state reloads
	var disk2 = JSON.parse_string(FileAccess.get_file_as_string(main.SAVE))
	check(disk2 is Dictionary and disk2.get("secrets", {}).get("revealed", []).size() > 0 and disk2.get("secrets", {}).get("race", {}).get("wins", 0) == 1, "secrets state (revealed, race) persisted")
	finish()

func finish():
	print("B35 REPORT ----------")
	for l in report: print("  ", l)
	print("B35 %d passed, %d failed" % [passes, fails])
	quit(1 if fails else 0)
