extends RefCounted
class Host extends Node3D:
 var player: Node3D
 var coop: Node
 var world_ready:=true
 var begin_pending:=false
 var travel_pending:=false
 var party_session:=false
 var save: Dictionary={"free_play":true}
 var SAVE:="user://slot_1.json"
 var msg:=""
 var menus=null
 var freecam=null
 var cutscenes=null
 var lifestyle=null
 var content=null
 var map=null
 var travel=null
 var menu=null
 var shop=null
 var env=null
 func me() -> Node3D:return player
 func free_play() -> bool:return true
 func ground(at: Vector2,_under:=false,_lift:=true,_near:=NAN) -> Vector3:return Vector3(at.x,0,at.y)
 func _apply_play(rider: Node):rider.allowed=["walk","bike","skates","jetpack","scooter"]
class Crew extends "res://coop/coop.gd":
 func _process(_dt):pass
 func _snapshot():pass
 func _refresh_join():pass
 func _end():pass
