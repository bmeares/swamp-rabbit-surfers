extends RefCounted
class Main extends "res://main.gd":
	func _ready(): pass
	func _process(_dt): pass
	func _physics_process(_dt): pass
	func ground(xz: Vector2, _under := false, _lift := true, _near_y := NAN) -> Vector3: return Vector3(xz.x, 0, xz.y)
	func competitive_party() -> Node:
		if not is_instance_valid(party): party=Party.new(); add_child(party)
		return party
	func save_time(): pass
	func leave_online() -> bool: return true
	func _restore_party_context(): pass
class Party extends Node:
	func stop_round(): pass
class Env extends Node3D:
	var frozen:=false
class Terrain extends RefCounted:
	func stream(_q): pass
class World extends Node3D:
	var pump_budget_ms:=2.0
	var terrain:=Terrain.new()
	var stream_focus:=Vector2.ZERO
	var ready_ring:=true
	func stream(_qs): pass
	func ring_progress(_q,_r,_immediate): return 1.0 if ready_ring else 0.0
	func update_colliders(_ps): pass
class Menu extends CanvasLayer:
	var _travel_cover:=Control.new()
	var title_ui=null
	var pause_ui=null
	func _ready(): add_child(_travel_cover); _travel_cover.hide()
	func show_title(): pass
	func travel_cover(on: bool):
		_travel_cover.visible=on
		await get_tree().process_frame
