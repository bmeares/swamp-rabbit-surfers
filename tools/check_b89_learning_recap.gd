extends "res://../tools/check_b81_party_ui.gd"
func run():
 for node in root.find_children("*","Node",true,false):node.process_mode=Node.PROCESS_MODE_DISABLED;node.set_process(false);node.set_physics_process(false)
 fixture=load("res://../tools/party_bots_fixture.gd")
 await setup(2)
 var tasks=load("res://party/warmup_tasks.gd")
 var progress: Dictionary={}
 tasks.observe(progress,"soccer","1",tasks.sample("soccer",{"pass_hits":3,"shot_hits":1}))
 check(progress["1"].done.is_empty(),"warmup does not claim old actions as newly learned")
 tasks.observe(progress,"soccer","1",tasks.sample("soccer",{"pass_hits":4,"shot_hits":1}))
 check(progress["1"].done.get("pass_hits",false) and not progress["1"].done.get("shot_hits",false),"actual pass contact advances only passing lesson")
 tasks.observe(progress,"soccer","local2",tasks.sample("soccer",{}))
 check(progress.local2.done.is_empty(),"each local rider owns their learning progress")
 var rider: Node3D=main.me()
 var before_pump: Dictionary=tasks.sample("platform_climb",{},rider)
 rider.bounce_pump_serial+=1
 check(tasks.sample("platform_climb",{},rider).pump==before_pump.pump+1,"pump lesson observes physical rider pump serial")
 party.start_round("soccer","unity",{"format":"practice","participants":[{"id":"1","type":"human"},{"id":"local2","type":"human"}]})
 party._prepare();party.state.phase="playing";party.set_physics_process(false)
 # Minimal rendered rig verifies pose rewind separately from gameplay bodies.
 for actor in main.local_riders():
  var visual:=Node3D.new();visual.name="TestVisual";actor.add_child(visual);actor.visual=visual
  var rig:=Skeleton3D.new();rig.name="Rig";visual.add_child(rig);rig.add_bone("hips")
  var mesh:=MeshInstance3D.new();mesh.mesh=BoxMesh.new();visual.add_child(mesh)
 var moments: Node=party.moments();moments.reset()
 for frame in 9:
  rider.position.x+=.2;rider.visual.get_node("Rig").set_bone_pose_position(0,Vector3(0,float(frame)*.02,0))
  moments.tick(.14,party._riders())
 moments.record("1","goal",1)
 var clip: Dictionary=moments.finish().replay
 check(clip.get("frames",[]).size()>=4 and clip.frames.size()<=18,"highlight is bounded actual rendered footage")
 check(clip.frames[0].riders["1"].skeletons.Rig[0]!=clip.frames[-1].riders["1"].skeletons.Rig[0],"recording preserves changing physical bone poses")
 var at: Transform3D=rider.global_transform
 var state: Dictionary=party.state.duplicate(true)
 party.state.phase="results"
 var replay: Node=load("res://party/moment_replay.gd").new();replay.party=party;party.add_child(replay)
 replay.begin(clip)
 check(replay.active() and not rider.visible and replay._copies.size()==2,"replay draws visual copies and hides live presentation")
 replay._process(.28)
 check(rider.global_transform==at and party.state.roster==state.roster,"rewind never moves gameplay bodies or changes scores")
 check(replay._copies["1"].get_node("Rig").get_bone_pose_position(0).y<.16,"copied rig follows earlier recorded pose")
 replay.finish();await frames()
 check(not replay.active() and rider.visible and replay._copies.is_empty(),"skip restores riders and releases every visual clone")
 replay.begin(clip);replay._process(3)
 check(not replay.active() and rider.visible,"highlight ends automatically within a brief result window")
 replay.begin({"frames":[{}, {}, {}, {}]})
 check(not replay.active() and rider.visible,"invalid clip cannot hide real riders")
 party.state.phase="playing"
 load("res://player/feel_prefs.gd").set_reduce_motion(true)
 moments.tick(.14,party._riders())
 check(moments.frames.is_empty() and moments.best.is_empty() and moments._capture_cache.is_empty(),"Reduced Motion avoids unused pose recording and drops old camera footage")
 load("res://player/feel_prefs.gd").set_reduce_motion(false)
 moments.tick(.14,party._riders())
 check(moments.frames.size()==1 and moments.frames[0].riders.size()==2,"returning to normal motion resumes current physical poses")
 moments.reset();check(moments.frames.is_empty() and moments.best.is_empty(),"next round drops old footage")
 main.queue_free();await frames()
 print("B89_LEARNING_RECAP RESULT ",checks," checks ",failures," failures")
 quit(1 if failures else 0)
