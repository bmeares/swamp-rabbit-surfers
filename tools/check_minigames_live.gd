# Real Main/Interact integration: journal selection, mice placement, purchases, Fly Ball, zoo checklist.
# Run with a fresh XDG_DATA_HOME: godot --headless --path game -s ../tools/check_minigames_live.gd
extends SceneTree

const MAIN = preload("res://main.gd")
const PLAYER = preload("res://player/player.gd")
var bad := 0

func ok(label: String, yes: bool, detail := ""):
	print("%-20s %s %s" % [label, "ok" if yes else "FAIL", detail])
	bad += int(not yes)

func _initialize():
	call_deferred("run")

func run():
	var main: Node3D = MAIN.new()
	main.name = "Main"
	root.add_child(main)
	while not main.has_node("World") or main.get_node("World").get("terrain") == null:
		await process_frame
	var p: CharacterBody3D = PLAYER.new()
	p.name = "1"
	p.position = main.ground(Vector2(main.lm.main_street.x, main.lm.main_street.z)) + Vector3.UP
	main.players.add_child(p)
	main.menus.hide_title()
	main.save.free_play = true
	main.save.bucks = 1000
	await process_frame
	var ex: Node = root.get_node("Interact").explore
	var mg: Node = ex.minigames
	ok("real binding", ex.bind() and ex.rider() == p)
	ok("zoo contract", mg.by_id.zoo_visit.targets.size() == 10 and "aldabra_tortoise" in mg.by_id.zoo_visit.targets)
	var journal: Control = load("res://ui/journal.gd").new()
	journal.ex = ex
	root.add_child(journal)
	await process_frame
	var cards: Node = journal.find_child("Activities", true, false)
	ok("journal rows", cards != null and cards.get_child_count() == 9)
	var mouse_card: Node = cards.get_node("mice_on_main") if cards else null
	var mouse_button: Button = mouse_card.find_child("Select", true, false) if mouse_card else null
	if mouse_button: mouse_button.pressed.emit()
	ok("journal selection", mg.state().selected == "mice_on_main")
	mg._street_points()
	ok("nine mice placed", mg.mice.size() == 9 and mg._mice_root != null and mg._mice_root.get_child_count() == 9)
	ok("real mouse corridor", mg.mice.size() == 9 and mg.mice[-1].distance_to(mg.WESTIN_XZ) < 120.0 and mg.mice[-1].distance_to(Vector2(main.lm.peace_center.x, main.lm.peace_center.z)) > 120.0)
	if mg.mice.size() == 9:
		p.global_position = main.ground(mg.mice[0]) + Vector3.UP
		mg._street_tick("mice_on_main", p)
	ok("mouse trigger", mg.state().progress.get("mice_on_main", {}).has("mouse_1"))
	mg.select("main_st_walk")
	p.mode = "bike"
	p.global_position = main.ground(mg.blocks[0]) + Vector3.UP
	mg._street_tick("main_st_walk", p)
	ok("walk mode gate", mg.state().progress.get("main_st_walk", {}).is_empty())
	p.mode = "walk"
	mg._street_tick("main_st_walk", p)
	ok("walk trigger", mg.state().progress.get("main_st_walk", {}).has("block_1"))
	mg.select("drive_game")
	main.minigame_fly_catch()
	ok("Fly Ball RPC hook", mg.state().progress.get("drive_game", {}).has("catch_1"))
	mg.select("coffee_circuit")
	var menu: Array = main.content.data.restaurants.coffee_coffee.menu
	var coffee_index := -1
	for i in menu.size():
		if String(menu[i].item).to_lower().contains("coffee"):
			coffee_index = i
			break
	var bought: bool = coffee_index >= 0 and main.content.buy("coffee_coffee", coffee_index)
	ok("purchase hook", bought and mg.state().progress.get("coffee_circuit", {}).has("coffee_coffee"))
	mg.select("zoo_visit")
	var animal := Node3D.new()
	animal.add_to_group("zoo_animal")
	animal.set_meta("species_id", "masai_giraffe")
	root.add_child(animal)
	p.global_position = Vector3.ZERO
	for i in 120: mg._zoo_tick(p, 1.0 / 60.0)
	ok("zoo observation", mg.state().progress.get("zoo_visit", {}).has("masai_giraffe"))
	mg.select("architecture_tour")
	for key in mg.by_id.architecture_tour.targets:
		if not main.lm.has(key): continue
		p.global_position = main.lm[key]
		for i in 121: mg._architecture_tick(p, 1.0 / 60.0)
	ok("architecture visit", mg.state().progress.get("architecture_tour", {}).size() == 3)
	mg.select("festival_passport")
	var events: Node = root.get_node("Events")
	events.festival_override = "fall_for_greenville"
	events.refresh()
	var stalls: Array = events.props.get("fall_for_greenville", []).filter(func(n): return n.get_meta("kind") == "food_tent")
	if not stalls.is_empty():
		p.global_position = stalls[0].global_position
		for i in 121: mg._festival_tick(p, 1.0 / 60.0)
	ok("festival visit", mg.state().progress.get("festival_passport", {}).has("fall_for_greenville"))
	events.festival_override = ""
	events.refresh()
	print("MINIGAMES LIVE %s" % ("PASS" if bad == 0 else "FAIL (%d)" % bad))
	quit(bad)
