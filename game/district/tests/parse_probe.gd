extends Node
# b36 DISTRICT: compile probe with autoloads (run: godot --headless --path game res://district/tests/parse_probe.tscn)
func _ready():
	var ok := true
	for p in ["res://district/district_kit.gd", "res://district/district_view.gd", "res://district/jobs/rules.gd", "res://district/jobs/finale.gd", "res://district/district.gd", "res://content/content.gd", "res://content/road_guidance.gd", "res://content/actions.gd", "res://content/world_missions.gd", "res://content/lifestyle.gd", "res://content/photo_requests.gd", "res://district/tests/render_b36_extra.gd", "res://district/tests/check_npc_dry.gd", "res://district/tests/check_b36_district.gd"]:
		var s = load(p)
		var good: bool = s != null and s.can_instantiate()
		ok = ok and good
		print("PROBE ", p, " -> ", good)
	print("PROBE_DONE ", ok)
	get_tree().quit(0 if ok else 1)
