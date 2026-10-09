extends SceneTree
var TAILS: GDScript
var PROG: GDScript
var failures := 0
class Rider extends Node3D:
	var stamina := 1.0
	var stamina_rings := 1
	var mode := "walk"
	var appearance := {}
class Main extends Node:
	var save := {"bucks": 5000, "owned": [], "story_completed": [], "done": []}
	var econ := {}
	var msg := ""
	var rider := Rider.new()
	func me(): return rider
	@rpc("authority", "call_local", "reliable")
	func set_save(account: Dictionary, _text: String): save = account
class Secrets extends Node:
	var commits := 0
	func commit(_s, _line): commits += 1
	func toast(_a, _b, _c): pass
class Life extends Node:
	var main: Node
	var catalog: Dictionary
	func apply_gear(): pass
func check(ok: bool, label: String):
	print("TAILS ", "PASS " if ok else "FAIL ", label)
	if not ok: failures += 1
func _initialize(): call_deferred("run")
func run():
	TAILS = load("res://explore/rabbit_tails.gd")
	PROG = load("res://content/progression.gd")
	var main := Main.new()
	root.add_child(main)
	main.add_child(main.rider)
	var sec := Secrets.new()
	main.add_child(sec)
	var tails: Node = TAILS.new()
	tails.main = main
	tails.sec = sec
	main.add_child(tails)
	tails.set_physics_process(false)
	check(tails.count() == 0 and main.rider.stamina_rings == 1, "old saves start with one reserve")
	main.rider.stamina = 0.5
	check(tails.grant("world_test"), "world reward granted")
	check(main.rider.stamina_rings == 2 and is_equal_approx(main.rider.stamina, 0.75), "new ring fills without losing stored energy")
	check(not tails.grant("world_test") and sec.commits == 1, "reward replay is idempotent")
	main.save.extra = "preserve"
	tails.mission_gift("q_mike_pizza")
	tails.mission_gift("q_mike_pizza")
	check(tails.count() == 2 and main.save.extra == "preserve", "NPC gift is idempotent and retains other save fields")
	main.save.bucks = 0
	check(not tails.buy() and tails.count() == 2 and main.save.bucks == 0, "insufficient balance never grants or charges")
	main.save.bucks = 5000
	check(tails.buy() and main.save.bucks == 4650 and tails.next_price() == 700, "store payment and rising price")
	check(tails.buy() and tails.buy() and tails.next_price() == -1, "shop inventory sells exactly once")
	var balance: int = main.save.bucks
	check(not tails.buy() and main.save.bucks == balance, "sold-out purchase never charges")
	for i in 20: tails.grant("cap_test_%d" % i)
	check(tails.count() == 10 and main.rider.stamina_rings == 11, "internal capacity enforced")
	main.rider.stamina = 0.25
	main.rider.stamina_rings = 1
	tails._apply_capacity()
	check(main.rider.stamina == 0.25 and main.rider.stamina_rings == 11, "loaded normalized energy is retained")
	for rings in [1, 2, 3, 4, 7, 11]:
		for energy in [0.0, 0.1, 0.25, 0.6, 1.0]:
			var total := 0.0
			var partial := 0
			var spent := false
			var sequential := true
			for i in rings:
				var fill: float = TAILS.ring_fill(energy, rings, i)
				total += fill
				if fill > 0 and fill < 1: partial += 1
				if spent and fill > 0: sequential = false
				if fill == 0: spent = true
			check(is_equal_approx(total, energy * rings) and partial <= 1 and sequential, "sequential fill %d rings %.2f" % [rings, energy])
	var life := Life.new()
	life.main = main
	life.catalog = JSON.parse_string(FileAccess.get_file_as_string("res://data/lifestyle.json"))
	main.add_child(life)
	var prog: Node = PROG.new()
	prog.life = life
	life.add_child(prog)
	prog.set_process(false)
	main.save.owned = ["perk_trail_stride", "perk_cotton_rest", "perk_mikes_momentum", "perk_shannons_breather"]
	var stats: Dictionary = prog.compute_stats(main.rider)
	check(is_equal_approx(stats.endurance, 0.35) and is_equal_approx(stats.regen, 0.65), "new purchased and mission perks stack")
	main.save.story_completed = ["q_mike_pizza", "q_shannon_tour"]
	for rule in prog.data.unlock_rules:
		if str(rule.id).begins_with("tail_gift_"): check(prog.rule_met(rule, main.save), "completion rule " + rule.id)
	main.save.owned = []
	prog.data = prog.data.duplicate(true)
	prog.data.unlock_rules = prog.data.unlock_rules.filter(func(r): return str(r.id).begins_with("tail_gift_"))
	var gifts: Array = prog.evaluate_unlocks(false)
	check(gifts.size() == 2 and "perk_mikes_momentum" in main.save.owned and "perk_shannons_breather" in main.save.owned, "mission completion actually grants both permanent gifts")
	check(prog.evaluate_unlocks(false).is_empty() and main.save.owned.size() == 2, "completion perk rewards never duplicate")
	var model: Node = TAILS.rabbit_mesh(main.rider)
	check(model.get_node_or_null("RabbitBody") != null and model.get_node_or_null("CottonTail") != null, "pickup and store icon include body and tail")
	check(load("res://ui/hud.gd") != null and load("res://ui/ride_store.gd") != null and load("res://ui/collection_screen.gd") != null and load("res://content/content.gd") != null, "HUD, store, collection and mission integration parse")
	print("TAILS failures: ", failures)
	main.free()
	quit(1 if failures else 0)
