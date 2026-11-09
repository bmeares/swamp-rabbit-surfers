extends "res://../tools/check_b87_racing_hops.gd"
const HANDLING90=preload("res://party/racing_handling.gd")
const SOUND90=preload("res://party/racing_ride_sound.gd")
func check(value: bool,label: String,detail: Variant=""):
 checks+=1;print("CUP90_FEEDBACK ","PASS " if value else "FAIL ",label," "+str(detail) if not value else "")
 if not value:failures+=1
func run():
 for node in root.get_children():node.process_mode=Node.PROCESS_MODE_DISABLED
 fixture=load("res://../tools/party_bots_fixture.gd");await setup(1);party.name="Party"
 check(party.start_round("greenville_race","downtown",{"format":"practice","participants":[{"type":"human","id":"1"}]}),"ordinary human racing actor starts")
 freeze();party.state.phase="playing";party._prepare();freeze();FEEL.set_reduce_motion(false);await frames(2)
 var actor: Node3D=main.me();var game: RefCounted=party._game_module();var pose: Node=actor.get_node("PartyRacingHop");pose.set_process(false)
 var signs: Array=game._venue.find_children("*","Label3D",true,false).filter(func(label):return game.sequences.any(func(sector):return label.text==str(sector.name).to_upper()))
 check(signs.size()==3,"three actual linked-bend boards contain the course's exact sector names")
 actor.position=game.at_distance(15);actor.velocity=game.forward_at(15)*15;actor.speed=15;actor.rotation.y=0;pose.sync(.016)
 for i in 20:actor.rotation.y+=.012;pose.sync(.016)
 check(pose.corner_lean>.4 and pose.speed_tuck>.2,"actual yaw and speed produce a visible corner weight shift and speed tuck")
 var modifier: SkeletonModifier3D=pose.modifiers[0];var sk:=modifier.get_skeleton();sk.reset_bone_poses()
 var contacts: Dictionary={};var lengths: Dictionary={}
 for side in ["L","R"]:
  for bone in ["foot."+side,"hand."+side]:contacts[bone]=sk.get_bone_global_pose(sk.find_bone(bone)).origin
  for chain in [["thigh.","shin.","foot."],["upper_arm.","forearm.","hand."]]:
   for n in 2:lengths[chain[n]+side]=sk.get_bone_global_pose(sk.find_bone(chain[n]+side)).origin.distance_to(sk.get_bone_global_pose(sk.find_bone(chain[n+1]+side)).origin)
 var hips:=sk.get_bone_global_pose(sk.find_bone("hips"));pose.corner_lean=.8;pose.speed_tuck=.65;pose.planted=true;pose.corner_pose(sk,modifier.indices,modifier.scale_value)
 var contact_error:=0.0;var length_error:=0.0
 for bone: String in contacts:contact_error=maxf(contact_error,contacts[bone].distance_to(sk.get_bone_global_pose(sk.find_bone(bone)).origin))
 for side in ["L","R"]:
  for chain in [["thigh.","shin.","foot."],["upper_arm.","forearm.","hand."]]:
   for n in 2:length_error=maxf(length_error,absf(lengths[chain[n]+side]-sk.get_bone_global_pose(sk.find_bone(chain[n]+side)).origin.distance_to(sk.get_bone_global_pose(sk.find_bone(chain[n+1]+side)).origin)))
 check(sk.get_bone_global_pose(sk.find_bone("hips")).origin.x<hips.origin.x-.04,"the real animated hips move into the turn")
 check(contact_error<.006 and length_error<.003,"corner animation preserves sole/grip contacts and bone lengths",{"contacts":contact_error,"lengths":length_error})
 check(HANDLING90.turn_rate(150,24,1,true)<HANDLING90.turn_rate(150,12,1,true),"boost speed has a calmer steering rate than corner entry")
 check(HANDLING90.turn_rate(150,16,-1,true)>HANDLING90.turn_rate(150,16,1,true),"braking tightens the actual available turning circle")
 check(HANDLING90.turn_rate(192,16,1,true)>HANDLING90.turn_rate(133,16,1,true),"skates retain their cornering advantage over the E-bike")
 check(HANDLING90.stick(.25)>.1 and HANDLING90.stick(.25)<.25 and HANDLING90.stick(-1)==-1,"small analog inputs gain responsive control while full steering stays bounded")
 var sound: Node=pose.sound
 actor.position=game.at_distance(20);actor.rotation.y=0;actor.speed=12;actor.throttle=1;sound.sync(.016,game,actor)
 actor.position+=Vector3.FORWARD*.18;actor.throttle=-1;sound.sync(.016,game,actor)
 check(sound.played.brake==1 and is_instance_valid(sound.voice) and sound.voice.bus=="SFX","genuine moving brake onset plays a short local SFX cue")
 check(sound.voice is AudioStreamPlayer and sound.voice.volume_db<=-20,"owned motion sound stays quiet and audible from both split and distant Shared cameras")
 for i in 60:actor.position+=Vector3.FORWARD*.1;sound.sync(.016,game,actor)
 check(sound.played.brake==1,"holding the brake does not retrigger a sound every frame")
 for kind in ["brake","scrub","lift","land"]:
  var clip:=SOUND90.clip(kind);var peak:=0
  for i in clip.data.size()/2:peak=maxi(peak,absi(clip.data.decode_s16(i*2)))
  check(clip.get_length()<=.25 and clip.loop_mode==AudioStreamWAV.LOOP_DISABLED and peak>300 and peak<20000,kind+" cue contains bounded non-silent PCM and ends without looping")
 party.state.circuit_paused=true;sound.sync(.016,game,actor)
 check(not sound.voice.playing,"pausing stops motion sounds immediately")
 party.state.circuit_paused=false;FEEL.set_reduce_motion(true);pose.sync(.016)
 check(pose.corner_lean==0 and pose.speed_tuck==0 and pose.modifiers.is_empty(),"Reduced Motion removes additional corner animation")
 party.stop_round();await frames(3)
 check(actor.get_node_or_null("PartyRacingHop")==null and actor.get_node_or_null("BoundedRaceMotionCue")==null,"round cleanup removes every owned pose and audio node")
 await clear();print("CUP90_FEEDBACK_RESULT checks=",checks," failures=",failures);quit(int(failures>0))
