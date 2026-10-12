extends RefCounted
# Harmless contact events shared by Party and Free Play. No save/progression state.
var clock:=0.0
var cooldowns: Dictionary={}
func contacts(riders: Dictionary, dt: float) -> Array:
 clock+=maxf(0,dt)
 var events: Array=[]
 var ids: Array=riders.keys()
 ids.sort()
 for a in ids.size():
  for b in range(a+1,ids.size()):
   var left: Node3D=riders[ids[a]]
   var right: Node3D=riders[ids[b]]
   if not is_instance_valid(left) or not is_instance_valid(right): continue
   var pair: String=str(ids[a])+"|"+str(ids[b])
   if float(cooldowns.get(pair,0))>clock: continue
   var offset: Vector3=right.global_position-left.global_position
   var planar:=Vector2(offset.x,offset.z)
   if planar.length()>1.6 or absf(offset.y)>2.6: continue
   var attacker: String=""
   var target: String=""
   var push:=Vector2.ZERO
   var stomp:=false
   for choice in 2:
    var rider: Node3D=left if choice==0 else right
    var victim: Node3D=right if choice==0 else left
    if rider.get("parked")==true or float(rider.get("knock_t") if rider.get("knock_t")!=null else 0)>0: continue
    var velocity: Vector3=rider.get("velocity") if rider.get("velocity") is Vector3 else Vector3.ZERO
    var towards:=Vector2(victim.global_position.x-rider.global_position.x,victim.global_position.z-rider.global_position.z)
    var movement:=Vector2(velocity.x,velocity.z)
    var drop: bool=rider.global_position.y>victim.global_position.y+.65 and velocity.y<-.8 and towards.length()<1.2
    var ram: bool=absf(rider.global_position.y-victim.global_position.y)<.8 and movement.length()>5.5 and movement.normalized().dot(towards.normalized())>.5
    if not drop and not ram: continue
    attacker=str(ids[a] if choice==0 else ids[b])
    target=str(ids[b] if choice==0 else ids[a])
    push=(towards.normalized() if towards.length()>.05 else Vector2.RIGHT)*(7.0 if drop else clampf(movement.length()*.7,5,11))
    stomp=drop
    break
   if attacker=="": continue
   cooldowns[pair]=clock+1.1
   events.append({"attacker":attacker,"target":target,"push":push,"stomp":stomp})
 # Disconnected rider pairs must not accumulate forever.
 for pair in cooldowns.keys():
  if clock-float(cooldowns[pair])>10: cooldowns.erase(pair)
 return events
static func flop(target: Node3D, push: Vector2, duration:=1.9):
 if not is_instance_valid(target): return
 var pose: Node=target.get_node_or_null("PartyBonkPose")
 if pose:
  pose.restart(push,duration)
  return
 var visual: Variant=target.get("visual")
 if not visual is Node3D or not is_instance_valid(visual): return
 pose=load("res://party/bonk_pose.gd").new()
 pose.name="PartyBonkPose"
 target.add_child(pose)
 pose.begin(visual,push,duration)
