extends SceneTree
# b93 round-flow probe: a real Party Games (cup) series with CPUs; each event is
# cut short after a few seconds of play, then the probe measures the wall time
# (physics frames at 60 Hz) from the final whistle to controls being live in the
# next event, plus results/countdown splits and the awards each results card shows.
#   tools/run_check.sh --fps --timeout=300 probe_b93_flow
var main: Node
var party: Node
func _initialize(): call_deferred("run")
func arg_seconds() -> float:
 for raw in OS.get_cmdline_user_args():
  if raw.begins_with("--play="):return float(raw.trim_prefix("--play="))
 return 6.0
func run():
 for node in root.get_children():node.process_mode=Node.PROCESS_MODE_DISABLED
 var sports=load("res://../tools/check_b80_sports.gd");var fx=load("res://../tools/party_bots_fixture.gd")
 main=sports.SportsWorld.new();main.name="Main";root.add_child(main);current_scene=main
 var floor:=StaticBody3D.new();var shape:=CollisionShape3D.new();var box:=BoxShape3D.new();box.size=Vector3(4000,.4,4000);shape.shape=box;floor.add_child(shape);floor.position=Vector3(-500,-.2,-400);main.add_child(floor)
 var human=fx.Human.new();human.name="1";main.players.add_child(human);human._build_visual()
 party=load("res://party/competition.gd").new();party.main=main;main.party=party;main.add_child(party)
 var crew: Array=[{"type":"human","id":"1"}]
 for i in 3:crew.append({"type":"bot","difficulty":"normal"})
 while crew.size()<6:crew.append({"type":"open"})
 if not party.start_round("soccer","unity",{"participants":crew,"format":"cup"}):print("FLOW93 start failed");quit(2);return
 var rows: Array=[];var frames:=0;var stage:=0
 while frames<60*240 and not party.state.get("cup_complete",false):
  await physics_frame;frames+=1;human._physics_process_body(1.0/60)
  if party.state.phase=="playing" and float(party.state.elapsed)>float(arg_seconds()):
   var kind: String=party.state.kind
   party.state.remaining=0.0
   var whistle:=frames;var awards: Array=[];var results_at:=-1;var countdown_at:=-1;var playing_at:=-1
   while frames<60*240:
    await physics_frame;frames+=1;human._physics_process_body(1.0/60)
    if results_at<0 and party.state.phase=="results":results_at=frames;awards=party.state.get("fun_awards",[]).duplicate(true)
    if party.state.get("cup_complete",false):break
    if countdown_at<0 and party.state.phase=="countdown":countdown_at=frames
    if party.state.phase=="playing" and countdown_at>0:playing_at=frames;break
   stage+=1
   rows.append({"stage":stage,"kind":kind,"whistle_to_results":snappedf((results_at-whistle)/60.0,.01),"results":snappedf((countdown_at-results_at)/60.0,.01) if countdown_at>0 else -1.0,"countdown":snappedf((playing_at-countdown_at)/60.0,.01) if playing_at>0 else -1.0,"dead_air":snappedf((playing_at-whistle)/60.0,.01) if playing_at>0 else -1.0,"awards":awards,"cup":party.state.get("cup",{}).get("totals",[])})
 print("FLOW93 ",JSON.stringify(rows))
 party.stop_round();main.free();await process_frame
 quit(0)
