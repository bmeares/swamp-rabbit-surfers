# b36 SOCIAL: compile the scripts SOCIAL touches with the project's autoloads present.
extends SceneTree
func _initialize():
	var bad := 0
	for f in ["res://content/content.gd", "res://content/friends.gd", "res://content/photo_requests.gd", "res://content/hearts.gd",
			"res://ui/conversation.gd", "res://ui/journal.gd", "res://ui/photo_mode.gd", "res://ui/mission_complete.gd",
			"res://ui/postcards.gd", "res://ui/cutscene_player.gd", "res://content/cutscenes.gd", "res://content/lifestyle.gd"]:
		var s = load(f)
		var ok: bool = s != null and s.can_instantiate()
		print(("OK   " if ok else "FAIL ") + f)
		if not ok: bad += 1
	quit(bad)
