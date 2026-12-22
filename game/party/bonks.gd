extends RefCounted
const VEHICLES=preload("res://party/vehicle_rules.gd")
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
    # How fast they meet counts, not how fast they ride: side by side or close behind each other nobody falls.
    var other: Vector3=victim.get("velocity") if victim.get("velocity") is Vector3 else Vector3.ZERO
    var closing:=(movement-Vector2(other.x,other.z)).dot(towards.normalized())
    var ram: bool=absf(rider.global_position.y-victim.global_position.y)<.8 and closing>float(VEHICLES.profile(str(victim.get("mode"))).threshold) and movement.normalized().dot(towards.normalized())>.5
    if not drop and not ram: continue
    attacker=str(ids[a] if choice==0 else ids[b])
    target=str(ids[b] if choice==0 else ids[a])
    push=(towards.normalized() if towards.length()>.05 else Vector2.RIGHT)*(7.0 if drop else clampf(movement.length()*.7,5,11)*float(VEHICLES.profile(str(rider.get("mode"))).ram))
    stomp=drop
    break
   if attacker=="": continue
   cooldowns[pair]=clock+1.1
   events.append({"attacker":attacker,"target":target,"push":push,"stomp":stomp})
 # Disconnected rider pairs must not accumulate forever.
 for pair in cooldowns.keys():
  if clock-float(cooldowns[pair])>10: cooldowns.erase(pair)
 return events
static func apply(target: Node3D, push: Vector2):
 if not is_instance_valid(target): return
 var response: Dictionary=VEHICLES.contact(target,push)
 if response.topple: flop(target,push,float(response.duration))
 if not target.is_multiplayer_authority(): return
 if not response.topple:
  if target.has_method("contact_shove"): target.contact_shove(response.push)
  else: target.velocity+=Vector3(response.push.x,0,response.push.y)
  return
 target.knock_t=0.0
 target.knock(push)
 target._knock_vel=response.push
 target.velocity.y=3.0*minf(1.3,float(VEHICLES.profile(str(target.get("mode"))).push))
static func flop(target: Node3D, push: Vector2, duration:=-1.0):
 if not is_instance_valid(target): return
 if not VEHICLES.profile(str(target.get("mode"))).topple: return
 if duration<0: duration=float(VEHICLES.profile(str(target.get("mode"))).duration)
 var pose: Node=target.get_node_or_null("PartyBonkPose")
 if pose:
  pose.restart(push,duration)
  return
 var visual: Variant=target.get("visual")
 if not visual is Node3D or not is_instance_valid(visual): return
 if target.get("party_stats") is Dictionary and not target.party_stats.is_empty():
  preload("res://party/physical_ragdoll.gd").sync(target)
  pose=preload("res://party/physical_ragdoll.gd").find_pose(target)
  if pose and pose.has_method("activate"):pose.activate("bonk",push,duration)
  return
 pose=load("res://party/bonk_pose.gd").new()
 pose.name="PartyBonkPose"
 target.add_child(pose)
 pose.begin(visual,push,duration)
