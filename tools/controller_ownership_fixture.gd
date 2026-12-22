extends RefCounted
class CoopProbe extends "res://coop/coop.gd":
	func _process(_dt): pass
	func _physics_process(_dt): pass
	func _refresh_join(): pass
	func _refresh_toast(): pass
	func _snapshot(): pass
	func _drop_in_ok() -> bool: return true
	func _slot_choices() -> Array: return [{"slot":0,"text":"Guest"},{"slot":2,"text":"Slot 2"}]
class PartyProbe extends "res://party/competition.gd":
	func _ready(): pass
	func _process(_dt): pass
	func _physics_process(_dt): pass
