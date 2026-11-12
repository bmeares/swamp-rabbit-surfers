extends "res://../tools/check_b81_party_ui.gd"
# Checks engagement and complete fair role turns through ordinary CPU control
# on the authored downtown route graph. City collider review is separate.
func check(value: bool,label: String,detail: Variant=""):
 checks+=1;print("CHASE_CPU88 ","PASS " if value else "FAIL ",label," "+str(detail) if not value else "")
 if not value:failures+=1
func run():
 for node in root.get_children():node.process_mode=Node.PROCESS_MODE_DISABLED
 fixture=load("res://../tools/party_bots_fixture.gd");await setup(1)
 var crew: Array=[{"type":"human","id":"1"}]
 for n in 5:crew.append({"type":"bot","difficulty":"normal"})
 check(party.start_round("manhunt","downtown",{"format":"practice","participants":crew}),"six-player couch chase starts with five ordinary CPU riders")
 freeze();party.state.phase="playing";party._prepare();freeze()
 var game: RefCounted=party._game_module();var turns: Dictionary={};var finite:=true
 var travel: Dictionary={};var previous: Dictionary={}
 for id: String in party._bots.actors:travel[id]=0.0;previous[id]=party._bots.actors[id].position
 Engine.time_scale=8;Engine.physics_ticks_per_second=480;Engine.max_physics_steps_per_frame=24
 for frame in 14400:
  for bot in party._bots.actors.values():bot._physics_process(1.0/60)
  party._physics_process(1.0/60)
  if float(party.state.playground.headstart)<=0:
   var hunter: String=party.state.playground.pursuit.hunter;turns[hunter]=float(turns.get(hunter,0))+1.0/60
  for id: String in party._bots.actors:
   var bot: Node3D=party._bots.actors[id]
   finite=finite and bot.position.is_finite() and bot.velocity.is_finite()
   travel[id]+=bot.position.distance_to(previous[id]);previous[id]=bot.position
  if game.finished() or party.state.phase=="results":break
  await physics_frame
 freeze();Engine.time_scale=1;Engine.physics_ticks_per_second=60
 var tags_count:=0;var escapes:=0;var lanterns:=0;var points: Dictionary={}
 for id: String in party.state.roster:
  var row: Dictionary=party.state.roster[id];tags_count+=int(row.pursuit_tags);escapes+=int(row.pursuit_escapes);lanterns+=int(row.get("lanterns",0));points[id]=row.points
 print("CHASE_CPU88_SIM elapsed=",party.state.elapsed," turns=",turns," tags=",tags_count," refuges=",escapes," lanterns=",lanterns," travel=",travel," points=",points)
 var heat: float=game.pursuit().HEAT_SECONDS
 check(game.finished() and turns.size()==6 and turns.values().all(func(seconds):return seconds>heat-.2 and seconds<heat+.1),"all six riders receive equal full hunter turns before round ends")
 check(tags_count>=3 and escapes>=4,"route-following CPUs both catch rivals and reach scoring refuges",{"tags":tags_count,"escapes":escapes})
 check(lanterns>=8,"CPU runners also go after lanterns (b93), without abandoning refuges",{"lanterns":lanterns,"escapes":escapes})
 check(travel.values().all(func(distance):return distance>150) and finite,"every CPU keeps moving through the actual route graph with finite physics")
 check(party.state.roster.values().all(func(row):return not row.eliminated),"caught riders remain active for the entire match")
 await clear();print("CHASE_CPU88_RESULT checks=",checks," failures=",failures);quit(1 if failures else 0)
