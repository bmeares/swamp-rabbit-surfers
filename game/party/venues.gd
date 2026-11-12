extends Node3D
# The actual city supplies each event's terrain, architecture and scenery.
var party: Node
static func select(kind: String,stage: int,course:="unity") -> Dictionary:
 var kinds: Script=load("res://party/game_kinds.gd")
 var name: String=str(kinds.of(kind).venue)
 var center:=Vector2.ZERO
 match kind:
  "soccer": center=load("res://party/team_games.gd").CENTER
  "shootout": center=load("res://party/ground_shootout.gd").CENTER
  "baseball": center=Vector2(-680,380)
  "manhunt": center=Vector2(170,-390)
  "platform_climb":
   var bounce: Script=load("res://party/bounce_arena.gd")
   center=bounce.start_xz(stage,course);name=bounce.title(course,stage)
  "greenville_race": center=load("res://party/greenville_racing.gd").start_xz(course)
  "duck_derby": center=load("res://party/duck_derby.gd").start_xz()
 return {"name":name,"theme":"greenville","at":[center.x,0,center.y]}
func build(): pass
