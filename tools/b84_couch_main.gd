extends "res://main.gd"
# Real menus and the real Main begin()/loading order over a small flat world; the city is not built.
class Clock extends Node3D:
 var day:=0
 var hour:=18.5
 var season:="fall"
 var frozen:=false
 var stopped:=false
 func state() -> Dictionary:return {"day":day,"hour":hour,"season":season,"frozen":frozen}
 func load_state(value: Dictionary):day=int(value.get("day",0));hour=float(value.get("hour",18.5));season=str(value.get("season","fall"));frozen=bool(value.get("frozen",false))
 func set_season(value: String):season=value
 func set_hour(value: float):hour=value
class MapProof extends Control:
 func warm():pass
class FlatWorld extends Node3D:
 const STREAM_BUDGET_MS:=2.0
 var pump_budget_ms:=2.0
 func ground_y(_at: Vector2,_under:=false,_lift:=true,_near:=NAN) -> float:return 0.0
 func ring_progress(_at: Vector2,_radius: float,_scenery: bool) -> float:return 1.0
class Crew extends Node:
 var host: Node
 var members: Array=[]
 func active() -> bool:return not members.is_empty()
 func effective_shared() -> bool:return true
 func host_device() -> int:return 3
 func riders() -> Array:return members.filter(func(member):return is_instance_valid(member.get("rider"))).map(func(member):return member.rider)
 func restore_pending():
  members=members.filter(func(member):return is_instance_valid(member.get("rider")))
  var pending: Array=get_tree().get_meta("coop_pending",[]);get_tree().remove_meta("coop_pending")
  for entry in pending:
   var actor=load("res://../tools/rider_fixture.gd").Human.new();actor.name="Local%d" % int(entry.index);actor.coop_index=int(entry.index);add_child(actor)
   members.append({"index":entry.index,"rider":actor,"device":int(entry.index),"appearance":actor.appearance})
func _ready():
 players.name="Players";add_child(players)
 add_child(spawner)
 menus=load("res://ui/menus.gd").new();menus.main=self;add_child(menus);menus.set_process(false)
 map=MapProof.new();map.hide();add_child(map)
 set_process(false);set_physics_process(false)
func _boot_wait():await get_tree().process_frame
func _start(_responsive:=false):
 if has_node("World"):return
 env=Clock.new();add_child(env);env.load_state(save.get("time",{}))
 var world:=FlatWorld.new();world.name="World";add_child(world)
 var rider=load("res://../tools/rider_fixture.gd").Human.new();rider.name="1";players.add_child(rider)
 world_ready=true
func local_coop() -> Node:
 if coop==null:
  coop=Crew.new();coop.host=self;add_child(coop)
 return coop
