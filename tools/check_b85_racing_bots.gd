extends "res://../tools/check_b81_party_ui.gd"
func run():
 for node in root.get_children():node.process_mode=Node.PROCESS_MODE_DISABLED
 fixture=load("res://../tools/party_bots_fixture.gd");await setup(1);party.name="Party"
 var choices: Array=["bike"]
 if "--all-vehicles" in OS.get_cmdline_user_args():choices=load("res://party/vehicle_rules.gd").RACE_CHOICES
 var mixed: bool="--mixed-room" in OS.get_cmdline_user_args()
 if mixed:choices=["mixed"]
 var courses: Array=["unity","downtown","falls"]
 for arg in OS.get_cmdline_user_args():
  if arg.begins_with("--course="):courses=[arg.trim_prefix("--course=")]
 for course in courses:
  for vehicle in choices:
   var crew: Array=[{"type":"human","id":"1"},{"type":"bot","vehicle":vehicle,"difficulty":"hard"}]
   if mixed:
    crew=[{"type":"human","id":"1"}]
    for ride in ["bike","ebike","cart","skates","bmx"]:crew.append({"type":"bot","vehicle":ride,"difficulty":"hard"})
   check(party.start_round("greenville_race",course,{"format":"practice","participants":crew,"items":true}),"actual CPU rider starts "+course+" "+vehicle)
   freeze();party.state.phase="playing";party.state.circuit_paused=false;party._prepare();freeze()
   var game: RefCounted=party._game_module();var bot: Node3D=party._bots.actors.values()[0];var id:=str(bot.name)
   # The human stays out of the CPU's racing line. No CPU pose/gates are authored by this fixture.
   main.me().position+=Vector3(20,0,20)
   var row: Dictionary=party.state.roster[id];var maximum_speed:=0.0;var frame:=0;var duration:=240.0
   while frame<roundi(duration*60) and (party.state.phase=="playing" if mixed else row.finish<0):
    for cpu in party._bots.actors.values():cpu._physics_process(1.0/60)
    party._physics_process(1.0/60)
    maximum_speed=maxf(maximum_speed,absf(bot.speed));frame+=1
    if frame%300==0 and "--trace" in OS.get_cmdline_user_args():print("CPU_TRACE t=",party.state.elapsed," ring=",row.ring," at=",bot.position," goal=",game.bot_goal(id,bot)," speed=",bot.speed," controls=",bot.controls," memory=",bot.decisions)
    if frame%240==0:await physics_frame
   check(row.finish>=0,"ordinary rider physics and CPU controls finish two laps "+course+" "+vehicle)
   check(row.race.recoveries<=4,"CPU stays competitive without repeated recovery "+course+" "+vehicle)
   print("RACING85_CPU course=",course," vehicle=",vehicle," time=",row.finish," gate=",row.ring," recoveries=",row.race.recoveries," vmax=",maximum_speed," at=",bot.position)
   if mixed:
    var finishers:=0
    for cpu in party._bots.actors.values():
     var score: Dictionary=party.state.roster[str(cpu.name)]
     if score.finish>=0:finishers+=1
     print("RACING85_ROOM ",course," ",cpu.get_meta("bot_card").vehicle," finish=",score.finish," gate=",score.ring," recoveries=",score.race.recoveries)
     check(score.race.progress>=game.length*1.65,"six-player CPU competition keeps every ride near the leaders "+course+" "+str(cpu.name))
    check(finishers>=4,"at least four of five CPU rides finish before the grace cutoff "+course)
   party.stop_round();await frames(2)
 await clear();print("RACING85_CPU_RESULT ",checks," checks ",failures," failures");quit(1 if failures else 0)
