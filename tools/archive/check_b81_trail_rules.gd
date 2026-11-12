extends SceneTree
# ARCHIVED b93: same; see check_b88_racing_recovery
var failures:=0
var checks:=0
var world: Node3D
var party: Node
var human: Node3D
var game: RefCounted
func _initialize(): call_deferred("run")
func check(ok: bool,label: String):
 checks+=1;print("TRAIL81_RULES ","PASS " if ok else "FAIL ",label)
 if not ok: failures+=1
func begin(count:=2):
 if not party.state.is_empty(): party.stop_round()
 var crew: Array=[{"type":"human","id":"1"}]
 for i in count-1:crew.append({"type":"bot","difficulty":"normal"})
 check(party.start_round("trail_sprint","unity",{"format":"practice","participants":crew}),str(count)+"-seat trail starts")
 party.set_physics_process(false);party._bots.set_physics_process(false)
 for bot in party._bots.actors.values():bot.set_physics_process(false)
 game=party._game_module();party._prepare();await physics_frame;await physics_frame
func play():party.state.phase="playing";party._prepare()
func row() -> Dictionary:return party.state.roster["1"]
func place(at: Vector3):human.position=at;row().last=[]
func tick(dt:=.016):party._clock+=dt;party.state.elapsed+=dt;game.tick(dt,party._riders())
func side(index: int) -> Vector3:return (game.points[mini(index+1,game.points.size()-1)]-game.points[maxi(index-1,0)]).normalized().cross(Vector3.UP).normalized()
func run():
 for node in root.get_children():node.process_mode=Node.PROCESS_MODE_DISABLED
 var fx=load("res://../tools/party_bots_fixture.gd")
 world=fx.World.new();world.name="Main";root.add_child(world);current_scene=world
 human=fx.Human.new();human.name="1";world.players.add_child(human)
 var floor_body:=StaticBody3D.new();var shape:=CollisionShape3D.new();var box:=BoxShape3D.new();box.size=Vector3(10000,1,10000);shape.shape=box;floor_body.position.y=-.5;floor_body.add_child(shape);world.add_child(floor_body)
 party=load("res://party/competition.gd").new();party.name="Party";party.main=world;world.party=party;world.add_child(party);party.set_physics_process(false)
 for count in [1,2,6]:
  await begin(count)
  check(game.distances.back()>2000 and game.distances.back()<2100,"authored city course doubles to more than2km")
  check(Vector2(game.points.back().x,game.points.back().z).distance_to(Vector2(-25.1,66.9))<.1,"finish lies inside actual Falls Park")
  check(game.points.all(func(at):return at.is_finite() and absf(at.y)<.2),"only actual grounded city route positions")
  check(party._world.find_children("*","StaticBody3D",true,false).is_empty(),"paint and signs never replace city collision")
  check(party.state.remaining==180,"trail receives the authored three-minute clock")
  var before: Dictionary=party.state.duplicate(true);game.tick(.5,party._riders());game.action("1","rescue")
  check(before==party.state,"countdown cannot accrue penalty or progress")
  play();tick(.25)
  check(party.state.roster.values().all(func(entry):return float(entry.trail_off_time)==0 and float(entry.trail_penalty)==0),"all six staggered starting rows receive a fair trail extension")
  party.state.circuit_paused=true;before=party.state.duplicate(true);game.tick(.5,party._riders());game.action("1","rescue")
  check(before==party.state,"pause freezes off-trail timers and input")
  party.state.circuit_paused=false
 await begin(2);play()
 place(game.points[0]);tick();check(int(row().ring)==1,"first timing line collects in physical order")
 var index: int=game.gates[1];var target: Vector3=game.points[index];var perpendicular:=side(index)
 place(target+perpendicular*6);var original_ring: int=row().ring;var progress: float=row().get("trail_progress",0)
 tick(1.0)
 check(float(row().trail_off_time)==1 and not row().trail_slow and float(row().trail_penalty)==0,"ordinary grass avoidance gets two seconds of grace")
 check(row().ring==original_ring and float(row().get("trail_progress",0))==progress,"grass cannot advance checkpoint or earned progress")
 tick(1.0)
 check(row().trail_slow and human.party_stats.speed<8,"persistent grass excursion physically slows rider")
 check("OFF TRAIL" in game.status("1") and "Return" in game.status("1"),"slowdown and return countdown are readable")
 place(game.points[index-2]);tick()
 check(float(row().trail_off_time)==0 and not row().trail_slow and float(row().trail_penalty)==0,"return within grace window clears slowdown without time penalty")
 check(human.party_stats.speed>=14,"legal trail pace restores immediately")
 # Crossing a gate through the grass does not earn it on either sweep or re-entry.
 human.position=target+perpendicular*7;row().last=[target.x-perpendicular.x*7,target.y,target.z-perpendicular.z*7];tick(.5)
 check(row().ring==original_ring,"off-trail swept crossing cannot collect a timing gate")
 var forward: Vector3=(game.points[index+1]-game.points[index]).normalized();place(target+forward*8);row().trail_on_last=false;tick()
 check(row().ring==original_ring,"re-entry past a gate cannot retroactively collect a grass shortcut")
 place(target);tick();check(int(row().ring)==original_ring+1,"physical return to skipped gate restores normal progress")
 # Normal jumping retains horizontal course validity.
 place(game.points[index+2]+Vector3.UP*1.4);tick(.5)
 check(float(row().trail_off_time)==0 and float(row().trail_penalty)==0,"legitimate trail hop never triggers grass rules")
 # Sustained excursion returns once to the last valid gate and records three seconds.
 place(game.points[index+2]+side(index+2)*8)
 for i in 4:tick(1.0)
 check(float(row().trail_penalty)==3 and int(row().trail_off_returns)==1,"four seconds off trail gives one transparent three-second penalty")
 check(human.position.distance_to(game.points[game.gates[int(row().ring)-1]]-Vector3.UP*.12)<.01,"return lands at last earned gate without skipping progress")
 var penalty: float=row().trail_penalty;tick(.1)
 check(float(row().trail_penalty)==penalty,"recovery grace cannot charge duplicate penalties")
 check("+3s penalty" in game.status("1"),"penalty remains visible after return")
 party._clock+=3;row().trail_off_time=2.5;party._action("1","interact")
 check(float(row().trail_penalty)==6,"real F action returns to trail and cannot avoid a committed penalty")
 var bot_id: String=party._bots.actors.keys()[0];var opponent: Dictionary=party.state.roster[bot_id]
 row().finish=100.0;opponent.finish=103.0;opponent.trail_penalty=0.0
 check(game.ahead(bot_id,"1") and not game.ahead("1",bot_id),"finish ranking adds penalty seconds instead of silently ignoring them")
 check(float(row().finish)==100,"raw finish timestamp stays valid for host finish grace")
 opponent.finish=106.0
 check(not game.ahead("1",bot_id) and not game.ahead(bot_id,"1"),"equal adjusted finish times share the place")
 check(game.team_score(party.team_of("1"))==game.team_score(party.team_of(bot_id)),"tied adjusted finishes produce tied team race points")
 opponent.finish=106.0+.00000001
 check(not game.ahead("1",bot_id) and not game.ahead(bot_id,"1"),"floating-point penalty addition cannot invent a sub-frame winner")
 row().finish=-1.0;opponent.finish=-1.0;party._clock+=3
 var earned_ring: int=row().ring;place(Vector3(NAN,0,0));tick()
 check(human.position.is_finite() and int(row().ring)==earned_ring,"nonfinite pose returns safely without free checkpoints")
 party._clock+=3;row().last=[human.position.x,human.position.y,human.position.z];human.position=game.points[game.gates[5]];tick()
 check(int(row().ring)==earned_ring and int(row().trail_off_returns)==4,"impossible teleport returns to earned progress with a visible penalty")
 party.stop_round();world.free();await process_frame
 print("TRAIL81_RULES_RESULT checks=",checks," failures=",failures);quit(failures)
