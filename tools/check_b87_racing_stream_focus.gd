extends "res://../tools/check_b81_party_ui.gd"
const LEASE=preload("res://party/race_track_lease.gd")
class StreamWorld extends Node3D:
 var stream_extra: Array=[]
 var terrain=null
 func ground_y(_at: Vector2,_under:=false,_lift:=true,_near:=NAN) -> float:return 0.0
var reports: Array=[]
func check(value: bool,label: String,detail: Variant=""):
 checks+=1;failures+=int(not value);print("RACE87_FOCUS ","PASS " if value else "FAIL ",label," "+str(detail) if not value else "")
func actor(focused: bool,bot: bool) -> CharacterBody3D:
 var rider:=CharacterBody3D.new();rider.collision_layer=5;rider.collision_mask=37;rider.set_meta("party_bot",bot);root.add_child(rider)
 if focused:rider.add_to_group("collide_focus")
 return rider
func group_lifecycle():
 var bot:=actor(true,true);var nonfocus_bot:=actor(false,true);var human:=actor(true,false);var nonfocus_human:=actor(false,false)
 var old:=LEASE.new();root.add_child(old)
 for rider in [bot,nonfocus_bot,human,nonfocus_human]:old.actor(rider)
 check(not bot.is_in_group("collide_focus") and not nonfocus_bot.is_in_group("collide_focus"),"only CPU riders release city-terrain focus")
 check(human.is_in_group("collide_focus") and not nonfocus_human.is_in_group("collide_focus"),"human membership stays untouched in both original states")
 old.actor(bot);old.actor(nonfocus_bot)
 check(bool(bot.get_meta(LEASE.ACTOR_KEY).focus) and not bool(nonfocus_bot.get_meta(LEASE.ACTOR_KEY).focus),"repeated prepare preserves exact original CPU group membership")
 var next:=LEASE.new();root.add_child(next);next.actor(bot);next.actor(nonfocus_bot);old.release_actor(bot);old.restore()
 check(not bot.is_in_group("collide_focus") and not nonfocus_bot.is_in_group("collide_focus"),"superseded owner cannot restore focus over a replacement race")
 next.release_actor(nonfocus_bot)
 check(not nonfocus_bot.is_in_group("collide_focus") and nonfocus_bot.collision_layer==5 and nonfocus_bot.collision_mask==37,"explicit release preserves originally absent focus plus arbitrary masks")
 next.restore()
 check(bot.is_in_group("collide_focus") and bot.collision_layer==5 and bot.collision_mask==37,"replacement cleanup restores original focused CPU membership and masks")
 check(human.is_in_group("collide_focus") and not nonfocus_human.is_in_group("collide_focus"),"cleanup never changes human city-streaming membership")
 var stop:=LEASE.new();root.add_child(stop);stop.actor(bot);stop.free()
 check(bot.is_in_group("collide_focus") and not bot.has_meta(LEASE.ACTOR_KEY),"stopping a live lease restores focus and removes ownership metadata")
 for rider in [bot,nonfocus_bot,human,nonfocus_human]:rider.free()
 old.free();next.free()
