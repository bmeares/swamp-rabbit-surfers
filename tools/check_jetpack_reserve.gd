extends SceneTree
var failures := 0
func _initialize(): call_deferred("run")
func check(ok: bool, label: String):
	print("RESERVE ", "PASS " if ok else "FAIL ", label)
	if not ok: failures += 1
func burn(player: Node, climbing: bool, party := false) -> float:
	player.position = Vector3(0, 30, 0)
	player.velocity = Vector3.ZERO
	player.fuel = 1.0
	player.free_play = false
	player.mode = "jetpack"
	player.party_stats = {"speed": 1.0} if party else {}
	if climbing: Input.action_press("jump")
	else: Input.action_press("move_forward")
	for i in 120:
		await physics_frame
		player._drive(1.0 / 60.0)
	Input.action_release("jump")
	Input.action_release("move_forward")
	return (1.0 - player.fuel) / 2.0
func run():
	for node in root.get_children(): node.process_mode = Node.PROCESS_MODE_DISABLED
	var fixture = load("res://../tools/jetpack_reserve_fixture.gd")
	var main = fixture.Main.new()
	main.name = "Main"
	main.PLAYER = load("res://player/player.gd")
	main.save = {"bucks": 10000, "owned": ["jetpack"], "free_play": false}
	main.econ[1] = main.save
	root.add_child(main)
	var player: Node = main.PLAYER.new()
	player.name = "1"
	main.players.add_child(player)
	player.set_physics_process(false)
	var life = fixture.Life.new()
	life.main = main
	main.add_child(life)
	main.lifestyle = life
	var progression: Node = life.progression
	var ids: Array = progression.FUEL_TIERS
	check(ids.size() == 4 and progression.item(ids[0]).price == 900, "four paid tiers retain the original900-Buck reserve")
	life.purchase_item(ids[3])
	check(main.save.bucks == 10000 and ids[3] not in main.save.owned and main.msg.contains("Tier 3"), "server purchase rejects skipping straight to the top tier")
	var durations := []
	var cruising := []
	for tier in 5:
		if tier > 0:
			var item: Dictionary = progression.item(ids[tier - 1])
			var before: int = main.save.bucks
			life.purchase_item(item.id)
			check(item.id in main.save.owned and main.save.bucks == before - int(item.price), "tier%d charges its listed cost and is saved" % tier)
			var paid: int = main.save.bucks
			life.purchase_item(item.id)
			check(main.save.bucks == paid and main.save.owned.count(item.id) == 1, "tier%d cannot charge or stack twice" % tier)
		progression.apply(player)
		var climbing: float = await burn(player, true)
		var cruise: float = await burn(player, false)
		durations.append(1.0 / climbing)
		cruising.append(cruise)
	check(is_equal_approx(durations[0], 6.25) and durations[1] > 9.5 and durations[2] > 12.4 and durations[3] > 15.5 and durations[4] > 20.7, "actual upward thrust lasts longer at every paid tier: " + str(durations))
	check(is_equal_approx(cruising[0], 0.032) and is_equal_approx(cruising[1], 0.032 * 0.65) and is_equal_approx(cruising[1], cruising[4]), "legacy reserve improves level flight; new ascent tiers leave it unchanged: " + str(cruising))
	var competitive: float = await burn(player, true, true)
	check(is_equal_approx(competitive, 0.16), "Party upward thrust ignores exploration equipment")
	player.party_stats = {}
	var saved: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("user://rabbit_legs_save.json"))
	main.save = saved
	main.econ[1] = saved
	progression.apply(player)
	check(progression.fuel_level(saved.owned) == 4 and is_equal_approx(player.gear_fuel * player.gear_climb_fuel, 0.30), "reloading saved purchases preserves the fourth ascent tier")
	main.save = {"bucks": 0, "owned": ["jetpack", ids[0]], "free_play": false}
	main.econ[1] = main.save
	progression.apply(player)
	check(is_equal_approx(player.gear_fuel, 0.65) and is_equal_approx(player.gear_climb_fuel, 1.0), "older reserve ownership keeps exactly its original benefits")
	life.purchase_item(ids[1])
	check(main.save.owned.size() == 2 and main.save.bucks == 0, "insufficient funds never grant the next tier")
	check(progression.fuel_level([ids[0], ids[3]]) == 1, "missing intermediate tiers cannot multiply or bypass the purchase chain")
	main.free()
	print("RESERVE failures: ", failures)
	quit(1 if failures else 0)
