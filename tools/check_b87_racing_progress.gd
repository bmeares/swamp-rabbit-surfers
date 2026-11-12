extends SceneTree
const RACE=preload("res://party/greenville_racing.gd")
class Rider extends Node3D:
 var velocity:=Vector3.ZERO
 var speed:=0.0
 var decisions: Dictionary={}
class Owner extends Node:
 var main: Node3D
 var state: Dictionary={}
 var actors: Dictionary={}
 var effects: Array=[]
 var host:=true
 var preparing:=false
 var _clock:=0.0
 func _authority() -> bool:return host
 func preparing_round() -> bool:return preparing
 func _riders() -> Dictionary:return actors
 func _ground(xz: Vector2) -> Vector3:return Vector3(xz.x,1.2,xz.y)
 func _id(actor: Node) -> String:return str(actor.name)
 func _effect(id: String,kind: String,at: Vector3,push: Vector2,extra: String):
  effects.append({"id":id,"kind":kind,"at":at,"push":push,"extra":extra})
  if kind=="rescue":
   actors[id].position=at;actors[id].velocity=Vector3(push.x,0,push.y);actors[id].speed=push.length()
var owner: Owner
var game: RefCounted
var failures:=0
var checks:=0
func _initialize():call_deferred("run")
func check(value: bool,label: String):
 checks+=1;print("RACE87_PROGRESS ","PASS " if value else "FAIL ",label)
 if not value:failures+=1
func reset():
 if is_instance_valid(owner):owner.main.free()
 var main:=Node3D.new();root.add_child(main);owner=Owner.new();owner.main=main;main.add_child(owner)
 var center: Array=[];var gates: Array=[];var cumulative: Array=[];var total:=0.0
 for i in 160:
  var angle:=float(i)*TAU/160;center.append(Vector3(cos(angle)*20,0,sin(angle)*20))
 for i in range(0,160,8):gates.append(center[i])
 for i in center.size():cumulative.append(total);total+=(center[i] as Vector3).distance_to(center[(i+1)%center.size()])
 owner.state={"phase":"playing","round":1,"kind":"greenville_race","course":"unity","elapsed":0.0,"remaining":240.0,"circuit_paused":false,"config":{"items":true},"roster":{},"racing":{"schema":1,"rules":2,"course":"unity","name":"Fixture circuit","laps":2,"gates":gates,"track":{"schema":1,"course":"unity","center":center,"width":12.0,"cumulative":cumulative,"length":total},"finished_at":-1.0,"event_seq":0,"events":[]}}
 for i in 6:
  var actor:=Rider.new();actor.name=str(i+1);main.add_child(actor);actor.position=center[0];owner.actors[actor.name]=actor
  owner.state.roster[actor.name]={"finish":-1.0,"points":0,"ring":1,"item":"","ready":0.0,"boost":0.0,"shield":0.0,"slow":0.0,"eliminated":false}
 game=RACE.new(owner);game._ensure()
func step(id: String,at: Vector3,dt:=.025):
 var actor: Rider=owner.actors[id];actor.velocity=(at-actor.position)/dt;actor.speed=Vector2(actor.velocity.x,actor.velocity.z).length();actor.position=at
 owner._clock+=dt;owner.state.elapsed+=dt;game.tick(dt,owner.actors)
func drive(id: String,from: float,to: float,air:=0.0,lateral:=0.0):
 var distance:=from;var sign_value:=signf(to-from)
 while (to-distance)*sign_value>.001:
  distance=distance+sign_value*minf(.45,absf(to-distance))
  var point: Vector3=game.at_distance(distance);var forward: Vector3=game.forward_at(distance)
  point+=forward.cross(Vector3.UP)*lateral+Vector3.UP*air;step(id,point)
