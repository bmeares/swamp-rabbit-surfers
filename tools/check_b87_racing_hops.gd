extends "res://../tools/check_b81_party_ui.gd"
const FEEL=preload("res://player/feel_prefs.gd")
func check(value: bool,label: String,detail: Variant=""):
 checks+=1;print("RACE87_HOP ","PASS " if value else "FAIL ",label," "+str(detail) if not value else "")
 if not value:failures+=1
func run():
 for node in root.get_children():node.process_mode=Node.PROCESS_MODE_DISABLED
 fixture=load("res://../tools/party_bots_fixture.gd");await setup(1);party.name="Party"
 FEEL.set_reduce_motion(true)
 check(party.start_round("greenville_race","downtown",{"format":"practice","participants":[{"type":"human","id":"1"}]}),"actual racing actor starts")
 freeze();party.state.phase="playing";party._prepare();freeze();await frames(2)
 var actor: Node3D=main.me();var game: RefCounted=party._game_module();var pose: Node=actor.get_node("PartyRacingHop")
 pose.set_process(false)
 check(pose.modifiers.is_empty() and actor.find_children("RaceHopModifier","SkeletonModifier3D",true,false).is_empty(),"Reduced Motion starts with zero modifier children on either existing rig")
 FEEL.set_reduce_motion(false);pose.sync(.016)
 check(pose.modifiers.size()==2,"primary and LOD use their existing skeletons")
 var modifier: SkeletonModifier3D=pose.modifiers[0];var sk: Skeleton3D=modifier.get_skeleton()
 sk.reset_bone_poses()
 var hip:=sk.find_bone("hips");var knee:=sk.find_bone("shin.L");var thigh:=sk.find_bone("thigh.L");var foot:=sk.find_bone("foot.L")
 var before_hip:=sk.get_bone_global_pose(hip);var before_knee:=sk.get_bone_global_pose(knee);var before_foot:=sk.get_bone_global_pose(foot)
 var upper_length:=sk.get_bone_global_pose(thigh).origin.distance_to(before_knee.origin);var lower_length:=before_knee.origin.distance_to(before_foot.origin)
 pose.enabled=true;pose.tuck=.9;pose.crouch=.2;pose.launch=.4;modifier.active=true
 modifier._process_modification_with_delta(.016)
 check(sk.get_bone_global_pose(hip).origin.y<before_hip.origin.y-.08,"air tuck moves the real hips into a crouch")
 check(sk.get_bone_global_pose(knee).origin.distance_to(before_knee.origin)>.1 and sk.get_bone_global_pose(foot).origin.distance_to(before_foot.origin)>.05,"real knees and feet visibly fold during a hop")
 check(absf(sk.get_bone_global_pose(thigh).origin.distance_to(sk.get_bone_global_pose(knee).origin)-upper_length)<.002 and absf(sk.get_bone_global_pose(knee).origin.distance_to(sk.get_bone_global_pose(foot).origin)-lower_length)<.002,"bone lengths and outfit proportions remain intact")
 var applied: int=modifier.applied_frames
 sk.advance(.016);await frames(2)
 check(modifier.applied_frames>applied,"the actual engine invokes the post-animation modifier")
 actor.position=game.at_distance(12)+Vector3.UP*2;actor.velocity=Vector3(0,5,0);pose.sync(.016)
 check(pose.enabled and pose.tuck>0 and pose.launch>0,"replicated height and vertical velocity animate remote-compatible takeoff")
 actor.velocity=Vector3(0,-7,0);pose.sync(.016);actor.position=game.at_distance(12);actor.velocity=Vector3.ZERO;pose.sync(.016)
 check(pose.landing>0 and pose.crouch>0,"touchdown adds a landing crouch without changing rider physics")
 var visual: Node3D=actor.visual;var original_anim: AnimationPlayer=actor.rider_anim;var original_lod_anim: AnimationPlayer=actor.rider_anim_lod1
 FEEL.set_reduce_motion(true);pose.sync(.016)
 check(not pose.enabled and pose.tuck==0 and pose.crouch==0 and pose.launch==0 and pose.modifiers.is_empty() and actor.find_children("RaceHopModifier","SkeletonModifier3D",true,false).is_empty(),"Reduced Motion immediately detaches all modifier children and resets presentation state")
 sk.advance(.016);await frames(2)
 check(actor.find_children("RaceHopModifier","SkeletonModifier3D",true,false).is_empty(),"actual engine frames retain zero post-animation hop callbacks under Reduced Motion")
 FEEL.set_reduce_motion(false);pose.sync(.016)
 check(pose.modifiers.size()==2 and actor.visual==visual and actor.rider_anim==original_anim and actor.rider_anim_lod1==original_lod_anim,"turning motion back on reuses the same rigs and borrowed animation players")
 paused=true;FEEL.set_reduce_motion(true);pose.sync(.016)
 check(pose.modifiers.is_empty() and actor.find_children("RaceHopModifier","SkeletonModifier3D",true,false).is_empty(),"changing Reduced Motion while paused also detaches modifiers immediately")
 paused=false;FEEL.set_reduce_motion(false);pose.sync(.016)
 var all_rigs:=true;var allocations:=0
 for vehicle in load("res://party/vehicle_rules.gd").RACE_CHOICES:
  party.state.roster["1"].tuning.vehicle=vehicle;party._prepare();freeze()
  actor.position=game.at_distance(15)+Vector3.UP*2;actor.velocity.y=4;pose.sync(.016)
  await frames(2)
  all_rigs=all_rigs and pose.modifiers.size()==2 and pose.modifiers.all(func(m):return is_instance_valid(m) and m.get_skeleton()!=null)
  allocations=maxi(allocations,actor.find_children("RaceHopModifier","SkeletonModifier3D",true,false).size())
 check(all_rigs and allocations==2,"all nine rides reuse at most two modifiers across rig rebuilds")
 for vehicle in ["skates","bike","skates"]:
  party.state.roster["1"].tuning.vehicle=vehicle;party._prepare();freeze();pose.sync(.016);await frames(2)
 check(actor.jump_started.get_connections().filter(func(c):return c.callable.get_object()==pose).size()==1,"skates re-entry keeps one jump callback")
 var samples:=600;var started:=Time.get_ticks_usec()
 for i in samples:pose.sync(.016)
 print("RACE87_HOP_PERF sync_us=",float(Time.get_ticks_usec()-started)/samples)
 party.stop_round();await frames(3)
 check(actor.get_node_or_null("PartyRacingHop")==null and actor.find_children("RaceHopModifier","SkeletonModifier3D",true,false).is_empty(),"round teardown restores the original rigs and removes callbacks")
 await clear();print("RACE87_HOP_RESULT ",checks," checks ",failures," failures");quit(1 if failures else 0)
