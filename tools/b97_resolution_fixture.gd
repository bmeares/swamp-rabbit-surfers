extends RefCounted
class RenderEnvironment extends "res://world/env.gd":
	func _ready(): pass
	func _process(_dt): pass
class Host extends "res://../tools/b84_couch_fixture.gd".Main:
	var env: Node
	func local_riders() -> Array:return []
class Crew extends "res://coop/coop.gd":
	func _ready(): pass
	func _process(_dt): pass
	func _physics_process(_dt): pass
