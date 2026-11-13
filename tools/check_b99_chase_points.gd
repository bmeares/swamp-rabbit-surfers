extends SceneTree
class Map extends RefCounted:
 var clear:=true
 func clear_between(_a: Vector3,_b: Vector3) -> bool:return clear
class Owner extends Node3D:
 var authoritative:=true
 var state: Dictionary={"phase":"playing","elapsed":10.0,"playground":{"headstart":0.0,"done":false,"solo":false},"roster":{}}
 func _authority() -> bool:return authoritative
 func _ground(at: Vector2) -> Vector3:return Vector3(at.x,0,at.y)
class Game extends RefCounted:
 const TAG_RADIUS:=1.7
 var party: Node
 var map:=Map.new()
 func downtown() -> RefCounted:return map
class Rider extends Node3D:
 var parked:=false
var checks:=0
var failures:=0
func _initialize():call_deferred("run")
func check(ok: bool,label: String):
 checks+=1;failures+=int(not ok);print("CHASE99 ","PASS " if ok else "FAIL ",label)
func run():
 for node in root.get_children():node.process_mode=Node.PROCESS_MODE_DISABLED
 var rules: Script=load("res://party/chase_proximity.gd")
 var owner:=Owner.new();root.add_child(owner)
 var game:=Game.new();game.party=owner
 var runner:=Rider.new();owner.add_child(runner)
 var hunter:=Rider.new();owner.add_child(hunter);hunter.position=Vector3(8,0,0)
 var other:=Rider.new();owner.add_child(other);other.position=Vector3(50,0,0)
 var riders: Dictionary={"r":runner,"h":hunter,"s":other}
 var row: Dictionary={"searcher":false,"immunity":0.0,"points":0}
 var hrow: Dictionary={"searcher":true,"immunity":0.0,"points":0,"dive_until":0.0}
 owner.state.roster={"r":row,"h":hrow,"s":{"searcher":false,"immunity":0.0,"points":0}}
 for n in 10:rules.tick(game,.2,riders)
 check(row.points==1 and row.proximity_points==1,"staying within 40 ft for two seconds earns +1 regardless of frame subdivisions")
 hunter.position.x=3
 rules.tick(game,1,riders)
 check(row.points==1 and row.proximity_time==1 and rules.status(row).contains("+2 in 1.0s"),"very close danger shows a live +2 countdown before awarding")
 rules.tick(game,1,riders)
 check(row.points==3 and row.proximity_points==3,"staying within 20 ft earns +2 every two seconds")
 check(owner.state.playground.proximity_seq==2 and owner.state.playground.proximity_award==2 and owner.state.playground.proximity_player=="r","host records a replicated per-player close-call award for feedback")
 rules.tick(game,1,riders);hunter.position.x=50;rules.tick(game,1,riders)
 check(row.points==3 and row.proximity_time==0 and row.proximity_rate==0,"leaving danger resets partial progress")
 hunter.position.x=3;game.map.clear=false;rules.tick(game,2,riders)
 check(row.points==3,"a searcher behind solid cover cannot award risk-free proximity points")
 game.map.clear=true;row.immunity=2;rules.tick(game,2,riders)
 check(row.points==3,"invulnerable runners cannot farm close-call points")
 row.immunity=0;hrow.immunity=1;rules.tick(game,2,riders)
 check(row.points==3,"an immune searcher is not an active scoring threat")
 hrow.immunity=0;owner.state.playground.headstart=1;rules.tick(game,2,riders)
 check(row.points==3,"the searcher's head start cannot award proximity points")
 owner.state.playground.headstart=0;hunter.position.x=1;rules.tick(game,2,riders)
 check(row.points==3 and row.proximity_time==0,"being in tag range never awards a close call")
 hunter.position.x=2;hrow.dive_until=11;rules.tick(game,2,riders)
 check(row.points==3,"an active dive's enlarged tag reach also blocks scoring")
 hrow.dive_until=0;hunter.position.x=3;runner.parked=true;rules.tick(game,2,riders)
 check(row.points==3,"parked riders cannot farm close-call points")
 runner.parked=false;rules.tick(game,2,riders,2)
 check(row.points==7 and owner.state.playground.proximity_award==4,"final pursuit heat doubles the very-close reward to +4")
 owner.authoritative=false;rules.tick(game,2,riders)
 check(row.points==7,"clients never author their own proximity score")
 owner.authoritative=true;owner.state.phase="countdown";rules.tick(game,2,riders)
 check(row.points==7,"countdown and results do not award points")
 owner.state.phase="playing";paused=true;rules.tick(game,2,riders);paused=false
 check(row.points==7,"paused games do not award points")
 owner.state.roster.s.searcher=true;other.position.x=4;rules.tick(game,2,riders)
 check(row.points==9,"multiple nearby searchers count once per runner")
 row.proximity_time=0;rules.tick(game,20,riders)
 check(row.points==11,"a long stall cannot mint a backlog of proximity rewards")
 row.searcher=true;rules.tick(game,2,riders)
 check(row.points==11 and row.proximity_time==0,"becoming a searcher immediately stops the runner's bonus")
 var elapsed_points: int=row.proximity_points
 check(elapsed_points==11 and rules.status(row).contains("Stay close"),"earned close-call total remains available for standings and awards")
 owner.free();await process_frame
 print("CHASE99 RESULT checks=",checks," failures=",failures)
 quit(0 if failures==0 else 1)
