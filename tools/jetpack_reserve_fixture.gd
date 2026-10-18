extends RefCounted
class Main extends "res://../tools/rabbit_powerups_fixture.gd".Main:
	var PLAYER: GDScript
	@rpc("authority", "call_local", "reliable")
	func note(text: String): msg = text
class Life extends "res://content/lifestyle.gd":
	func _ready():
		set_process(false)
		catalog = JSON.parse_string(FileAccess.get_file_as_string("res://data/lifestyle.json"))
		catalog.store.append_array(catalog.progression.items)
		catalog.progression.unlock_rules = [] # Purchases are the subject, not milestone rewards.
		progression = load("res://content/progression.gd").new()
		progression.life = self
		add_child(progression)
		progression.set_process(false)
		add_child(layer)
		add_child(singer)
		add_child(backing)
