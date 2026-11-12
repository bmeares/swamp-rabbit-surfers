extends SceneTree
# ARCHIVED b93: drives legacy race/bumper/jetpack/ctf kinds, unreachable since the six-kind circuit (2.56); CPU play is covered by check_b81_soccer_cpu, check_b88_pursuit_cpu and the per-game b93 CPU checks.
var failures:=0
func _initialize(): call_deferred("run")
func check(ok: bool,text: String):
 print("PARTY_BOTS ","PASS " if ok else "FAIL ",text)
 if not ok: failures+=1
func run():
 for child in root.get_children(): child.set_process(false); child.set_physics_process(false)
 var fx=load("res://../tools/party_bots_fixture.gd")
 var main=fx.World.new(); main.name="Main"; root.add_child(main)
 var human=fx.Human.new(); human.name="1"; main.players.add_child(human)
 var party=load("res://party/competition.gd").new(); main.party=party; party.main=main; party.name="Party"; main.add_child(party); party.set_physics_process(false)
 var floor:=StaticBody3D.new(); var collision:=CollisionShape3D.new(); var box:=BoxShape3D.new(); box.size=Vector3(10000,1,10000); collision.shape=box; collision.position.y=-0.5; floor.add_child(collision); main.add_child(floor)
 check(party.start_round("race","downtown"),"solo race starts")
 check(party.state.roster.size()==1 and party._bots.actors.is_empty(),"solo defaults to one human and zero CPUs")
 party.stop_round()
 var filled: Array=[{"type":"human","id":"1"}]
 for i in 5: filled.append({"type":"bot"})
 check(party.start_round("race","downtown",{"participants":filled}),"explicit CPU race starts")
 check(party.state.roster.size()==6 and party._bots.actors.size()==5,"explicit fill creates five opponents")
 for bot in party._bots.actors.values(): bot.set_physics_process(false)
 var bot: Node=party._bots.actors.values()[0]
 check(bot.find_children("*","CollisionShape3D",true,false).size()>0,"bot retains real collision capsule")
 check(bot.is_multiplayer_authority() and bot.get_node_or_null("Sync")==null and bot.cam==null,"bots are host owned without cameras or per-player synchronizers")
 var bot_id: String=party._id(bot)
 party.state.phase="playing"; party._prepare()
 bot.global_position=Vector3(0,0.1,0); bot.rotation.y=0
 human.global_position=Vector3(20,0,20)
 party.rings=[Vector3(0,1.2,-5),Vector3(0,1.2,-20),Vector3(0,1.2,-40)]
 for i in 2: await physics_frame
 var start: Vector3=bot.global_position
 bot.set_physics_process(true)
 for i in 180:
  await physics_frame
  party._race_tick(bot_id,bot,party.state.roster[bot_id],1.0/60)
 bot.set_physics_process(false)
 check(bot.global_position.distance_to(start)>5 and party.state.roster[bot_id].ring>0,"race opponent drives real physics and advances ordered checkpoints")
 print("PARTY_BOTS PHYSICS position=",bot.global_position," rings=",party.state.roster[bot_id].ring," floor=",bot.is_on_floor()," controls=",bot.controls," locked=",bot.party_locked," speed=",bot.speed)
 bot.party_locked=true; var parked: Vector3=bot.global_position
 party.state.phase="countdown"; party._bots.think(bot,0.1)
 check(bot.controls.is_empty(),"countdown opponent has no synthetic input")
 party.stop_round()
 check(party._bots.actors.is_empty() and main.players.get_child_count()==1 and human.party_stats.is_empty(),"stop removes bots and restores human progression")
 var cards: Array=party.configure_participants([{"type":"human","id":"1"},{"type":"open"},{"type":"bot","difficulty":"hard","vehicle":"scooter"},{"type":"open"},{"type":"open"},{"type":"open"}])
 check(cards.size()==6 and cards[2].difficulty=="hard" and cards[2].vehicle=="scooter","roster keeps difficulty, ride and open seats")
 check(party.start_round("shootout","unity",{"participants":cards}),"configured shootout starts")
 for rider in party._bots.actors.values(): rider.set_physics_process(false)
 check(party.state.roster.size()==2,"open roster slots do not spawn opponents")
 bot=party._bots.actors.values()[0]; bot_id=party._id(bot)
 party.state.phase="playing"; party._prepare()
 var walk: float=human.party_stats.speed
 party.apply_effect("1","vehicle",Vector3.ZERO,Vector2.ZERO,"bike")
 check(human.party_stats.speed>walk*1.5 and human.mode=="bike","shootout mounted bike uses its real faster movement stats")
 party._prepare()
 check(human.party_stats.speed>walk*1.5,"prepare does not flatten vehicle speed back to walking")
 party.apply_effect("1","vehicle",Vector3.ZERO,Vector2.ZERO,"walk")
 check(human.party_stats.speed==walk and human.air_hops_max==1,"return to walking restores walking speed and hops")
 bot.global_position=Vector3(0,0,0); bot.rotation.y=0; human.global_position=Vector3(0,0,-8)
 bot.decisions.shot=0; bot.decisions.station=8
 party.state.roster["1"].shield=0
 for i in 30: party._bots.think(bot,0.1)
 check(not party.projectiles.is_empty() and party.projectiles[0].owner==bot_id,"shootout opponent aims and fires real projectiles")
 var moving_ticks:=0; var hops:=0
 for tick in 120:
  party._clock+=.1
  party._bots.think(bot,.1)
  if absf(float(bot.controls.get("move_forward",0)))+absf(float(bot.controls.get("move_back",0)))+absf(float(bot.controls.get("move_left",0)))+absf(float(bot.controls.get("move_right",0)))>.2: moving_ticks+=1
  if float(bot.controls.get("jump",0))>0: hops+=1
 check(moving_ticks>=70,"shootout opponent walks through most firing-distance ticks instead of parking")
 check(hops>=2 and hops<=5,"shootout opponent makes occasional combat hops")
 bot.global_position=Vector3(0,.1,0); bot.rotation.y=0; bot.velocity=Vector3.ZERO; bot.speed=0
 bot.decisions.stuck=0; bot.decisions.last=Vector3.INF; bot.decisions.combat_hop=.2
 var combat_start: Vector3=bot.global_position; var combat_distance:=0.0; var combat_height:=0.0
 bot.set_physics_process(true)
 for tick in 240:
  await physics_frame
  party._clock+=1.0/60
  combat_distance=maxf(combat_distance,Vector2(bot.global_position.x-combat_start.x,bot.global_position.z-combat_start.z).length())
  combat_height=maxf(combat_height,bot.global_position.y-combat_start.y)
 bot.set_physics_process(false)
 check(combat_distance>2.0 and combat_height>.5,"shootout CPU walks and jumps using ordinary rider physics")
 bot.global_position=Vector3(0,0,0); bot.rotation.y=0; bot.velocity=Vector3.ZERO; bot.speed=0
 # Pacing, recovery and world occlusion use the same live targeting helper.
 var counts: Dictionary={}
 for difficulty in ["easy","normal","hard"]:
  var card: Dictionary=bot.get_meta("bot_card").duplicate(true); card.difficulty=difficulty; bot.set_meta("bot_card",card)
  bot.decisions.erase("fire_round")
  var shots:=0
  for tick in 600:
   if party._bots._shot_ready(bot,human,1.0/60,8,28,true): shots+=1
   if tick==29: check(shots==0,difficulty+" first shot gives a reaction window")
  counts[difficulty]=shots
  check(shots<=7,difficulty+" shoots at most seven times in ten seconds (%d)"%shots)
 check(counts.easy<counts.hard,"difficulty changes cadence without rapid-fire spam")
 bot.decisions.shot=0; human.knock_t=1
 check(not party._bots._shot_ready(bot,human,.1,8,28,true),"CPU does not fire at ragdoll recovery")
 human.knock_t=0; party.state.roster["1"].shield=1
 check(not party._bots._shot_ready(bot,human,.1,8,28,true),"CPU respects respawn shield")
 party.state.roster["1"].shield=0
 var cover:=StaticBody3D.new(); var cover_shape:=CollisionShape3D.new(); var cover_box:=BoxShape3D.new()
 cover_box.size=Vector3(3,3,1); cover_shape.shape=cover_box; cover.add_child(cover_shape); main.add_child(cover); cover.position=Vector3(0,1,-4)
 await physics_frame; await physics_frame
 bot.decisions.shot=0
 check(not party._bots._shot_ready(bot,human,.1,8,28,true),"CPU cannot shoot through solid scenery")
 cover.free(); await physics_frame
 bot.decisions.shot=0
 check(party._bots._shot_ready(bot,human,.1,8,28,true),"CPU resumes fire when line of sight clears")
 var snapshot: Dictionary=party._bots.poses()
 check(snapshot.has(bot_id) and snapshot[bot_id].position==bot.global_position,"host exports real bot movement snapshots")
 party.stop_round(); party.start_round("bumper","falls",{"participants":cards}); party.state.phase="playing"; party._prepare()
 for rider in party._bots.actors.values(): rider.set_physics_process(false)
 bot=party._bots.actors.values()[0]
 bot.global_position=party.TOWER+Vector3(10,0,0); bot.rotation.y=0
 party._bots.think(bot,0.1)
 check(float(bot.controls.get("move_left",0))>0,"bumper opponent turns inward near the roof edge")
 party.state.roster[party._id(bot)].eliminated=true; party._bots.think(bot,0.1)
 check(bot.controls.is_empty(),"eliminated opponent stops driving")
 var second=fx.Human.new(); second.name="22"; main.players.add_child(second)
 var repaired: Array=party.configure_participants(cards)
 check(repaired.filter(func(card): return card.type=="human").size()==2,"connected human replaces a bot or open seat")
 party.stop_round(); second.free()
 var original_look: Dictionary=human.appearance.duplicate(true)
 var original_flight: bool=human.free_play
 for kind in ["jetpack_race","jetpack_battle","ctf","soccer"]:
  if kind=="jetpack_battle":
   human.cam=Camera3D.new(); human.add_child(human.cam); human.cam.rotation.x=0.6
  check(party.start_round(kind,"unity",{"participants":cards}),kind+" starts human and configured opponent")
  party.state.phase="playing"; party._prepare()
  for rider in party._bots.actors.values(): rider.set_physics_process(false)
  bot=party._bots.actors.values()[0]
  var module=party._game_module()
  if kind.begins_with("jetpack"):
   check(bot.mode=="jetpack" and human.mode=="jetpack" and bot.free_play and human.free_play,"flight mode grants temporary jetpack and fuel to both participants")
   var goal: Vector3=module.bot_goal(party._id(bot),bot)
   bot.global_position=Vector3(goal.x,1.2,goal.z+12); bot.rotation.y=0
   human.global_position=Vector3(goal.x+30,1.2,goal.z)
   party._bots.think(bot,0.1)
   check(float(bot.controls.get("jump",0))>0,"flight opponent climbs toward 3D goal")
   if kind=="jetpack_race":
    bot.set_physics_process(true)
    for i in 180:
     await physics_frame
     party.state.elapsed+=1.0/60; party._clock+=1.0/60
     module.tick(1.0/60,party._riders())
    bot.set_physics_process(false)
    check(bot.global_position.y>4 and party.state.roster[party._id(bot)].ring>0,"jetpack opponent flies ordinary physics through airborne ring")
   else:
    bot.global_position=Vector3(goal.x,12,goal.z); human.global_position=bot.global_position+Vector3(0,5,-8)
    party.projectiles.clear(); party.state.roster[party._id(bot)].ready=party._clock
    bot.decisions.shot=0
    party.state.roster["1"].shield=0
    for i in 30: party._bots.think(bot,0.1)
    check(not party.projectiles.is_empty() and party.projectiles[0].vel.y>0,"jetpack battle opponent fires vertically aimed real toy shots")
    party.state.roster["1"].ready=party._clock; party.projectiles.clear()
    module.action("1","use")
    check(not party.projectiles.is_empty() and party.projectiles[0].vel.normalized().is_equal_approx(-human.cam.global_basis.z),"human battle shot follows own camera aim under overview")
    check(human.get_node_or_null("PartyAim")!=null,"human flight battle exposes a visible aiming guide")
   bot.global_position.y=100; module.tick(0.1,party._riders())
   check(bot.global_position.y<60,"flight ceiling bounds runaway ascent")
  else:
   var goal: Vector3=module.bot_goal(party._id(bot),bot)
   party._bots.think(bot,0.1)
   check(bot.controls.has("move_forward") and goal.is_finite(),kind+" opponent pursues the team objective")
  party.stop_round()
  check(human.free_play==original_flight and human.appearance==original_look,kind+" restores human settings and appearance")
  check(human.get_node_or_null("PartyAim")==null,kind+" removes transient aiming guides")
 main.free()
 print("PARTY_BOTS DONE failures=",failures); quit(1 if failures else 0)
