extends RefCounted
# Minimal world and spatial stubs for the focused power-up regression.
class Main extends "res://../tools/party_bots_fixture.gd".World:
	var econ := {}
	var coop: Node
	var SAVE := "user://slot_1.json"
	var party_session := false
	func free_play() -> bool: return bool(save.get("free_play", false))
	@rpc("authority", "call_local", "reliable")
	func set_save(account: Dictionary, text: String):
		save = account
		msg = text
		FileAccess.open("user://rabbit_legs_save.json", FileAccess.WRITE).store_string(JSON.stringify(save))

class Secrets extends Node:
	var main: Node
	var commits := 0
	func commit(account: Dictionary, text: String):
		commits += 1
		main.set_save(account, text)
	func toast(_title, _effect, _detail): pass
	func can_collect(_rider): return true

class Content extends "res://content/content.gd":
	func _ready():
		set_physics_process(false)
		add_child(ui)
		for item in [talk, menu, log_panel, banner]:
			ui.add_child(item)
			item.hide()
	# This fixture tests quest progression without generating the city's spatial indexes or NPC labels.
	func quest_reachable(_q: Dictionary) -> bool: return true
	func refresh_npc_tags(): pass
