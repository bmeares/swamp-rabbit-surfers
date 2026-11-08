extends RefCounted
# Host-scored riding skills. Rewards require genuine forward travel on the
# course; stationary steering, a rescue, and a teleport cannot charge them.
const COOLDOWN:=2.4

static func reset(race: Dictionary):
 race.skill={"draft":0.0,"corner":0.0,"corner_travel":0.0,"corner_exit":0.0,"air":false,"air_time":0.0,"air_travel":0.0,"fall":0.0,"air_height":0.0,"ready":0.0,"label":""}

static func _reward(game: RefCounted,id: String,kind: String,seconds: float,at: Vector3) -> bool:
 var row: Dictionary=game.party.state.roster[id];var skill: Dictionary=row.race.skill
 var now:=float(game.party.state.elapsed)
 if now<float(skill.ready) or float(row.get("slow",0))>0 or float(row.get("boost",0))>.25:return false
 skill.ready=now+COOLDOWN;row.boost=maxf(float(row.get("boost",0)),seconds)
 row.race["earned_boosts"]=int(row.race.get("earned_boosts",0))+1
 game._notice(id,kind);game._event(kind,id,at,.65)
 return true

static func tick(game: RefCounted,id: String,actor: Node3D,riders: Dictionary,dt: float,progress: Dictionary):
 if not game._playing():return
 var row: Dictionary=game.party.state.roster[id];var race: Dictionary=row.race
 if not race.has("skill"):reset(race)
 var skill: Dictionary=race.skill;var traveled:=maxf(0,float(progress.new)-float(progress.old))
 var forward: Vector3=game.forward_at(float(race.cursor));var planar:=Vector3(actor.velocity.x,0,actor.velocity.z)
 var speed:=planar.length();var alignment:=planar.normalized().dot(forward) if speed>.1 else 0.0
 var floor_y: float=game.surface_y(Vector2(actor.global_position.x,actor.global_position.z))
 var height:=actor.global_position.y-floor_y if is_finite(floor_y) else 100.0
 var genuine: bool=bool(race.tracked) and not bool(race.pending) and traveled<=game.MAX_TRACK_SPEED*dt+2.0 and float(row.get("finish",-1))<0
 skill.label=""
 if not genuine or alignment<.45 or height<-.3:
  var cooldown: float=skill.ready;reset(race);race.skill.ready=cooldown
  return
 # Slipstream is a line to hold and then use to pass, not a proximity bonus.
 var drafting:=false
 if speed>6.0 and height<1.5 and traveled>0:
  for other: String in game.party.state.roster:
   if other==id:continue
   var leader: Node3D=riders.get(other);var rival: Dictionary=game.party.state.roster[other]
   if not is_instance_valid(leader) or float(rival.get("finish",-1))>=0 or not bool(rival.get("race",{}).get("tracked",false)):continue
   var delta:=leader.global_position-actor.global_position;var ahead:=delta.dot(forward)
   var side:=delta.dot(forward.cross(Vector3.UP))
   var lead_velocity:=Vector3(leader.velocity.x,0,leader.velocity.z)
   if ahead>=4.0 and ahead<=18.0 and absf(side)<1.8 and absf(delta.y)<2.0 and lead_velocity.dot(forward)>5.0:
    drafting=true;break
 skill.draft=clampf(float(skill.draft)+dt*(1.0/1.15 if drafting else -2.2),0,1)
 if float(skill.draft)>.03:skill.label="DRAFT"
 if float(skill.draft)>=1 and _reward(game,id,"draft",.72,actor.global_position):skill.draft=0.0
 # A carve follows an actual bend in the road. Wiggling on a straight cannot
 # charge it, and reversing across the same corner never earns distance.
 var bend:=absf(forward.signed_angle_to(game.forward_at(float(race.cursor)+10),Vector3.UP))
 var carving:=height<.65 and speed>7.0 and alignment>.80 and traveled>0 and bend>.065
 if carving:
  skill.corner=clampf(float(skill.corner)+dt*.85,0,1);skill.corner_travel=float(skill.corner_travel)+traveled;skill.corner_exit=0.0
  if float(skill.corner)>.12:skill.label="CARVE"
 elif float(skill.corner)>0:
  skill.corner_exit=float(skill.corner_exit)+dt
  if float(skill.corner_exit)>.20:
   if float(skill.corner)>=.70 and float(skill.corner_travel)>8.0 and height<.65 and alignment>.85 and speed>6.0:
    _reward(game,id,"carve",.62,actor.global_position)
   skill.corner=0.0;skill.corner_travel=0.0;skill.corner_exit=0.0
 var airborne: bool=height>.55 or actor.velocity.y>1.5 or (bool(skill.air) and height>.20)
 if airborne:
  skill.air_time=float(skill.air_time)+dt;skill.air_travel=float(skill.air_travel)+traveled
  skill.fall=minf(float(skill.fall),actor.velocity.y);skill.air_height=maxf(float(skill.air_height),height)
 elif bool(skill.air):
  if float(skill.air_time)>.28 and float(skill.air_travel)>3.0 and float(skill.fall)<-2.0 and float(skill.air_height)<14.0 and alignment>.85 and speed>6.0:
   _reward(game,id,"landing",.52,actor.global_position)
  skill.air_time=0.0;skill.air_travel=0.0;skill.fall=0.0;skill.air_height=0.0
 skill.air=airborne
