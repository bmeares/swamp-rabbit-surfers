extends SceneTree
# tools/run_check.sh --fps check_bike_tricks
# Use the same real input map and asset-free rider as check_world_tricks.
const SAVE_FILE := preload("res://save_file.gd")
const STEP := 0.05
var failures := 0

class MainFixture extends Node:
	var menus: Node
	var map: Node
	var lifestyle: Node
	var content: Node
	var travel: Node
	var menu: Node
	var cutscenes: Node
	var travel_pending := false
	var SAVE := "user://trick_check.json"
	var save := {"bucks": 21}
	var coop: Node
	var host: Node
	func me(): return host
	func free_play(): return true

func _initialize(): run.call_deferred()

func check(ok: bool, label: String):
	print("BIKE_TRICKS ", "PASS " if ok else "FAIL ", label)
	if not ok: failures += 1

func rider(main: Node, index: int):
	var r = load("res://../tools/world_tricks_rider_fixture.gd").new()
	r.name = str(index)
	if index > 1:
		main.coop._make_actions(index, index)
		r.coop_index = index
		r.input_prefix = "p%d_" % index
	main.add_child(r)
	r.mode = "bike"
	r.speed = 8.0
	return r

func tick(r: Node, frames := 1):
	for i in frames:
		r._trick_input(STEP)
		r.animate_trick(STEP)

func air(r: Node, frames: int):
	r.floor_fixture = false
	await process_frame
	Input.action_press(r._act("trick"))
	tick(r)
	Input.action_release(r._act("trick"))
	await process_frame
	await process_frame
	tick(r, frames - 1)

func land(r: Node, impact := 6.0):
	r._fall_vy = -impact
	r.floor_fixture = true
	tick(r)

func wheelie(r: Node, frames: int):
	Input.action_press(r._act("trick"))
	tick(r, frames)
	Input.action_release(r._act("trick"))
	tick(r, 5)

