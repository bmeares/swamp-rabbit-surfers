extends SceneTree
# b93 fun instrumentation: one full host CPU match on a flat collider, real party
# physics and bot brains. Prints one PROBE93 JSON line of design-bar metrics:
# meaningful events per minute per CPU, gaps between a rider's own events,
# out-of-play share, lead changes, final spread and how the round ended.
#   tools/run_check.sh --fps --timeout=400 probe_b93_fun -- --kind=soccer --count=6
#   --kind=soccer|platform_climb|manhunt  --count=2..6  --classic (manhunt hide/infection rules)  --seed=N
# The input-less host seat "1" is CPU-driven unless --idle; --jitter=M --seed=N vary the start.
const COUNTERS:={
 "soccer":["kick_hits","saves","tackles"],
 "platform_climb":["air_bumps","gold_landings","ringouts","stomps"],
 "manhunt":["pursuit_tags","pursuit_escapes","lanterns","tags_made"],
}
var main: Node
var party: Node
func _initialize(): call_deferred("run")
func arg(name: String,fallback: String) -> String:
 for raw in OS.get_cmdline_user_args():
  if raw.begins_with("--"+name+"="):return raw.split("=",true,1)[1]
  if raw=="--"+name:return "true"
 return fallback
func run():
 for node in root.get_children():node.process_mode=Node.PROCESS_MODE_DISABLED
 var kind:=arg("kind","soccer");var count:=int(arg("count","6"));seed(int(arg("seed","93")))
 var sports=load("res://../tools/check_b80_sports.gd");var fx=load("res://../tools/party_bots_fixture.gd")
 main=sports.SportsWorld.new();main.name="Main";root.add_child(main);current_scene=main
 var floor:=StaticBody3D.new();var shape:=CollisionShape3D.new();var box:=BoxShape3D.new();box.size=Vector3(4000,.4,4000);shape.shape=box;floor.add_child(shape);floor.position=Vector3(-500,-.2,-400);main.add_child(floor)
 # The host seat has no input device. By default it is driven by the same CPU
 # brain and rider physics as the bots (party_bot_rider.gd); --idle keeps it still.
 var idle:=arg("idle","")=="true"
 var human=fx.Human.new() if idle else load("res://party/party_bot_rider.gd").new()
 human.name="1"
 if not idle:human.set_meta("party_bot",true);human.set_meta("bot_card",{"difficulty":"normal"})
 main.players.add_child(human)
 if idle:human._build_visual()
 party=load("res://party/competition.gd").new();party.main=main;main.party=party;main.add_child(party)
 var crew: Array=[{"type":"human","id":"1"}]
 for i in count-1:crew.append({"type":"bot","difficulty":"normal"})
 while crew.size()<6:crew.append({"type":"open"})
 var course:="downtown" if kind=="manhunt" else "unity"
 if not party.start_round(kind,course,{"participants":crew,"practice":true}):print("PROBE93 start failed");quit(2);return
 if not idle:human.manager=party._bots
 var jitter:=float(arg("jitter","0"))
 if jitter>0:
  # Different --seed values give different matches: nudge every rider's start.
  party._prepare()
  for rider in party._riders().values():rider.global_position+=Vector3(randf_range(-jitter,jitter),0,randf_range(-jitter,jitter))
 if kind=="manhunt" and arg("classic","")=="true":
  # Online separate-screen rules; the couch default is the public pursuit.
  party.state.playground.pursuit_mode=false
  for id in party.state.roster:party.state.roster[id].searcher=id==str(party.state.roster.keys()[0])
 var fields: Array=COUNTERS.get(kind,[])
 var last: Dictionary={};var times: Dictionary={};var out_frames: Dictionary={};var seen: Dictionary={}
 var raw_leader:=-1;var equalizers:=0
 var leader:=-2;var lead_changes:=0;var last_change:=0.0;var frames:=0;var play_frames:=0
 var team_series: Array=[]
 while party.state.phase!="results" and frames<60*400:
  await physics_frame;frames+=1
  if idle:human._physics_process_body(1.0/60)
  if party.state.phase!="playing":continue
  play_frames+=1
  var now:=float(party.state.elapsed)
  for id: String in party.state.roster:
   if id=="1" and idle:continue
   var row: Dictionary=party.state.roster[id];var total:=0
   for key: String in fields:total+=int(row.get(key,0))
   if kind=="soccer":total+=int(row.get("goals",0))
   if total>int(last.get(id,0)):
    for i in total-int(last.get(id,0)):times.get_or_add(id,[]).append(now)
   last[id]=total
   var rider: Node3D=party._riders().get(id)
   var out:=false
   if is_instance_valid(rider):out=float(rider.get("knock_t"))>0 or bool(row.get("bounce_falling",false)) or float(row.get("shield",0))>1.0 and kind=="platform_climb"
   if kind=="manhunt" and party.state.has("playground"):out=out or float(party.state.playground.get("headstart",0))>0 and bool(row.get("searcher",false))
   if out:out_frames[id]=int(out_frames.get(id,0))+1
  var current:=_leader(kind)
  if current==-1 and raw_leader>=0 and float(_scores(kind).max())>0:equalizers+=1
  raw_leader=current
  if current!=leader and current!=-1:
   if leader>=0:lead_changes+=1;last_change=now
   leader=current
  if play_frames%60==0:team_series.append(_scores(kind))
  if arg("trace","")=="true" and play_frames%300==0 and kind=="soccer":
   var ball: RigidBody3D=party._game_module().soccer_body()
   var spots: Array=[]
   for id in party.state.roster:spots.append("%s(%.0f,%.0f)"%[id,party._riders()[id].global_position.x,party._riders()[id].global_position.z])
   print("TRACE93 t=",snappedf(now,.1)," ball=",ball.global_position.snappedf(.1) if ball else null," v=",ball.linear_velocity.snappedf(.1) if ball else null," reset=",party.state.team_game.reset," riders=",spots)
 var duration:=float(party.state.elapsed)
 var per_player: Dictionary={};var all_gaps: Array=[];var max_gap:=0.0;var rates: Array=[]
 for id: String in party.state.roster:
  if id=="1" and idle:continue
  var list: Array=times.get(id,[]);var gaps: Array=[];var previous:=0.0
  for t: float in list:gaps.append(t-previous);previous=t
  gaps.append(duration-previous)
  var biggest: float=gaps.max();max_gap=maxf(max_gap,biggest);all_gaps.append_array(gaps)
  var rate:=list.size()/maxf(duration/60.0,.01);rates.append(rate)
  var row: Dictionary=party.state.roster[id];var counts: Dictionary={}
  for key: String in fields+["goals","points","hits"]:counts[key]=row.get(key,0)
  per_player[id]={"events":list.size(),"per_min":snappedf(rate,.01),"max_gap":snappedf(biggest,.1),"out_share":snappedf(float(out_frames.get(id,0))/maxf(play_frames,1),.001),"counts":counts}
 all_gaps.sort()
 var result: Dictionary={"kind":kind,"count":count,"classic":arg("classic","")=="true","seconds":snappedf(duration,.1),"phase":party.state.phase,
  "events_per_min_per_cpu":snappedf(_mean(rates),.01),"min_cpu_rate":snappedf(rates.min() if not rates.is_empty() else 0.0,.01),
  "median_gap":snappedf(all_gaps[all_gaps.size()/2] if not all_gaps.is_empty() else 0.0,.1),"max_gap":snappedf(max_gap,.1),
  "out_share":snappedf(_mean(per_player.values().map(func(p):return p.out_share)),.001),
  "lead_changes":lead_changes,"equalizers":equalizers,"last_lead_change":snappedf(last_change,.1),"final":_scores(kind),"spread":_spread(kind),
  "extra":_extra(kind),"players":per_player}
 print("PROBE93 ",JSON.stringify(result))
 var out_dir:="res://../build/b93/round-flow/probe"
 DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(out_dir))
 var file:=FileAccess.open(out_dir+"/%s-%d%s-%s.json"%[kind,count,"-classic" if result.classic else "",arg("tag","run")],FileAccess.WRITE)
 if file:file.store_string(JSON.stringify(result,"  "))
 party.stop_round();main.free();await process_frame
 quit(0)
