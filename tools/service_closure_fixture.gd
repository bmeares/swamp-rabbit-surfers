extends RefCounted
class Bus extends "res://content/content.gd":
 var events: Node
 func _ready(): pass
 func _process(_dt): pass
 func _physics_process(_dt): pass
 func _bus_events() -> Node: return events
class Trolley extends "res://crowd/trolley.gd":
 var events: Node
 func _events() -> Node: return events