func run():
	if FileAccess.file_exists("user://slot_9002.json") or FileAccess.file_exists("user://trick_check.json"):
		quit(2)
		return
	for child in root.get_children(): child.process_mode = Node.PROCESS_MODE_DISABLED
	var main := MainFixture.new()
	main.name = "Main"
	root.add_child(main)
	main.coop = load("res://coop/coop.gd").new()
	main.coop.main = main
	var p1 = rider(main, 1)
	main.host = p1
	var p2 = rider(main, 2)
	var guest = rider(main, 3)
	# Never use a playable slot number in a standalone check.
	var member := {"index": 2, "rider": p2, "save": {"bucks": 42}, "slot": 9002, "dirty": false}
	var visitor := {"index": 3, "rider": guest, "save": {}, "slot": 0, "dirty": false}
	check(SAVE_FILE.write("user://slot_9002.json", member.save), "player two joins from a saved slot")
	main.coop.members.append_array([member, visitor])

	p1.speed = 0.0
	wheelie(p1, 90)
	p1.speed = 8.0
	wheelie(p1, 10)
	p1.air_tricks = true
	wheelie(p1, 60)
	p1.air_tricks = false
	p1.start_trick("wheelie", 3.0)
	tick(p1, 65)
	check(not main.save.has("bike_tricks"), "stationary, brief, Trick Jam and scripted poses earn nothing")

	await air(p1, 20)
	check(p1.trick_kind == "" and not main.save.has("bike_tricks"), "an expired pose still waits for touchdown")
	land(p1)
	check(p1._trick_run.chain == 1 and p1.get_node("TrickCue").text == "Clean landing", "clean landing after the pose ends")
	await air(p1, 20)
	await air(p1, 6)
	land(p1, 8.0)
	check(main.save.bike_tricks.best_chain == 3 and p1.get_node("TrickCue").text.contains("×3"), "two moves in one jump link with the last landing")
	var tag: Label3D = p1.get_node("TrickCue")
	wheelie(p1, 112)
	check(p1._trick_run.chain == 4 and main.save.bike_tricks.best_wheelie_tenths == 56, "one long wheelie adds one link and keeps tenths")
	check(tag == p1.get_node("TrickCue") and tag.text.begins_with("★"), "a single cue updates for a personal best")
	tick(p1, 64)
	check(p1._trick_run.chain == 0 and main.save.bike_tricks.best_chain == 4, "idle time expires only the active chain")
	await air(p1, 5)
	land(p1, 14.0)
	check(not p1._trick_run.active(), "a hard impact breaks the chain")
	await air(p1, 2)
	land(p1)
	check(not p1._trick_run.active(), "last-frame taps do not count")
	await air(p1, 5)
	p1.speed = 0.0
	tick(p1)
	p1.speed = 8.0
	tick(p1, 6)
	land(p1)
	check(not p1._trick_run.active(), "resuming speed cannot revive a spoiled trick")
	await air(p1, 6)
	p1.parked = true
	tick(p1)
	p1.parked = false
	land(p1)
	check(not p1._trick_run.active(), "parking cancels an unlanded move")
	p1.mode = "bmx"
	p1.visual.set_meta("first_person_active", true)
	p1.cam_xf = Transform3D(Basis.IDENTITY, Vector3.UP * 1.6)
	wheelie(p1, 45)
	check(p1._trick_run.chain == 1 and main.save.bike_tricks.best_wheelie_tenths == 56, "a shorter BMX hold preserves the best")
	check(p1.get_node("TrickCue").position.z < -5.0, "first-person feedback is ahead of the rider")

	p2.mode = "ebike"
	guest.mode = "cargo_bike"
	Input.action_press("p2_trick")
	Input.action_press("p3_trick")
	for i in 60:
		tick(p2)
		tick(guest)
	Input.action_release("p2_trick")
	tick(p2, 5)
	tick(guest, 20)
	Input.action_release("p3_trick")
	tick(guest, 5)
	check(member.dirty and member.save.bike_tricks.best_wheelie_tenths == 30, "the second rider updates only their slotted profile")
	check(visitor.save.is_empty() and not visitor.dirty and visitor.bike_tricks.best_wheelie_tenths == 40, "a guest keeps session records without acquiring a save")
	check(p1._trick_run.chain == 1 and main.save.bucks == 21 and main.save.bike_tricks.best_wheelie_tenths == 56, "simultaneous riders leave host records and money alone")
	main.coop._save_member(member)
	SAVE_FILE.write(main.SAVE, main.save)
	var loaded = SAVE_FILE.read("user://slot_9002.json")
	check(not member.dirty and loaded.bike_tricks.best_wheelie_tenths == 30 and loaded.bucks == 42, "co-op records survive a slot round trip")
	main.save = SAVE_FILE.read(main.SAVE)
	check(main.save.bike_tricks.best_chain == 4 and main.save.bike_tricks.best_wheelie_tenths == 56, "host records survive a slot round trip")
	var touch: Node = load("res://ui/touch_controls.gd").new()
	root.add_child(touch)
	p1.mode = "longboard"
	check(touch._shown(touch.button("trick")), "a fresh Free Play slot can do tricks on a touch screen")
	wheelie(p1, 110)
	check(main.save.bike_tricks.best_manual_tenths == 55 and main.save.bike_tricks.best_wheelie_tenths == 56, "board manuals have a separate record")
	check(p1.get_node("TrickCue").text.contains("Manual"), "the board names its own trick")
	p1.stop_trick()
	p1.mode = "skates"
	await air(p1, 8)
	land(p1)
	check(p1._trick_run.chain == 1, "a midair twirl links on landing")
	p1.stop_trick()
	p1.mode = "scooter"
	wheelie(p1, 43)
	check(p1._trick_run.chain == 1, "scooter wheelies count")
	touch.free()
	var journal: Node = load("res://ui/journal.gd").new()
	journal._activities = VBoxContainer.new()
	journal.add_child(journal._activities)
	journal._trick_card(main.save.bike_tricks)
	var entry: Node = journal._activities.get_node("TrickRecords/Row/Entry")
	check(entry.get_node("Stamp").text == "Best chain ×4   ·   Wheelie 5.6 s   ·   Manual 5.5 s" and entry.get_child(1).text.contains("chain of 5"), "the Journal shows saved records and the next challenge")
	journal.free()
	p1.mode = "bike"
	p1.stop_trick()
	p1.set_multiplayer_authority(4)
	wheelie(p1, 130)
	check(not p1._trick_run.active() and main.save.bike_tricks.best_wheelie_tenths == 56, "a replica cannot change the local rider's record")
	await create_timer(1.4).timeout
	check(not p1.has_node("TrickCue") and not p2.has_node("TrickCue") and not guest.has_node("TrickCue"), "all temporary cues clean up")
	var feel = load("res://player/feel_prefs.gd")
	feel.set_reduce_motion(true)
	wheelie(p2, 40)
	var calm: Label3D = p2.get_node("TrickCue")
	var start := calm.position
	await create_timer(0.2).timeout
	check(calm.position == start and calm.get_child_count() == 0, "Reduce motion keeps a stationary cue and skips glints")
	for i in [2, 3]: main.coop._drop_actions(i)
	main.coop.free()
	main.free()
	print("BIKE_TRICKS COMPLETE failures=", failures)
	quit(int(failures > 0))
