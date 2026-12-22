extends SceneTree
# Focused lifecycle and real movement regression; tools/run_check.sh --fps check_rabbit_legs.
var LEGS: GDScript
var EARS: GDScript
var FREE_PLAY: GDScript
var failures := 0

class Companion extends Node3D:
	var rabbit_sprint_speed := 1.0
	var coop_index := 2

func check(ok: bool, label: String):
	print("LEGS ", "PASS " if ok else "FAIL ", label)
	if not ok: failures += 1

func _initialize(): call_deferred("run")

func measure(p: Node, mode: String, sprint: bool, bonus: float, party: bool) -> float:
	p.mode = mode
	p.position = Vector3(0, 0.02, 0)
	p.rotation = Vector3.ZERO
	p.speed = 0.0
	p.velocity = Vector3.ZERO
	p.stamina = 1.0
	p.sprint_exhausted = false
	p.rabbit_sprint_speed = bonus
	p.party_stats = {"speed": 1.0} if party else {}
	Input.action_press("move_forward")
	if sprint: Input.action_press("sprint")
	else: Input.action_release("sprint")
	for i in 180:
		await physics_frame
		p._drive(1.0 / 60.0)
	Input.action_release("move_forward")
	Input.action_release("sprint")
	return p.speed

func run():
	LEGS = load("res://explore/rabbit_legs.gd")
	EARS = load("res://explore/rabbit_ears.gd")
	FREE_PLAY = load("res://content/free_play_unlocks.gd")
	var fixture = load("res://../tools/rabbit_powerups_fixture.gd")
	for node in root.get_children(): node.process_mode = Node.PROCESS_MODE_DISABLED
	var main = fixture.Main.new()
	main.name = "Main"
	main.save = {"bucks": 5000, "owned": [], "done": [], "flags": [], "quests": {}, "free_play": false}
	root.add_child(main)
	var floor := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = WorldBoundaryShape3D.new()
	floor.add_child(shape)
	main.add_child(floor)
	var p: Node = load("res://player/player.gd").new()
	p.name = "1"
	main.players.add_child(p)
	p.set_physics_process(false)
	var sec = fixture.Secrets.new()
	sec.main = main
	main.add_child(sec)
	var legs = LEGS.new()
	legs.main = main
	legs.sec = sec
	main.add_child(legs)
	legs.set_physics_process(false)
	check(legs.count() == 0 and p.rabbit_sprint_speed == 1.0, "older story save starts at normal sprint speed")
	legs.mission_gift("q_mike_pizza")
	legs.mission_gift("q_mike_pizza")
	check(legs.count() == 1 and sec.commits == 1 and is_equal_approx(p.rabbit_sprint_speed, 1.05), "mission gift adds five percent exactly once")
	main.save.bucks = 0
	check(not legs.buy() and legs.count() == 1 and main.save.bucks == 0 and not main.save.has("rabbit_powerup_purchases"), "insufficient funds neither charge nor record a purchase")
	main.save.bucks = 400
	check(legs.buy() and main.save.bucks == 150 and legs.next_price() == 500, "Mike's 400 Bucks cover the first pair and record a purchase")
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://explore/secrets.json"))
	legs.hidden = [data.legs[0]]
	p.global_position = main.ground(Vector2(data.legs[0].pos[0], data.legs[0].pos[2]))
	var au := root.get_node_or_null("Audio")
	if au: au.played.clear()
	legs._physics_process(0.11)
	check(data.legs[0].id in legs.owned() and legs.count() == 3, "walking to the placed world pickup collects a pair")
	check(legs.pickup_event() == "park_discovered" and au != null and "park_discovered" in au.played, "the world pickup plays the Legs jingle")
	main.save.bucks = 5000
	check(legs.buy() and legs.buy() and legs.next_price() == -1, "all three shop pairs have rising prices and sell once")
	var balance: int = main.save.bucks
	check(not legs.buy() and main.save.bucks == balance, "sold-out shop does not charge")
	for i in 20: legs.grant("cap_test_%d" % i)
	check(legs.count() == 10 and is_equal_approx(p.rabbit_sprint_speed, 1.5), "ten-pair cap gives fifty percent sprint speed")
	var saved: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("user://rabbit_legs_save.json"))
	main.save = saved
	p.rabbit_sprint_speed = 1.0
	legs._apply_capacity()
	check(legs.count() == 10 and is_equal_approx(p.rabbit_sprint_speed, 1.5) and saved.rabbit_powerup_purchases.size() == 3, "save reload restores speed and purchase history")
	legs.main = null # Movement measurements supply their own equipment values.
	for mode in ["walk", "bike"]:
		var cruise: float = await measure(p, mode, false, 1.0, false)
		var cruise_legs: float = await measure(p, mode, false, 1.5, false)
		var sprint: float = await measure(p, mode, true, 1.0, false)
		var sprint_legs: float = await measure(p, mode, true, 1.5, false)
		var party: float = await measure(p, mode, true, 1.0, true)
		var party_legs: float = await measure(p, mode, true, 1.5, true)
		check(is_equal_approx(cruise, cruise_legs) and sprint_legs > sprint * (1.45 if mode == "walk" else 1.2),  # a bike rolls against the air since 2.67
			 "%s: real movement gains sprint speed while cruise stays unchanged (%s)" % [mode, [cruise, cruise_legs, sprint, sprint_legs]])
		check(is_equal_approx(party, party_legs), "%s: equipment speed stays outside balanced Party matches" % mode)
	p.party_stats = {}
	legs.main = main
	var content = fixture.Content.new()
	content.main = main
	var quests: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/content/quests.json"))
	var npcs: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/content/npcs.json"))
	content.data = {"quests": content._by_id(quests.quests), "npcs": npcs}
	main.add_child(content)
	# Keep ControllerUI out of the movement fixture's modal plumbing; the real UI path is covered in mod_story.
	main.save = {"bucks": 400, "owned": [], "done": [], "flags": [], "quests": {}, "reedy_visit": {"quest": "q_steve_concert", "ride": "skates"}}
	legs.mission_gift("q_mike_pizza")
	check(not content.powerup_purchased() and content.REEDY.objective(content).contains("Ears, Tails or Legs"), "a free mission pair is no purchase: the shop visit after Steve's chapter is about power-ups")
	check(legs.buy(), "a paid pair can be bought on that visit")
	check(content.powerup_purchased() and not content.REEDY._powerup_first(content), "whoever has bought a power-up is shown the new ride instead")
	for old in [{"step": 1, "n": 0.0, "v": 62}, {"step": 1, "n": 0.0, "v": 66}, {"step": 2, "n": 0.0, "v": 93}]:   # the talk; the shop step of 2.62 to 2.66; the talk after it
		var legacy := {"quests": {"q_steve_concert": old}, "done": []}
		content._repair_quests(legacy)
		content._repair_quests(legacy)
		check(int(legacy.quests.q_steve_concert.step) == 1, "a save after the song goes on with the talk to Steve (%s)" % str(old))
	var ears = EARS.new()
	ears.main = main
	ears.sec = sec
	main.add_child(ears)
	ears.set_physics_process(false)
	main.save = {"bucks": 500, "rabbit_ears": [], "ear_gifts": []}
	ears.gift("q_steve_concert")
	check(not content.powerup_purchased(), "Ear Keeper's free cart gift does not count as shopping")
	main.save.bucks = 1000
	check(ears.buy() and content.powerup_purchased(), "buying an Ear counts after a free cart gift")
	main.save = {"bucks": 500, "rabbit_ears": range(EARS.TOTAL)}
	check(not ears.buy() and main.save.bucks == 500, "Ear cap cannot charge for an ungrantable power-up")
	var free := {"free_play": true}
	check(FREE_PLAY.grant(free) and free.rabbit_legs.size() == 10 and not FREE_PLAY.grant(free), "Free Play grants all ten source IDs idempotently")
	check(LEGS.LEG_MISSION_GIFTS.size() + LEGS.LEG_PRICES.size() + data.legs.size() == LEGS.CAP, "mission, shop and world sources total ten pairs")
	main.save = {"bucks": 1000, "rabbit_legs": range(10)}
	check(not legs.buy() and main.save.bucks == 1000, "pair cap cannot charge for a shop pair that cannot be granted")
	main.save = {"bucks": 0, "rabbit_legs": ["host_old"], "rabbit_tails": ["tail_old"]}
	var coop: Node = load("res://coop/coop.gd").new()
	coop.main = main
	main.coop = coop
	main.add_child(coop)
	coop.set_process(false)
	coop.set_physics_process(false)
	var companion := Companion.new()
	main.players.add_child(companion)
	var member := {"rider": companion, "slot": 2, "earned": 0, "dirty": false,
		"save": {"bucks": 0, "rabbit_legs": ["personal_a", "personal_b", "personal_c"], "rabbit_tails": ["tail_personal"]}}
	coop.members = [member]
	coop._snapshot()
	legs.grant("shared_world")
	main.save.rabbit_tails.append("tail_shared")
	coop._share()
	coop._share()
	coop.save_profiles()
	var joined: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("user://slot_2.json"))
	check(joined.rabbit_legs.size() == 4 and joined.rabbit_legs.count("shared_world") == 1 and joined.rabbit_tails == ["tail_personal", "tail_shared"], "co-op records new Tails and Legs once in the joined slot while preserving its collection")
	member.save = joined
	companion.rabbit_sprint_speed = 1.0
	legs._apply_capacity()
	check(is_equal_approx(companion.rabbit_sprint_speed, 1.2) and is_equal_approx(p.rabbit_sprint_speed, 1.1), "reloaded co-op profile retains its stronger sprint collection without downgrading to the host")
	main.coop = null
	coop.members.clear()
	coop.free()
	companion.free()
	await process_frame # Finish the conversation widget's deferred mount before freeing its owner.
	main.free()
	await process_frame
	print("LEGS failures: ", failures)
	quit(1 if failures else 0)
