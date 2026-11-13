extends RefCounted
class Crew extends "res://coop/coop.gd":
 func _process(_dt):pass
 func _physics_process(_dt):pass
 func _snapshot():pass
 func _refresh_toast():pass
 func _end():pass
 func _slot_choices() -> Array:return [{"slot":0,"text":"Guest"}]
