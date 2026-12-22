extends SceneTree
class Host extends Node:
	var save := {"quests":{},"done":[],"story_completed":[],"owned":[],"tracked_world_mission":""}
	var content
	var world_missions
	var lifestyle = null
	func free_play() -> bool: return false
var assertions := 0
var failures := 0
func check(ok: bool, label: String):
	assertions += 1
	print("B27_GUIDANCE ","PASS " if ok else "FAIL ",label)
	if not ok: failures += 1
func _initialize(): call_deferred("run")
func run():
	var host := Host.new()
	var content = load("res://../tools/b27_content_probe.gd").new()
	var module = load("res://content/world_missions.gd").new()
	content.main = host
	module.main = host
	host.content = content
	host.world_missions = module
	var raw: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/content/quests.json"))
	content.data.quests = content._by_id(raw.quests)
	content.data.npcs = JSON.parse_string(FileAccess.get_file_as_string("res://data/content/npcs.json"))
	content.data.dialogue = JSON.parse_string(FileAccess.get_file_as_string("res://data/content/dialogue.json"))
	for n in content.data.npcs.npcs:
		var node := Node3D.new()
		node.position = Vector3(content.npcs.size(),0,0)
		content.npcs[n.id] = node
	var route := ["q_mike_pizza","q_ty_trail_connections","q_steve_concert","q_shannon_tour","q_mary_parade","q_tima_daycare"]
	check(content.STORY_CHAIN == route + ["q_knox_district"], "all seven chapters in order")
	for id in route:
		var q: Dictionary = content.data.quests[id]
		check(content.mission_text().begins_with(q.title), "next chapter is automatically offered: " + id)
		check(content.story_marks()[0].label == content.npc(q.giver).name, "next chapter contact gets marker: " + id)
		check(module._mission_id_for_help() == id, "Help follows next chapter: " + id)
		host.save.done.append(id)
		content.REEDY.begin(content,id,q.get("vehicle_reward",""))
		check(content.mission_text().begins_with("Visit Reedy Rides") and content.active_mission_summary().id=="reedy_rides","shop stop after "+id)
		content.REEDY.visited(content)
	var mike: Dictionary = content.data.quests.q_mike_pizza
	# b33: finished missions end (Bennett: "prevent player from starting it again"); was "Mike remains replayable".
	check(not content.quest_available(mike) and not content.quest_available(mike,false), "Mike's finished pizza run is not offered again")
	content.talk_npc = "main_st_mike"
	check(not content.choices(content.data.dialogue.main_st_mike.nodes.start).any(func(c): return c.next == "brief"), "Mike's dialogue no longer offers the finished job")
	content.talk_npc = ""
	# b35: Knox comes straight after Tina. b36 gating: community missions (gigs and World Missions) open after Mike's first
	# pizza shift (q_mike_pizza), whenever no story chapter is active.
	check(module._mission_id_for_help() == "q_knox_district" and content.mission_text().begins_with("Final chapter"), "the final chapter is next straight after Tina")
	var cleanville: Dictionary = content.data.quests.q_world_cleanville
	check(content.gigs_open() and not content.story_mission_active() and content.quest_available(cleanville), "between chapters (after Mike's shift) World Missions are open")
	host.save.quests["q_knox_district"] = {"step": 0, "n": 0.0}
	check(content.story_mission_active() and content.gig_locked(cleanville) and not content.quest_available(cleanville) and content.gig_lock_reason().begins_with("Come back when you're free"), "while a story chapter runs, World Missions wait (%s)" % content.gig_lock_reason())
	host.save.quests.erase("q_knox_district")
	var done_keep: Array = host.save.done.duplicate()
	host.save.done = []
	check(not content.gigs_open() and content.gig_locked(cleanville) and content.gig_lock_reason().contains("Main St Mike"), "before Mike's first shift World Missions wait (%s)" % content.gig_lock_reason())
	host.save.done = done_keep
	host.save.done = content.data.quests.q_knox_district.requires_all.duplicate()
	check(module._mission_id_for_help() == "q_knox_district" and content.mission_text().contains(content.data.quests.q_knox_district.title), "finale becomes next only after all required projects")
	host.save.done.append("q_knox_district")
	check(module._mission_id_for_help().begins_with("q_world_") and content.quest_available(content.data.quests.q_world_cleanville), "after the final chapter the gigs (World Missions too) open")
	for q in content.data.quests.values():
		if q.get("story", false) and q.id not in host.save.done: host.save.done.append(q.id)
	check(module._mission_id_for_help().is_empty() and content.story_marks().is_empty(), "completed story leaves no misleading replay marker")
	# After the finale, gigs surface at their contacts without a persistent objective.
	check(content.story_complete() and content.gigs_open() and content.mission_text().is_empty(), "optional gigs leave the riding HUD clear")
	for q in content.data.quests.values():
		if q.id not in host.save.done: host.save.done.append(q.id)
	check(content.story_complete() and content.active_mission_summary().is_empty() and content.mission_text().is_empty(), "no stale objective after all missions")
	print("B27_GUIDANCE COMPLETE assertions=",assertions," failures=",failures)
	for node in content.npcs.values(): node.free()
	for node in [content.talk,content.menu,content.log_panel,content.banner,content.ui]: node.free()
	module.free()
	content.free()
	host.free()
	quit(int(failures > 0))
