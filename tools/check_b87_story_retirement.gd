extends SceneTree

class JournalHost extends Node:
	var ui := CanvasLayer.new()
	var save := {"minigames": {"selected": "mchan_cleanup", "completed": {"community_garden": true}}}
	func st(): return save

func _initialize(): call_deferred("run")

func run():
	var content = load("res://content/content.gd").new()
	var quests: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/content/quests.json"))
	content.data.quests = content._by_id(quests.quests)
	var checks := 0
	for index in 4:
		var save := {"quests": {}, "done": ["q_mike_pizza"], "owned": ["perk_trail_flask"], "bucks": 875,
			"minigames": {"selected": "mchan_cleanup", "completed": {"community_garden": true}}}
		for id in ["q_world_cleanville", "q_world_springer_cleanup"]:
			save.quests[id] = {"step": index, "n": 0.0, "cleanup_count": 2}
		content._repair_quests(save)
		content._repair_quests(save)
		for id in save.quests:
			assert(save.quests[id].step == index and not save.quests[id].has("cleanup_count"))
			assert(content.data.quests[id].steps[index].get("activity", "") != "cleanup")
			checks += 2
		assert(save.bucks == 875 and save.owned == ["perk_trail_flask"] and save.done == ["q_mike_pizza"])
		assert(save.minigames.selected == "" and save.minigames.completed.community_garden)
		checks += 2
	var activities: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/content/minigames.json"))
	assert(activities.activities.all(func(a): return a.id != "mchan_cleanup" and a.kind != "litter"))
	checks += 1
	var ex := JournalHost.new()
	var journal = load("res://interact/minigames.gd").new()
	journal.ex = ex
	root.add_child(journal)
	journal.set_process(false)
	assert(journal.state().selected == "" and journal.state().completed.community_garden)
	assert(not journal.by_id.has("mchan_cleanup"))
	checks += 2
	journal.free()
	ex.ui.free()
	ex.free()
	for node in [content.talk, content.menu, content.log_panel, content.banner, content.ui]: node.free()
	content.free()
	print("B87_STORY_RETIREMENT PASS: %d save/quest/catalog checks" % checks)
	quit()
