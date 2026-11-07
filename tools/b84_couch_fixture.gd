extends RefCounted
class Coop extends "res://coop/coop.gd":
	func _process(_dt): pass
	func _physics_process(_dt): pass
	func _refresh_join(): pass
	func _refresh_toast(): pass
	func _snapshot(): pass
	func _end(): pass
class Menus extends Node:
	var title_ui = null
	var pause_ui = null
	var pauses := 0
	func toggle_pause(): pauses += 1
class Main extends Node3D:
	var world_ready := false
	var begin_pending := false
	var party_session := true
	var SAVE := "user://slot_1.json"
	var save := {}
	var msg := ""
	var coop: Node
	var menus := Menus.new()
	var map = null
	var lifestyle = null
	var content = null
	var travel = null
	var menu = null
	var shop = null
	var _pause_escape_frame := -1
	func me(): return null
class Wardrobe extends Control:
	var pad_device := -1
