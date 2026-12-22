extends RefCounted
# Save fixtures for the reload phase (from check_b39_save.gd's write phase, without its two extra world builds):
# New Game through menus.start_new_game (slot file, difficulty, wardrobe look; its scene reload is a no-op in a check),
# then the live game state is put on the slot and written by main.save_time(), the game's own writer. The expectations go to
# user://smoke_save_expected.json and user://smoke_save_ready tells run_smoke.sh to start the fresh reload process.

const PLANS := [
	{"slot": 1, "level": 1, "bucks": 777, "owned": ["bike", "skateboard"], "time": {"hour": 9.25, "season": "spring", "day": 3},
	 "look": {"build": "female", "outfit": "cycling", "hair": "bob", "face": "oval", "skin_tone": 5, "hair_colour": 4}, "place": "story:mikes_pizza"},
	{"slot": 2, "level": 2, "bucks": 4321, "owned": ["bike"], "time": {"hour": 21.5, "season": "winter", "day": 11},
	 "look": {"build": "male", "outfit": "furman", "hair": "crop", "face": "angular", "skin_tone": 1, "hair_colour": 0}, "place": "story:mikes_pizza"},
]

func run(s) -> void:
	var host: Node = s.host
	var keep_save: Dictionary = host.save
	var keep_path: String = host.SAVE
	var p: Node = host.me()
	var keep_pos: Vector3 = p.global_position
	var expected := {}
	for plan in PLANS:
		var path := "user://slot_%d.json" % plan.slot
		if FileAccess.file_exists(path): DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
		host.menus.start_new_game(plan.slot, "story", plan.level, plan.look)
		var d = s.raw(path) if FileAccess.file_exists(path) else null
		var look: Dictionary = host.PLAYER.normalize(plan.look)
		s.check(d is Dictionary and int(d.get("difficulty", 0)) == plan.level and d.get("appearance", {}).get("outfit", "") == look.outfit and d.get("new_slot", false),
			"slot %d: New Game writes the slot with difficulty %s and the wardrobe look" % [plan.slot, DIFF_NAME(plan.level)])
		if not d is Dictionary: return
		# play on that slot: the save as main._ready loads it, the opening done (begin erases new_slot), then state changes
		host.SAVE = path
		host.save = d
		host.econ[1] = host.save
		host.save.erase("new_slot")
		s.check(load("res://content/difficulty.gd").level(host) == plan.level, "slot %d: the game reads the chosen difficulty" % plan.slot)
		host.save.bucks = plan.bucks
		for o in plan.owned:
			if o not in host.save.owned: host.save.owned.append(o)
		var at: Vector3 = host.content.place(plan.place) + Vector3(4 + plan.slot, 1, 2)
		p.global_position = at
		for i in 3: await s.physics_frame
		host.env.load_state(plan.time)
		host.save_time()
		var pos: Vector3 = p.global_position
		var file = s.raw(path)
		s.check(file is Dictionary and int(file.bucks) == plan.bucks and file.has("position") and file.has("time"), "slot %d: save_time writes bucks, position and the clock" % plan.slot)
		expected[str(plan.slot)] = {"bucks": plan.bucks, "owned": host.save.owned.duplicate(), "pos": [pos.x, pos.z], "time": host.env.state(), "level": plan.level, "look": look}
		# the title, a seat or a scene holds the clock for a while: that must not reach the file (until 2.66.1 it did)
		host.env.frozen = true
		host.save_time()
		s.check(not s.raw(path).time.frozen, "slot %d: a clock that only stands for a while is saved as running" % plan.slot)
		host.env.frozen = false
		host.env.stopped = true
		host.save_time()
		var kept = host.SAVE_FILE.read(path)
		s.check(kept.time.frozen and kept.time.stopped, "slot %d: a clock stopped in the pause menu stays stopped" % plan.slot)
		host.env.stopped = false
		host.save_time()
		var old: Dictionary = s.raw(path)
		old.time = {"hour": 9.0, "season": "fall", "day": 1, "frozen": true}
		s.write_json("user://old_clock.json", old)
		s.check(not host.SAVE_FILE.read("user://old_clock.json").time.frozen, "a clock an older version left standing runs again")
		DirAccess.remove_absolute(ProjectSettings.globalize_path("user://old_clock.json"))
		s.check(not FileAccess.file_exists(path + ".new"), "slot %d: nothing half-written is left behind" % plan.slot)
	s.write_json(s.EXPECT, expected)
	# back to the fixture save for the rest of the run
	host.SAVE = keep_path
	host.save = keep_save
	host.econ[1] = host.save
	p.global_position = keep_pos
	s.write_json("user://slots.json", {"active": 1, "legacy_migrated": true})
	var f := FileAccess.open(s.READY_MARK, FileAccess.WRITE)
	f.store_string("ready")
	f.close()
	s.check(FileAccess.file_exists(s.EXPECT), "expectations written for the fresh-process reload")

func DIFF_NAME(l: int) -> String:
	return ["Easy", "Medium", "Hard"][l]
