# Focused journal activity progression without loading the whole streamed world.
extends SceneTree

class FakeMain:
	extends Node
	var free := false
	func free_play() -> bool: return free

class FakeExplore:
	extends Node
	var main := FakeMain.new()
	var save := {"done": []}
	var commits := 0
	var toasts := 0
	func bind() -> bool: return false
	func st() -> Dictionary: return save
	func commit(): commits += 1
	func show_toast(_k: String, _t: String, _l := "", _secs := 3.2): toasts += 1

var bad := 0
func ok(label: String, yes: bool):
	print("%-20s %s" % [label, "ok" if yes else "FAIL"])
	bad += int(not yes)

func _initialize():
	var ex := FakeExplore.new()
	root.add_child(ex)
	var mg: Node = load("res://interact/minigames.gd").new()
	mg.ex = ex
	ex.add_child(mg)
	await process_frame
	ok("nine activities", mg.activities.size() == 9)
	ok("story gate", not mg.available("coffee_circuit") and not mg.select("coffee_circuit"))
	ex.main.free = true
	ok("free play unlock", mg.available("coffee_circuit") and mg.select("coffee_circuit"))
	mg.notify_purchase("coffee_coffee", "Muffin")
	ok("coffee item required", mg.state().progress.get("coffee_circuit", {}).is_empty())
	mg.notify_purchase("coffee_coffee", "Latte")
	mg.notify_purchase("coffee_coffee", "Iced coffee")
	mg.notify_purchase("bridge_city_coffee", "Coffee")
	mg.notify_purchase("canvas_coffee_at_gcca", "Coffee")
	ok("unique coffee shops", mg.state().completed.has("coffee_circuit") and mg.state().progress.coffee_circuit.size() == 3)
	ok("select food", mg.select("food_tour"))
	mg.notify_purchase("shop_a", "Brisket taco")
	mg.notify_purchase("shop_a", "Brisket taco")
	mg.notify_purchase("shop_b", "Pimento cheese dog")
	mg.notify_purchase("shop_c", "Peach ice cream")
	ok("unique meal businesses", mg.state().completed.has("food_tour") and mg.state().progress.food_tour.size() == 3)
	mg.select("drive_game")
	for i in 5: mg.notify_fly_catch()
	ok("five actual catches", mg.state().completed.has("drive_game"))
	mg.select("festival_passport")
	mg.note("festival", "artisphere")
	ok("selected only", mg.state().progress.festival_passport.size() == 1 and mg.state().completed.has("drive_game"))
	var before: int = ex.commits
	var again: Node = load("res://interact/minigames.gd").new()
	again.ex = ex
	ex.add_child(again)
	await process_frame
	ok("persisted state", again.state().completed.has("drive_game") and again.state().progress.festival_passport.has("artisphere") and ex.commits == before)
	print("MINIGAMES %s" % ("PASS" if bad == 0 else "FAIL (%d)" % bad))
	quit(bad)
