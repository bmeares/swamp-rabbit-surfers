extends SceneTree
func _initialize(): call_deferred("run")
func run():
 for child in root.get_children(): child.set_process(false); child.set_physics_process(false)
 var fx=load("res://../tools/party_bots_fixture.gd")
 var main=fx.World.new(); main.name="Main"; root.add_child(main)
 var human=fx.Human.new(); human.name="1"; main.players.add_child(human)
 var party=load("res://party/competition.gd").new(); party.main=main; main.party=party; main.add_child(party); party.set_physics_process(false)
 var roster: Array=[{"type":"human","id":"1"}]
 for i in 5: roster.append({"type":"bot"})
 party.start_round("manhunt","unity",{"participants":roster}); party.state.phase="playing"; party._prepare()
 for bot in party._bots.actors.values(): bot.set_physics_process(false)
 var module=party._game_module(); var riders: Dictionary=party._riders()
 var old_start:=Time.get_ticks_usec(); var rebuilt:=0
 for i in 20:
  for id in riders:
   var visual: int=riders[id].visual.get_instance_id()
   # Exact old hot path: the same-value setter rebuilds all meshes and animation clips.
   riders[id].mode="walk"; module.prepare_rider(riders[id],party.state.roster[id])
   if riders[id].visual.get_instance_id()!=visual: rebuilt+=1
 var old_us: float=(Time.get_ticks_usec()-old_start)/120.0
 var new_start:=Time.get_ticks_usec(); var changed:=0
 for i in 20:
  for id in riders:
   var visual: int=riders[id].visual.get_instance_id()
   module.prepare_rider(riders[id],party.state.roster[id])
   if riders[id].visual.get_instance_id()!=visual: changed+=1
 var new_us: float=(Time.get_ticks_usec()-new_start)/120.0
 print("PLAYGROUND_PREPARE ",JSON.stringify({"actors":6,"calls":120,"old_us_per_rider":old_us,"new_us_per_rider":new_us,"old_visual_rebuilds":rebuilt,"new_visual_rebuilds":changed,"speedup":old_us/maxf(new_us,.001)}))
 party.stop_round(); main.free(); quit(0 if rebuilt==120 and changed==0 else 1)