func room_focus(course: String):
 var world:=main.get_node("World")
 var crew: Array=[{"type":"human","id":"1"}]
 for i in 5:crew.append({"type":"bot","vehicle":"bike","difficulty":"hard"})
 check(party.start_round("greenville_race",course,{"format":"practice","participants":crew,"items":false}),course+" starts one human and five actual CPU riders")
 freeze();party.state.phase="playing";party.state.circuit_paused=false;party._prepare();freeze()
 var game: RefCounted=party._game_module();var human: Node3D=main.me();var bots: Array=party._bots.actors.values()
 check(bots.size()==5 and bots.all(func(cpu):return not cpu.is_in_group("collide_focus")) and human.is_in_group("collide_focus"),course+" one human and five CPUs retain exactly one participant streaming focus")
 check(bots.all(func(cpu):return cpu.collision_layer==16384 and cpu.collision_mask==16384),course+" offscreen CPUs retain complete track physics masks")
 human.position+=Vector3(20,0,20);human.velocity=Vector3.ZERO
 for i in bots.size():bots[i].velocity=Vector3(20+i,0,0)
 party._clock+=1;party._stream_until=0;party._sync_streaming()
 var human_at:=Vector2(human.position.x,human.position.z)
 check(world.stream_extra==[human_at],course+" stream_extra contains only the human view, never CPU positions or predictions",world.stream_extra)
 human.velocity=Vector3(12,0,0);party._clock+=1;party._sync_streaming()
 check(world.stream_extra==[human_at,human_at+Vector2(24,0)],course+" only the human motion prediction extends city streaming",world.stream_extra)
 human.velocity=Vector3.ZERO
 var frame:=0;var far_floor_frames:=0;var far_integrity:=true
 # move_and_slide uses the engine's physics delta: step from inside a physics frame
 # (outside one, bodies moved ~7x too far for the first 240 frames and fell off).
 await physics_frame
 while frame<15000 and party.state.phase=="playing":
  for cpu in bots:cpu._physics_process(1.0/60)
  party._physics_process(1.0/60);frame+=1
  for cpu in bots:
   if cpu.global_position.distance_to(human.global_position)>90 and cpu.is_on_floor():
    far_floor_frames+=1
    far_integrity=far_integrity and not cpu.is_in_group("collide_focus") and cpu.collision_mask==16384
  if frame%240==0:await physics_frame
 var rows: Array=[];var all_finish:=true;var no_rescue:=true
 for cpu in bots:
  var row: Dictionary=party.state.roster[str(cpu.name)];all_finish=all_finish and float(row.finish)>=0;no_rescue=no_rescue and int(row.race.recoveries)==0
  rows.append({"id":str(cpu.name),"finish":row.finish,"progress":row.race.progress,"recoveries":row.race.recoveries})
 check(far_floor_frames>100 and far_integrity,course+" far CPUs remain supported by permanent track without any city-focus membership",far_floor_frames)
 check(all_finish,course+" all five ordinary CPU riders physically finish two laps without city terrain/scenery",rows)
 check(no_rescue,course+" no CPU needs a fall rescue after focus removal",rows)
 reports.append({"course":course,"frames":frame,"far_supported_frames":far_floor_frames,"rows":rows,"stream_extra":world.stream_extra.duplicate()})
 party.stop_round();await frames(2)
 check(human.is_in_group("collide_focus") and world.stream_extra.is_empty(),course+" stop preserves human focus and restores original stream_extra")
func human_room():
 await setup(6)
 var world:=StreamWorld.new();world.name="World";main.add_child(world)
 var crew: Array=[]
 for rider in main.local_riders():rider.add_to_group("collide_focus");crew.append({"type":"human","id":party._id(rider)})
 check(party.start_round("greenville_race","unity",{"format":"practice","participants":crew}),"six human views start a real race")
 freeze();party._clock+=1;party._stream_until=0;party._sync_streaming()
 var humans: Array=main.local_riders()
 check(humans.size()==6 and humans.all(func(rider):return rider.is_in_group("collide_focus")),"all six human views retain their city-terrain focus")
 check(world.stream_extra.size()==6 and humans.all(func(rider):return Vector2(rider.global_position.x,rider.global_position.z) in world.stream_extra),"all six actual human positions remain streamed")
 party.stop_round();check(humans.all(func(rider):return rider.is_in_group("collide_focus")) and world.stream_extra.is_empty(),"six-human stop restores streaming list without removing any focus")
 await clear()
func run():
 for node in root.get_children():node.process_mode=Node.PROCESS_MODE_DISABLED
 group_lifecycle()
 fixture=load("res://../tools/party_bots_fixture.gd");await setup(1);main.me().add_to_group("collide_focus")
 var world:=StreamWorld.new();world.name="World";main.add_child(world)
 for course in ["unity","downtown","falls"]:await room_focus(course)
 await clear();await human_room()
 var out:="user://racing-stream-focus.json"
 for arg: String in OS.get_cmdline_user_args():
  if arg.begins_with("--out="):out=arg.trim_prefix("--out=")
 FileAccess.open(out,FileAccess.WRITE).store_string(JSON.stringify({"checks":checks,"failures":failures,"courses":reports},"\t"))
 print("RACE87_FOCUS_RESULT checks=",checks," failures=",failures);quit(int(failures>0))
