# Load after native autoloads are registered; isolate guidance from world boot.
extends "res://content/content.gd"
func _ready(): pass
func st() -> Dictionary: return main.save
func quest_reachable(_q: Dictionary) -> bool: return true
func _name(id: String) -> String: return id
