extends SceneTree
func _initialize(): call_deferred("run")
func run():
	var host: Node = load("res://main.tscn").instantiate()
	root.add_child(host)
	await process_frame
	host._offline()
	await process_frame
	var content: Node = host.content
	content.zones_enabled = false
	content.set_physics_process(false)
	content.set_process(false)
	var p: Node = host.me()
	p.set_physics_process(false)
	host.save.bucks = 0
	host.save.quests = {}
	host.save.done = []
	host.save.story_completed = []
	host.econ[1] = host.save
	var arc := ["q_mike_pizza", "q_steve_concert", "q_shannon_tour", "q_tima_daycare", "q_mary_parade", "q_knox_district"]
	content.start_quest(arc.back())
	assert(host.save.quests.is_empty(), "Finale must be locked")
	var reward := 0
	for id in arc:
		content.start_quest(id)
		assert(host.save.quests.has(id), "Story quest unreachable: " + id)
		while host.save.quests.has(id):
			var sp: Dictionary = content.step(id)
			if sp.type == "deliver":
				if id == "q_mike_pizza" and int(host.save.quests[id].step) > 0: assert(host.save.quests[id].n == 1, "Batch delivery must not require a return pickup")
				p.position = content.place(sp.from)
				content._quest_tick(p, .016)
				assert(host.save.quests[id].n == 1.0)
				p.position = content.place(sp.to)
				content._quest_tick(p, .016)
				if id == "q_mike_pizza" and host.save.quests.has(id) and content.step(id).type == "deliver":
					var persisted = JSON.parse_string(FileAccess.get_file_as_string(host.SAVE))
					assert(persisted.quests[id].n == 1 and persisted.quests[id].cargo > 0, "Save must retain the carried pizza batch")
			elif sp.type == "talk_to": content.event("talk_to", sp.npc)
			elif sp.type == "service":
				p.position = content.place(sp.place)
				p.mode = sp.mode
				if id == "q_mary_parade": host.lifestyle.scenery_tick(); host.lifestyle.parade_tick(100.0)
				host.lifestyle.civic_use(id)
				var before: int = host.save.quests[id].step
				# A wrong answer must leave the task active.
				host.lifestyle.column.get_child(2 + ((int(sp.correct) + 1) % sp.choices.size())).pressed.emit()
				assert(host.save.quests[id].step == before)
				host.lifestyle.column.get_child(2 + int(sp.correct)).pressed.emit()
			else: content.advance(id) # Rhythm timing is checked independently.
		reward += int(content.data.quests[id].reward_bucks)
		assert(host.save.bucks == reward, "Reward ledger mismatch")
		assert(content.data.quests[id].vehicle_reward in host.save.owned, "Chapter vehicle award missing")
		assert(host.save.friendships.get(content.data.quests[id].giver, 0) == 1, "Friendship award must persist")
		print("CHAPTER PASS ", id)
	content.start_quest(arc[0])
	assert(host.save.quests.has(arc[0]) and arc[0] in host.save.story_completed)
	var life: Node = host.lifestyle
	life.set_process(false)
	var bike: Dictionary = life.catalog.store[0]
	host.save.owned.erase("bike")
	var before: int = host.save.bucks
	life.buy_item(bike)
	assert(host.save.bucks == before - bike.price and "bike" in p.allowed)
	life.buy_item(bike)
	assert(host.save.bucks == before - bike.price, "Owned vehicles cannot be charged twice")
	var sp: Dictionary = content.data.quests.q_mary_parade.steps[0]
	host.save.quests.q_mary_parade = {"step":0,"n":0.0}
	p.position = content.place(sp.place)
	p.mode = "walk"
	life.civic_use("q_mary_parade")
	assert(host.save.quests.q_mary_parade.step == 0, "Parade requires a bike")
	for mode in ["cargo_bike", "scooter"]:
		var item: Dictionary = {}
		for it in life.catalog.store:
			if str(it.value) == mode: item = it; break
		life.buy_item(item)
		assert(mode in p.allowed)
		p.mode = mode
		p._build_visual()
		assert(p.visual.get_child_count() > 0)
	var item: Dictionary = life.catalog.furniture[0]
	var furniture := {"item":item.id,"x":0.0,"z":0.0,"rotation":0.0}
	assert(life.placement_clear(furniture, []))
	assert(not life.placement_clear(furniture, [furniture]))
	furniture.x = 5.7
	assert(not life.placement_clear(furniture, []))
	host.save.quests.q_steve_concert = {"step":0,"n":0.0}
	life.start_story_concert("q_steve_concert")
	assert(absf(life.backing.stream.get_length() - 214.601) < .1)
	assert(life.active_beats.size() == 60)
	life.concert_time = float(life.active_beats[0])
	life.sing()
	life.sing()
	assert(life.hits.size() == 1, "A cue cannot score twice")
	life.column.find_children("*", "Button", true, false)[-1].pressed.emit()
	assert(not life.backing.playing and life.concert_time < 0)
	print("STORY_OVERHAUL PASS: six chapters, gates, delivery pickups, rewards, repeat shifts, store ownership, parade mode")
	quit()
