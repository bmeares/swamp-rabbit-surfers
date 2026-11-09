extends RefCounted
# Authority-only swept bumper contacts. Each pair must separate before another
# hit, and stationary rubbing, allies and protected returns never score.
const RADIUS:=1.65
const REACH:=RADIUS*2.0
const HEIGHT:=REACH
const MIN_CLOSING:=3.0
const PAIR_WAIT:=.85
const CREDIT_WINDOW:=4.0
var game_ref: WeakRef
var samples: Dictionary={}
var touching: Dictionary={}
var cooldown: Dictionary={}
func _init(owner: RefCounted):game_ref=weakref(owner)
func reset(id: String=""):
 if id=="":samples.clear();touching.clear();cooldown.clear();return
 samples.erase(id)
 for key: String in touching.keys():
  if id in key.split("|"):touching.erase(key);cooldown.erase(key)
func _sample(id: String,rider: Node3D,now: float,dt: float) -> Dictionary:
 var at:=rider.global_position
 var current: Dictionary=samples.get(id,{"at":at,"moved":now-dt,"velocity":Vector3.ZERO})
 var old: Vector3=current.at;var velocity: Vector3=Vector3.ZERO
 if rider.is_multiplayer_authority():velocity=rider.velocity
 elif at.distance_squared_to(old)>.000001:
  velocity=(at-old)/maxf(.016,now-float(current.moved));current.moved=now
 elif now-float(current.moved)<.18:velocity=current.velocity
 if not velocity.is_finite():velocity=Vector3.ZERO
 velocity=velocity.limit_length(38.0)
 var teleport:=not at.is_finite() or old.distance_to(at)>7.0
 if teleport:old=at;velocity=Vector3.ZERO
 current.at=at;current.velocity=velocity;samples[id]=current
 return {"at":at,"old":old,"velocity":velocity,"teleport":teleport}
func tick(dt: float,riders: Dictionary):
 var game: RefCounted=game_ref.get_ref()
 if not is_instance_valid(game):return
 var party: Node=game.party
 if not party._authority():return
 var now:=float(party.state.get("elapsed",0));var ids: Array=party.state.roster.keys();ids.sort()
 var step: Dictionary={}
 for id: String in ids:
  var actor: Node3D=riders.get(id)
  if is_instance_valid(actor):step[id]=_sample(id,actor,now,maxf(dt,.001))
 for a in ids.size():
  for b in range(a+1,ids.size()):
   var left: String=ids[a];var right: String=ids[b]
   if not step.has(left) or not step.has(right):continue
   var pair:=left+"|"+right;var aa: Dictionary=step[left];var bb: Dictionary=step[right]
   var delta: Vector3=bb.at-aa.at
   var scaled:=Vector3(delta.x/REACH,delta.y/HEIGHT,delta.z/REACH)
   if scaled.length()>1.75:touching.erase(pair)
   if game._teammate(left,right) or aa.teleport or bb.teleport or touching.has(pair) or now<float(cooldown.get(pair,0)):continue
   if float(party.state.roster[left].get("shield",0))>0 or float(party.state.roster[right].get("shield",0))>0:continue
   var from: Vector3=bb.old-aa.old;from=Vector3(from.x/REACH,from.y/HEIGHT,from.z/REACH)
   var closest:=Geometry3D.get_closest_point_to_segment(Vector3.ZERO,from,scaled)
   if closest.length()>1.0:continue
   var actor: Node3D=riders[left];var rival: Node3D=riders[right]
   if actor.parked or rival.parked or actor.party_locked or rival.party_locked or party.state.roster[left].get("eliminated",false) or party.state.roster[right].get("eliminated",false):continue
   var a_air: bool=game.airborne(actor);var b_air: bool=game.airborne(rival)
   if not a_air and not b_air:continue
   var offset:=Vector2(delta.x,delta.z)
   var av: Vector3=aa.velocity;var bv: Vector3=bb.velocity
   # Swept crossings can finish on the other side; use the approach normal.
   var near: Vector3=(bb.old-aa.old).lerp(delta,.5)
   if Vector2(near.x,near.z).length_squared()>.01:offset=Vector2(near.x,near.z)
   if offset.length_squared()<.01:offset=Vector2(av.x-bv.x,av.z-bv.z)
   if offset.length_squared()<.01:offset=Vector2.RIGHT
   var normal:=offset.normalized()
   var a_push:=maxf(0,Vector2(av.x,av.z).dot(normal))
   var b_push:=maxf(0,-Vector2(bv.x,bv.z).dot(normal))
   if delta.y<-.4 and av.y< -3:a_push+=minf(8,-av.y*.4)
   if delta.y>.4 and bv.y< -3:b_push+=minf(8,-bv.y*.4)
   if a_push+b_push<MIN_CLOSING:continue
   touching[pair]=true;cooldown[pair]=now+PAIR_WAIT
   var tied:=absf(a_push-b_push)<=maxf(.8,(a_push+b_push)*.18)
   var attacker:=left if a_push>b_push else right
   var target:=right if attacker==left else left
   var strength:=clampf(5.0+(a_push+b_push)*.42,6,12)
   var push:=normal*strength if attacker==left else -normal*strength
   party._effect(target,"bounce_bump",Vector3.ZERO,push*(.75 if tied else 1.0),"3.0" if tied else "3.5")
   party._effect(attacker,"bounce_bump",Vector3.ZERO,-push*(.75 if tied else .45),"3.0" if tied else "2.2")
   var row: Dictionary=party.state.roster[target]
   row.shield=maxf(float(row.get("shield",0)),.38)
   row.bounce_last_hit="" if tied else attacker;row.bounce_last_hit_at=now
   row.bump_seq=int(row.get("bump_seq",0))+1;row.bump_at=now
   var scorer: Dictionary=party.state.roster[attacker]
   scorer.bump_seq=int(scorer.get("bump_seq",0))+1;scorer.bump_at=now
   if tied:
    scorer.shield=maxf(float(scorer.get("shield",0)),.38)
    scorer.bounce_last_hit="";scorer.bounce_last_hit_at=now
    row.bounce_notice={"text":"CLASH!","until":now+.8};scorer.bounce_notice={"text":"CLASH!","until":now+.8}
   else:game.award(attacker,1,"AIR BUMP")
   var state: Dictionary=party.state.arcade
   state.bump_seq=int(state.get("bump_seq",0))+1
   var contact: Vector3=(aa.at+bb.at)*.5+Vector3.UP*.8
   state.bump_at_world=[contact.x,contact.y,contact.z];state.bump_strength=clampf(strength/12,.25,1)
   state.bump_direction=[push.x,0.0,push.y];state.bump_team=int(scorer.get("team",0))
 for id: String in samples.keys():
  if not riders.has(id):reset(id)
 for key: String in cooldown.keys():
  if now-float(cooldown[key])>5:cooldown.erase(key);touching.erase(key)
