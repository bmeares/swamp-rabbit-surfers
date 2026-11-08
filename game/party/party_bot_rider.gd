extends "res://player/player.gd"
# A Party opponent uses ordinary rider physics, with host-owned synthetic controls.
# Peers render snapshots; it has no input device, save profile, camera or Sync node.
var manager: Node
var controls: Dictionary={}
var _previous_controls: Dictionary={}
var decisions: Dictionary={"stuck":0.0,"last":Vector3.INF,"shot":0.0,"jump":0.0,"station":0.0}
var remote_position:=Vector3.ZERO
var remote_rotation:=Vector3.ZERO
var remote_ready:=false
var bonks:=0

func _init():
 super()  # creates the ordinary rider capsule before removing its Sync node
 var sync:=get_node_or_null("Sync")
 if sync: remove_child(sync); sync.free()
func _enter_tree(): set_multiplayer_authority(1)
func _world_node() -> Node:
 return manager.party.main.get_node_or_null("World") if is_instance_valid(manager) and manager.party.main else null
func _ready():
 if appearance.is_empty(): appearance=normalize({})
 _build_visual()
 knocked.connect(func(_side): bonks+=1)
 if is_multiplayer_authority(): add_to_group("collide_focus")
func _ip(action: String) -> bool: return float(controls.get(action,0.0))>0.5
func _ijp(action: String) -> bool: return _ip(action) and float(_previous_controls.get(action,0.0))<=0.5
func _ijr(action: String) -> bool: return not _ip(action) and float(_previous_controls.get(action,0.0))>.5
func _iax(neg: String,pos: String) -> float: return float(controls.get(pos,0.0))-float(controls.get(neg,0.0))
func _physics_process(dt):
 if not is_instance_valid(manager) or get_tree().paused: return
 if manager.party._authority():
  _previous_controls=controls.duplicate()
  manager.think(self,dt)
  _physics_process_body(dt)
 else:
  if not party_locked and not get_meta("party_physics_hold",false):
   _dive_t=maxf(0.0,_dive_t-dt)
   if _dive_floor_time>=0:_dive_floor_time+=dt
  if remote_ready:
   global_position=global_position.lerp(remote_position,1.0-exp(-16.0*dt))
   rotation.y=lerp_angle(rotation.y,remote_rotation.y,1.0-exp(-16.0*dt))
  _animate(dt); _post_visual(dt)