func _mean(values: Array) -> float:
 if values.is_empty():return 0.0
 var sum:=0.0
 for v in values:sum+=float(v)
 return sum/values.size()
func _scores(kind: String) -> Array:
 if kind in ["soccer","platform_climb"]:
  var module: RefCounted=party._game_module();return [module.team_score(0),module.team_score(1)]
 var out: Array=[]
 for id in party.state.roster:out.append(int(party.state.roster[id].points))
 return out
func _leader(kind: String) -> int:
 var scores:=_scores(kind)
 var best:=-1;var value:=-INF;var tied:=false
 for i in scores.size():
  if float(scores[i])>value:value=float(scores[i]);best=i;tied=false
  elif float(scores[i])==value:tied=true
 return -1 if tied else best
func _spread(kind: String) -> float:
 var scores:=_scores(kind)
 return float(scores.max())-float(scores.min())
func _extra(kind: String) -> Dictionary:
 if kind=="soccer":
  var game: Dictionary=party.state.get("team_game",{})
  return {"goals":game.get("scores",[]),"overtime":game.get("overtime",false),"tackles":game.get("tackle_seq",0),"recoveries":game.get("recoveries",0),"double":game.get("double_goals",0)}
 if kind=="platform_climb":
  var arcade: Dictionary=party.state.get("arcade",{})
  return {"bumps":arcade.get("bump_seq",0),"ringouts":arcade.get("ringout_seq",0),"landings":arcade.get("landing_seq",0),"stomps":arcade.get("stomp_seq",0)}
 var game: Dictionary=party.state.get("playground",{})
 return {"pursuit":game.get("pursuit_mode",false),"done":game.get("done",false),"remaining":party.state.get("remaining",0)}
