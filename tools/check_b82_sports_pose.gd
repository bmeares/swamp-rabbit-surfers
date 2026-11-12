extends "res://../tools/check_b81_launch_off.gd"
# Six actual dual-LOD rider rigs; no world/GPU/Deck timing conclusions.
var timings: Array=[]
func measure(label: String,callback: Callable,iterations:=400):
 for warmup in 8: callback.call()
 var samples: Array=[]
 for index in iterations:
  var began:=Time.get_ticks_usec();callback.call();samples.append(Time.get_ticks_usec()-began)
 samples.sort();var total:=0.0
 for sample in samples: total+=sample
 var row: Dictionary={"label":label,"iterations":iterations,"mean_us":total/iterations,"median_us":samples[iterations/2],"p95_us":samples[mini(iterations-1,ceili(iterations*.95))]}
 timings.append(row);print("SPORTS_POSE_PERF ",JSON.stringify(row))
func sample_all(at: float):
 for actor in party._riders().values():
  var pose: Node=actor.get_node_or_null("PartyBatSwing") if party.state.kind=="baseball" else actor.get_node_or_null("PartyKickPose")
  pose.sync(at)
func bake_all(kind: String,reuse: bool):
 for actor in party._riders().values():
  var pose: Node=actor.get_node("PartyBatSwing" if kind=="baseball" else "PartyKickPose")
  var source: Script=pose.get_script()
  for index in pose.skeletons.size():
   var sk: Skeleton3D=pose.skeletons[index];var ap: AnimationPlayer=pose.animators[index]
   var path:=String(ap.get_node(ap.root_node).get_path_to(sk))
   if reuse: source._clip(sk,path)
   elif kind=="baseball": source._bake(sk,path)
   else: source.bake(sk,path)
func inspect(kind: String):
 var name: String="PartyBatSwing" if kind=="baseball" else "PartyKickPose"
 var field: String="swing_at" if kind=="baseball" else "kick_at"
 party.state.elapsed=10
 for row in party.state.roster.values(): row[field]=-99.0
 measure(kind+"/6/ready_prepare",func():party._prepare())
 measure(kind+"/6/ready_sync",func():sample_all(10.0))
 for row in party.state.roster.values(): row[field]=20.0
 party.state.elapsed=20.2
 measure(kind+"/6/repeated_active_sync",func():sample_all(20.2))
 var frame: Array=[0]
 measure(kind+"/6/changing_active_sync",func():frame[0]+=1;sample_all(20.02+posmod(frame[0],400)*.001))
 var actor: Node=party._riders()["1"];var pose: Node=actor.get_node(name)
 sample_all(20.04)
 var starts: Array=[]
 var bone_name: String="hand.L" if kind=="baseball" else "toe.R"
 for sk: Skeleton3D in pose.skeletons: starts.append(sk.get_bone_global_pose(sk.find_bone(bone_name)).origin)
 sample_all(20.28 if kind=="baseball" else 20.18)
 var moves: bool=pose.skeletons.size()==2
 for i in pose.skeletons.size():
  var sk: Skeleton3D=pose.skeletons[i]
  moves=moves and sk.get_bone_global_pose(sk.find_bone(bone_name)).origin.distance_to(starts[i])>.25
 check(moves,kind+" changing timestamps animate real limbs on both LODs")
 if kind=="baseball":
  var shaft: Array=pose.shaft();var sk: Skeleton3D=pose.skeletons[0];var hand: Transform3D=sk.global_transform*sk.get_bone_global_pose(sk.find_bone("hand.L"))
  check(shaft[0].distance_to(hand.origin+hand.basis.y*.18)<.001,"physical shaft samples the actual posed wrist after duplicate samples")
  party.state.elapsed=20.28;await frames(2)
  hand=sk.global_transform*sk.get_bone_global_pose(sk.find_bone("hand.L"))
  check(pose.grips[0].global_position.distance_to(hand.origin)<.03,"rendered bat remains attached to wrist after the skeleton notification flush")
  check(sweep_hit(party._game_module().baseball(),"1",40),"optimized real shaft still hits own physical spring bag")
 else:
  var sk: Skeleton3D=pose.skeletons[0];var toe: Vector3=sk.global_transform*sk.get_bone_global_pose(sk.find_bone("toe.R")).origin
  check(toe.distance_to(pose.strike_point())<.025,"cached kick contact remains exactly at visible toe")
 # A stationary active pose stays at the host timestamp across rendered frames;
 # neither automatic animation ticking nor repeated visual calls may advance it.
 party.state.elapsed=20.18 if kind=="soccer" else 40.28
 pose.sync(party.state.elapsed)
 var sk: Skeleton3D=pose.skeletons[0]
 var held: Transform3D=sk.get_bone_global_pose(sk.find_bone(bone_name))
 await frames(3)
 if "--baseline" not in OS.get_cmdline_user_args(): check(held.is_equal_approx(sk.get_bone_global_pose(sk.find_bone(bone_name))),kind+" frozen authoritative time keeps the displayed contact pose fixed")
 if "--baseline" not in OS.get_cmdline_user_args():
  check(pose.animators.all(func(ap):return ap.callback_mode_process==AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL),kind+" owns manual sampling only while its clip is held")
  measure(kind+"/6/raw_bake",func():bake_all(kind,false),20)
  measure(kind+"/6/reused_bake",func():bake_all(kind,true),100)
 var previous_pose_id: int=pose.get_instance_id()
 actor._build_visual();party._prepare();pose=actor.get_node(name)
 check(pose.get_instance_id()!=previous_pose_id and pose.skeletons[0]==actor.rider_skel,"rebuilt "+kind+" visual binds only live rigs")
 party.state.phase="results";pose.sync(party.state.elapsed)
 check(actor.hold_clip not in ["party_bat/swing","party_bat/ready","party_kick/kick"],kind+" results release clip ownership")
 check(pose.animators.all(func(ap):return ap.callback_mode_process!=AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL),kind+" results restore normal animation processing")
