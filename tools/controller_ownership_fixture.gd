extends RefCounted
class CoopProbe extends "res://coop/coop.gd":
	func _process(_dt): pass
	func _physics_process(_dt): pass
	func _refresh_join(): pass
	func _refresh_toast(): pass
	func _snapshot(): pass
	func _drop_in_ok() -> bool: return true
	func _slot_choices() -> Array: return [{"slot":0,"text":"Guest"},{"slot":2,"text":"Slot 2"}]
class VoteProbe extends "res://party/competition.gd":
	var voter: Node
	func vote_course(rider: Node, _course: String) -> bool:
		voter = rider
		return true
	func _ready(): pass
	func _process(_dt): pass
	func _physics_process(_dt): pass
