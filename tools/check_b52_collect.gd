# b52 COLLECT: in local co-op, player 2 (and 3-4) pick up collectibles too, not only player 1.
# P2 joins as a guest on pad 1; P2 alone is moved onto today's golden rabbit, a Swamp Rabbit ear and a hidden rabbit
# token. Each is collected once, credited once into player 1's save (+ the guest's session earnings), named "P2 found".
# Run: XDG_DATA_HOME=$(mktemp -d /tmp/srs-data.XXXXXX) godot --headless --path game -s ../tools/check_b52_collect.gd
extends SceneTree
var fails := 0

func ok(c: bool, what: String):
	print(("PASS " if c else "FAIL ") + what)
	if not c: fails += 1

func _initialize(): call_deferred("run")

func frames(n: int):
	for i in n: await physics_frame

# hold P2 on a spot (P1 parked 12 m away so it cannot be the one collecting) for a few pickup ticks
func hold(main: Node, p1: Node3D, p2: Node3D, at: Vector3, n := 40) -> String:
	# A park discovery may take over the shared message later in the hold.
	var notice := ""
	for i in n:
		p1.global_position = at + Vector3(12, 0.2, 0)
		p1.velocity = Vector3.ZERO
		p2.global_position = at + Vector3.UP * 0.1
		p2.velocity = Vector3.ZERO
		await physics_frame
		if String(main.msg).begins_with("P2 found"): notice = main.msg
	return notice

func bucks(main: Node) -> int:
	return int(main.econ.get(1, main.save).get("bucks", 0))

func run():
	load("res://world/env.gd").save_quality("Basic")
	var main: Node = load("res://main.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	await process_frame
	main._offline()
	main.menus.hide_title()
	main.get_viewport().disable_3d = false
	await frames(90)
	var p1: Node3D = main.me()
	ok(p1 != null and main.world_ready, "world ready, player 1 spawned")
	var coop: Node = main.local_coop()
	coop.join(1, 0)
	await frames(10)
	var p2: Node3D = coop.members[0].rider if coop.members.size() > 0 else null
	ok(p2 != null and int(p2.coop_index) == 2, "player 2 joined as a guest")
	coop._snapshot()
	var m2: Dictionary = coop.members[0]
	var sec: Node = get_first_node_in_group("secrets")
	# --- golden rabbit of the day ----------------------------------------------------------------------------------
	ok(sec != null and not sec.daily_spot().is_empty() and not sec.daily_found(), "a golden rabbit hides today")
	var at: Vector3 = sec.daily_pos()
	var b0 := bucks(main)
	main.msg = ""
	var notice := await hold(main, p1, p2, at)
	ok(sec.daily_found(), "P2 on the golden rabbit collects it")
	var gain := bucks(main) - b0
	ok(gain > 0, "golden rabbit pays player 1's save (+%d)" % gain)
	ok(notice.begins_with("P2 found the golden rabbit"), "the line names P2 (%s)" % notice)
	ok(String(m2.get("note", "")).begins_with("P2 found"), "P2's own view note names the find")
	var b1 := bucks(main)
	await hold(main, p1, p2, at, 20)
	ok(bucks(main) == b1, "credited once (no repeat while standing on it)")
	coop._share()
	ok(int(m2.earned) == gain, "the guest's session earnings get the same +%d once (%d)" % [gain, int(m2.earned)])
	# --- a Swamp Rabbit ear -----------------------------------------------------------------------------------------
	var ears: Node = sec.ears
	var ear: Dictionary = {}
	for e in ears.hidden:
		if e.id not in ears.owned() and e.pos[1] != null and preload("res://content/difficulty.gd").pickup_available(main, e):
			ear = e
			break
	if ear.is_empty():
		for e in ears.hidden:
			if e.id not in ears.owned():
				ear = e
				break
	ok(not ear.is_empty(), "an unfound ear to test")
	if not ear.is_empty():
		var n0: int = ears.owned().size()
		notice = await hold(main, p1, p2, ears.hidden_pos(ear))
		ok(ear.id in ears.owned() and ears.owned().size() == n0 + 1, "P2 on an ear collects it (once)")
		ok(notice.begins_with("P2 found a Swamp Rabbit ear"), "ear line names P2 (%s)" % notice)
	# --- a hidden rabbit token (Rabbit Bucks) ---------------------------------------------------------------------
	var tk: Node = main.lifestyle.rabbit_tokens if main.lifestyle else null
	ok(tk != null and tk.tokens.size() > 0, "rabbit tokens loaded")
	if tk:
		var token: Dictionary = {}
		for t in tk.tokens:
			if t.id not in tk.collected(main.econ[1]) and tk.position_for(t, true).is_finite():
				token = t
				break
		ok(not token.is_empty(), "an uncollected hidden rabbit to test")
		if not token.is_empty():
			coop._snapshot()
			var c0 := bucks(main)
			var e0 := int(m2.earned)
			notice = await hold(main, p1, p2, tk.position_for(token, true), 30)
			ok(token.id in tk.collected(main.econ[1]), "P2 on a hidden rabbit collects it")
			ok(bucks(main) - c0 == tk.VALUE, "credited once: +%d (got +%d)" % [tk.VALUE, bucks(main) - c0])
			ok(notice.begins_with("P2 found a hidden rabbit"), "token line names P2 (%s)" % notice)
			coop._share()
			ok(int(m2.earned) - e0 == tk.VALUE, "guest earnings +%d once" % tk.VALUE)
	# P2 alone reaches a hidden spot. Both players share its journal entry.
	var ex: Node = root.get_node("Interact/explore")
	var spot: Dictionary = ex.spots.list.filter(func(s): return s.id == "wyche_pavilion")[0]
	var place := Vector3(spot.x, ex.world.terrain.height(spot.x, spot.z), spot.z)
	for i in 30:
		p1.global_position = place + Vector3(45, .1, 0)
		p2.global_position = place + Vector3.UP * .1
		await physics_frame
	ok(ex.journal().spots.has(spot.id) and ex.journal().frames.count(spot.reward.id) == 1, "P2 unlocks one shared postcard frame")
	print("CHECK b52 collect: %s (%d fails)" % ["PASS" if fails == 0 else "FAIL", fails])
	quit(1 if fails else 0)
