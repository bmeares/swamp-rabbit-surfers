extends RefCounted
class World extends Node3D:
 var players:=Node3D.new()
 var party: Node
 var save: Dictionary={"free_play":true}
 var menus=null
 var content=null
 var lifestyle=null
 var cutscenes=null
 var world_missions=null
 var trial: Dictionary={}
 var ride: Dictionary={}
 var env=null
 var freecam=null
 var travel_pending:=false
 var map=null
 var travel=null
 var menu=null
 var shop=null
 var msg:=""
 func _ready(): players.name="Players"; add_child(players)
 func me() -> Node: return players.get_node_or_null("1")
 func local_riders() -> Array: return players.get_children()
 func ground(xz: Vector2,_under:=false,_lift:=true,_near_y:=NAN) -> Vector3: return Vector3(xz.x,0,xz.y)
 func recover_stuck(_rider=null) -> bool: return false
 func free_play() -> bool: return true
class Human extends "res://player/player.gd":
 func _ready():
  appearance=normalize({})
  set_physics_process(false)
 func _physics_process(_dt): pass
