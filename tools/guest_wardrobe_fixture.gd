extends RefCounted
class Rider extends Node3D:
	var appearance := {}
	var cam = null
class CoopProbe extends "res://coop/coop.gd":
	func _pending_device_connected(_device: int) -> bool:
		return true  # Fixture pads come from synthetic input events, including native screenshot runs.
	func _process(_dt): pass
	func _physics_process(_dt): pass
	func _refresh_join(): pass
	func _refresh_toast(): pass
	func _snapshot(): pass
	func _end(): pass
	func _spawn(member: Dictionary):
		var rider := Rider.new()
		rider.appearance = member.appearance.duplicate(true)
		add_child(rider)
		member.rider = rider
