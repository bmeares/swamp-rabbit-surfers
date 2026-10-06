# b35: compile the scripts STORY touches with the project's autoloads present (a -s check-only cannot see them).
extends SceneTree
func _initialize():
	var bad := 0
	for f in ["res://content/content.gd", "res://content/cutscenes.gd", "res://ui/cutscene_player.gd", "res://ui/journal.gd",
			"res://ui/mission_complete.gd", "res://content/lifestyle.gd", "res://content/world_missions.gd",
			"res://content/mission_briefing.gd", "res://content/story_concert.gd", "res://ui/conversation.gd", "res://content/story_director.gd",
			"res://content/actions.gd", "res://ui/ride_store.gd", "res://ui/collection_screen.gd", "res://events/lore.gd", "res://explore/race.gd",
			"res://explore/secrets.gd", "res://world/falls_tower_roof.gd", "res://world/world_builder.gd"]:
		var s = load(f)
		var ok: bool = s != null and s.can_instantiate()
		print(("OK   " if ok else "FAIL ") + f)
		if not ok: bad += 1
	quit(bad)
