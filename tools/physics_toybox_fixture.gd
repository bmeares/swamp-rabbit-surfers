extends RefCounted
class World extends "res://../tools/party_bots_fixture.gd".World:
 pass
class Human extends "res://../tools/party_bots_fixture.gd".Human:
 var simulate:=false
 func _physics_process(dt):
  if simulate and is_multiplayer_authority(): _toybox_drive(dt)
 func _follow_cam(_dt: float,_off:=Vector3.ZERO): pass
class Party extends Node3D:
 var state: Dictionary={"kind":"toybox_test","phase":"playing","elapsed":0.0,"round":12,"roster":{},"config":{},"circuit_paused":false}
 var main: Node3D
 var helper: Node
 var fun: Array=[]
 var _sync:=0.0
 var venue_scale:=1.0
 var host_sim:=true
 func venue_gravity() -> float: return venue_scale
 func _authority() -> bool: return host_sim and (not multiplayer.has_multiplayer_peer() or multiplayer.is_server())
 func participant_name(id: String) -> String: return "Player "+id
 func active() -> bool: return not state.is_empty()
 func _riders() -> Dictionary:
  var out: Dictionary={}
  for rider in main.players.get_children(): out[str(rider.name)]=rider
  return out
 func _id(rider: Node) -> String: return str(rider.name)
 func toybox() -> Node:
  if not is_instance_valid(helper):
   helper=load("res://party/physics_toybox.gd").new(); helper.name="PhysicsToybox"; helper.party=self; add_child(helper)
  return helper
 func record_fun(id: String,kind: String,amount:=1): fun.append([id,kind,amount])
 func _physics_process(dt):
  if _authority() and state.phase=="playing" and not state.circuit_paused and not get_tree().paused: state.elapsed+=dt
  toybox().tick(dt,_riders())
  _sync+=dt
  if _authority() and _sync>.05: _sync=0; publish()
 @rpc("authority","call_remote","reliable")
 func snapshot(value: Dictionary): state=value; toybox().receive_snapshot()
 func publish():
  if multiplayer.has_multiplayer_peer() and not multiplayer.get_peers().is_empty(): snapshot.rpc(state)
func floor_at(parent: Node3D):
 var floor_body:=StaticBody3D.new(); var collision:=CollisionShape3D.new(); var box:=BoxShape3D.new(); box.size=Vector3(100,1,100); collision.shape=box; floor_body.add_child(collision); floor_body.position.y=-.5; parent.add_child(floor_body)
