extends RefCounted
class Menu extends Node:
	var title_ui=null
	var pause_ui=null
class World extends Node3D:
	var players:=Node3D.new()
	var menus:=Menu.new()
	var save: Dictionary={}
	var freecam=null
	var map=null
	var content=null
	var cutscenes=null
	var lifestyle=null
	var travel=null
	var menu=null
	var shop=null
	var party=null
	var msg:=""
	func _ready():
		players.name="Players"
		add_child(players)
		add_child(menus)
	func me() -> Node:
		return players.get_node_or_null("1")
	func _on_left(id: int):
		var rider:=players.get_node_or_null(str(id))
		if rider: rider.free()
class Rider extends "res://player/player.gd":
	var pressed:=""
	func _ijp(action: String) -> bool: return action==pressed
	func _ready():
		super._ready()
		set_physics_process(false)
	func _physics_process(_dt): pass
	func _animate(_dt): pass
	func _post_visual(_dt): pass