func run():
 for node in root.get_children():node.process_mode=Node.PROCESS_MODE_DISABLED
 reset()
 check(game.line==owner.state.racing.track.center and game.line.size()==160,"distance follows the exact published dense physical profile")
 check(game.guidance_target("1").is_empty(),"race has no hovering waypoint marker")
 check(game.features.filter(func(feature):return feature.kind=="boost").size()>=3 and game.features.filter(func(feature):return feature.kind in ["jump","kicker"]).size()>=2,"b93: boost pads and a launch kicker/springs are authored set pieces (rings need full-size roof gaps)")
 drive("1",0,game.length*2+.5)
 var row: Dictionary=owner.state.roster["1"]
 check(row.finish>=0 and absf(row.race.progress-game.length*2)<.01,"continuous movement completes exactly two laps without gate actions")
 check(row.race.lap_times.size()==2 and row.race.best_lap>0 and absf(row.race.lap_times[0]+row.race.lap_times[1]-row.finish)<.01,"two bounded lap times and best lap are authoritative")
 check(owner.state.remaining<=game.GRACE and owner.state.racing.events.filter(func(e):return e.kind=="lap").size()==1,"first finish starts grace and emits one first-lap cue")
 check(row.race.recoveries==0 and owner.effects.is_empty(),"a full race never teleports or injects a bounce")
 reset();var quarter: float=game.length*.25;var a: Vector3=game.at_distance(0);var b: Vector3=game.at_distance(quarter)
 for i in range(1,101):step("1",a.lerp(b,float(i)/100),a.distance_to(b)/100/18.0)
 row=owner.state.roster["1"]
 check(absf(row.race.progress-quarter)<.4 and row.race.tracked,"inside corner chords advance smoothly across several old waypoint sections")
 check(row.race.recoveries==0 and owner.effects.is_empty(),"cutting a corner never starts a recovery timer")
 drive("1",quarter,quarter+25,24.0)
 check(row.race.progress>quarter+24 and row.race.tracked,"a high three-hop apex keeps horizontal racing progress")
 drive("1",quarter+25,quarter+10,24.0)
 check(absf(row.race.progress-quarter-10)<.5 and row.race.wrongway>0,"reverse movement decreases progress honestly without relocating the rider")
 reset();drive("1",0,game.length+2)
 row=owner.state.roster["1"]
 for i in 4:drive("1",game.length+2,game.length-2);drive("1",game.length-2,game.length+2)
 check(row.finish<0 and row.race.lap_times.size()==1,"oscillating across the line cannot farm lap times or finish")
 reset();drive("1",0,20)
 row=owner.state.roster["1"];var earned: float=row.race.progress
 var skipped: Vector3=game.at_distance(90);step("1",skipped)
 check(row.race.progress==earned and not row.race.tracked and row.race.recoveries==0,"implausible movement earns no distance and causes no teleport")
 check(owner.actors["1"].position==skipped and owner.effects.is_empty(),"rejected scoring does not seize the player's controls or position")
 # b93 review A1: an untracked rider is left alone for AUTO_RECOVER (3 s), then
 # returned to the last accepted road position (it used to stay untracked for good).
 for i in 100:step("1",skipped)
 check(row.race.progress==earned and row.finish<0 and row.race.recoveries==0,"waiting near a skipped section cannot manufacture progress or a reset")
 for i in 30:step("1",skipped)
 check(row.race.progress==earned and row.finish<0 and row.race.recoveries==1 and owner.effects.back().kind=="rescue" and owner.effects.back().at.distance_to(game.at_distance(earned)+Vector3.UP*.45)<.3,"b93: after 3 s untracked the host returns the rider to the last accepted road position, with no progress")
 owner.actors["1"].velocity=game.forward_at(earned)*11;owner._clock+=3;game.action("1","interact")
 var effect: Dictionary=owner.effects.back()
 check(effect.kind=="rescue" and effect.at.distance_to(game.at_distance(earned)+Vector3.UP*.45)<.3,"manual Return uses the latest accepted road position instead of a past gate")
 check(absf(effect.push.length()-11)<.01 and row.race.progress==earned,"manual Return preserves safe forward momentum without awarding progress")
 var count:=owner.effects.size();game.action("1","interact")
 check(owner.effects.size()==count,"manual Return retains its cooldown")
 reset();drive("1",0,10);row=owner.state.roster["1"];earned=row.race.progress
 for i in 120:step("1",Vector3.ZERO)
 check(row.race.recoveries==0 and owner.effects.is_empty() and row.race.progress<game.length*.5,"a missed section or off-track wait never causes automatic rescue")
 owner._clock+=3;step("1",game.at_distance(earned)-Vector3.UP*20)
 check(row.race.recoveries==1 and owner.effects.back().push==Vector2.ZERO,"a genuine deep fall alone requests automatic safe recovery")
 reset();row=owner.state.roster["1"]
 for i in range(1,21):step("1",game.at_distance(float(i)*4),1.0/60)
 check(row.race.progress<25 and row.finish<0 and row.race.recoveries==0,"repeated short impossible-speed jumps cannot bypass the motion budget")
 reset();drive("1",0,20);drive("2",0,25);drive("1",20,35)
 row=owner.state.roster["1"]
 check(row.race.overtakes>=1 and row.race.overtakes<=2 and row.race.place==1,"genuine forward rank improvement records a bounded overtake")
 var station: Vector3=game.points[game.supplies[0]];row.item="";row.race.pickup_ready={};row.race.pickups=0;game._pickups("1",station)
 check(row.race.pickups==1 and row.item!="","supplies update the recap once")
 row.item="bubble";row.ready=0;game.action("1","use");game.action("1","use")
 check(row.race.items_used==1 and float(row.shield)>0 and row.item=="","one consumed item updates the bounded use recap once")
 var before: Dictionary=owner.state.duplicate(true);owner.preparing=true
 step("1",game.at_distance(38));game.action("1","interact")
 before.elapsed=owner.state.elapsed
 check(owner.state==before,"loading preparation rejects progress, actions, recap and sound events")
 owner.preparing=false;owner.state.circuit_paused=true;before=owner.state.duplicate(true)
 step("1",game.at_distance(39));game.action("1","interact");before.elapsed=owner.state.elapsed
 check(owner.state==before,"host pause freezes progress, actions and recap")
 owner.state.circuit_paused=false;owner.host=false;before=owner.state.duplicate(true)
 step("1",game.at_distance(40));game.action("1","interact");before.elapsed=owner.state.elapsed
 check(owner.state==before,"client snapshots remain read-only for progress, items and recovery")
 owner.main.free();await process_frame
 print("RACE87_PROGRESS_RESULT ",checks," checks ",failures," failures");quit(1 if failures else 0)