func bat_costumes():
 party.state.phase="playing"
 var actor: Node=main.me();var row: Dictionary=party.state.roster["1"]
 for gender in ["male","female"]:
  var looks: Array=[actor.normalize({"build":gender})]
  for item: Dictionary in load("res://player/gear_visuals.gd").PARTY_ITEMS:
   if item.slot=="costume": looks.append(actor.normalize({"build":gender,"outfit":item.outfit,"gear":{"costume":item.id,"head":item.hat}}))
  for look in looks:
   actor.appearance=look;actor._build_visual();party._prepare()
   var pose: Node=actor.get_node("PartyBatSwing")
   row.swing_at=80;party.state.elapsed=80.04;pose.sync(party.state.elapsed);await frames(2)
   var wrists: Array=[]
   for sk: Skeleton3D in pose.skeletons: wrists.append(sk.get_bone_global_pose(sk.find_bone("hand.L")).origin)
   party.state.elapsed=80.28;pose.sync(party.state.elapsed);await frames(2)
   var valid: bool=pose.skeletons.size()==2
   for index in pose.skeletons.size():
    var sk: Skeleton3D=pose.skeletons[index]
    var wrist: Transform3D=sk.global_transform*sk.get_bone_global_pose(sk.find_bone("hand.L"))
    valid=valid and sk.get_bone_global_pose(sk.find_bone("hand.L")).origin.distance_to(wrists[index])>.25 and pose.grips[index].global_position.distance_to(wrist.origin)<.03
    for bone in sk.get_bone_count(): valid=valid and sk.get_bone_global_pose(bone).origin.is_finite()
   check(valid,"cached dual-LOD bat rig stays animated and wrist-attached: "+look.build+" "+look.outfit)
func run():
 for node in root.get_children(): node.process_mode=Node.PROCESS_MODE_DISABLED
 fx=load("res://../tools/party_bots_fixture.gd")
 await setup(6);await inspect("baseball");await bat_costumes()
 var crew: Array=[]
 for id in party.state.roster: crew.append({"type":"human","id":id})
 party.stop_round()
 check(party.start_round("soccer","unity",{"format":"practice","participants":crew}),"switch six live rigs to Soccer")
 party.state.phase="playing";party._prepare();await frames(2);await inspect("soccer")
 party.stop_round()
 var actor: Node=main.me();var connected:=true
 for mode_name in ["skates","walk","skates","walk","skates"]:
  actor.mode=mode_name
  if mode_name=="skates":
   var count:=0
   for connection: Dictionary in actor.rider_skel.skeleton_updated.get_connections():
    if connection.callable==actor._skate_feet: count+=1
   connected=connected and count==1
 check(connected,"skates / walk reentry has exactly one foot attachment callback")
 await clear()
 var suffix: String="before" if "--baseline" in OS.get_cmdline_user_args() else "after"
 var path:=ProjectSettings.globalize_path("res://../build/b82-qa/poses/"+suffix+".json")
 DirAccess.make_dir_recursive_absolute(path.get_base_dir()) # build/ is not versioned: create the report folder
 var report:=FileAccess.open(path,FileAccess.WRITE)
 check(report!=null,"timing report is writable under build/b82-qa/poses")
 if report: report.store_string(JSON.stringify(timings,"  "))
 print("SPORTS_POSE_RESULT checks=",checks," failures=",failures);quit(failures)
