extends Control
func _ready():
	var update := get_node("/root/GameUpdate")
	if update.running != "0.0.0":
		get_tree().change_scene_to_file.call_deferred("res://main.tscn")
		return
	var theme := Theme.new()
	theme.default_font_size = 22
	update.open_menu(theme,1.0)
	update.check_now()
