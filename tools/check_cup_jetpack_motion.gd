extends "res://../tools/check_b81_party_ui.gd"
# Scripted item grants; actual bot input, the production Player assist hook,
# CharacterBody sweeps and unchanged host progress validation after staging.
var observations: Array=[]
func check(ok: bool,label: String,detail: Variant=""):
 checks+=1;failures+=int(not ok);print("CUP_JET_MOTION ","PASS " if ok else "FAIL ",label," "+str(detail) if not ok else "")
func stage_rider(game: RefCounted,actor: Node3D,station: float):
 var row: Dictionary=party.state.roster[str(actor.name)]
 game._sync_progress(row,station);row.last=[];row.race.tracked=true;row.race.pending=false;row.race.motion_credit=7.56;row.race.corner_credit=1
 actor.position=game.at_distance(station)+Vector3.UP*.32;var forward: Vector3=game.forward_at(station)
 actor.rotation=Vector3(0,atan2(-forward.x,-forward.z),0);actor.speed=16;actor.velocity=forward*16
func case(course: String,wall:=false):
 check(party.start_round("greenville_race",course,{"format":"practice","participants":[{"type":"human","id":"1"},{"type":"bot","vehicle":"bike","difficulty":"hard"},{"type":"bot","vehicle":"ebike","difficulty":"hard"}],"items":true}),"actual riders start "+course)
 freeze();party.state.phase="playing";party.state.circuit_paused=false;party._prepare();freeze();party.state.elapsed=20;party._clock=20
 var game: RefCounted=party._game_module();var bot: Node3D=party._bots.actors.values()[0];var id:=str(bot.name)
 var station:=maxf(70,float(game.sequences[0].start)+7) if not wall else 70.0
 stage_rider(game,bot,station)
 for other: Node3D in party._riders().values():
  if other==bot:continue
  stage_rider(game,other,station+(130 if str(other.name)=="1" else 90))
 var blocker: StaticBody3D
 if wall:
  blocker=StaticBody3D.new();blocker.collision_layer=16384;blocker.collision_mask=0
  var collision:=CollisionShape3D.new();collision.shape=BoxShape3D.new();collision.shape.size=Vector3(14,12,.5);blocker.add_child(collision);main.add_child(blocker)
  blocker.position=game.at_distance(station+18)+Vector3.UP*5;blocker.basis=Basis.looking_at(game.forward_at(station+18))
 await physics_frame;await physics_frame
 var row: Dictionary=party.state.roster[id];row.item="jetpack";row.ready=0;party.rider_action(bot,"use")
 check(float(row.race.get("jetpack_until",0))>party.state.elapsed,course+" owns a valid host-issued four-second item")
 var initial:=bot.position;var old:=initial;var maximum_step:=0.0;var maximum_speed:=0.0;var lost_track:=0;var first_free:=-1.0;var minimum_gap:=INF
 party.state.config.items=false
 var guide: Node=bot.get_node("PartyRaceJetpack")
 bot._jump_buf=.2
 for i in 300:
  bot._physics_process(1.0/60);party._physics_process(1.0/60)
  if i==0:check(bot._jump_buf==0,course+" ignition clears an already buffered jump on its first real input frame")
  maximum_step=maxf(maximum_step,bot.position.distance_to(old));old=bot.position;maximum_speed=maxf(maximum_speed,absf(bot.speed))
  if not row.race.tracked:lost_track+=1
  var projected: Dictionary=game._projection(bot.position,float(row.race.cursor),36)
  if not projected.is_empty():minimum_gap=minf(minimum_gap,game.width*.5-float(projected.gap))
  if first_free<0 and (float(row.race.jetpack_until)<=float(party.state.elapsed) or int(guide._cancelled)==int(row.race.jetpack_seq)):first_free=float(party.state.elapsed)-20
  if i%8==0:await physics_frame
 var gained:=float(row.race.progress)-station
 print("CUP_JET_SAMPLE ",course," wall=",wall," gained=",gained," max_step=",maximum_step," speed=",maximum_speed," lost=",lost_track," recovery=",row.race.recoveries," handoff=",first_free," margin=",minimum_gap)
 check(maximum_step<.75 and row.race.recoveries==0,course+" moves through actual bounded capsule sweeps without teleport/rescue")
 check(lost_track==0,course+" unchanged host validator accepts every real guided segment")
 check(first_free>0 and first_free<=4.15 and guide.controls(bot.party_stats,0,1,1.0/60).is_empty(),course+" ordinary owned input is restored within the announced duration")
 if wall:check(gained<22 and maximum_speed>15,course+" a physical cross-course wall stops guidance without a collision exception")
 else:check(gained>60 and maximum_speed>24 and minimum_gap>1,course+" guided thrust carries a real rider through the curved elevated road")
 observations.append({"course":course,"wall":wall,"gained":gained,"maximum_step":maximum_step,"maximum_speed":maximum_speed,"lost_track":lost_track,"recoveries":row.race.recoveries,"handoff":first_free,"minimum_margin":minimum_gap})
 party.stop_round();await frames(3)
 if blocker:blocker.free()
func run():
 for node in root.get_children():node.process_mode=Node.PROCESS_MODE_DISABLED
 fixture=load("res://../tools/party_bots_fixture.gd");await setup(1);party.name="Party"
 for course: String in ["unity","downtown","falls"]:await case(course)
 await case("unity",true)
 var out:=ProjectSettings.globalize_path("res://../build/b91/jetpack-motion.json")
 FileAccess.open(out,FileAccess.WRITE).store_string(JSON.stringify({"checks":checks,"failures":failures,"cases":observations},"\t"))
 await clear();print("CUP_JET_MOTION_RESULT ",checks," checks ",failures," failures");quit(int(failures>0))
