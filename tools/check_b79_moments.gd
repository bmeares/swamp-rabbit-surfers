extends SceneTree
var failures:=0
func _initialize(): call_deferred("run")
func check(value: bool,label: String):
 print("MOMENTS ","PASS " if value else "FAIL ",label)
 if not value: failures+=1
func run():
 for node in root.get_children(): node.process_mode=Node.PROCESS_MODE_DISABLED
 var fx=load("res://../tools/physics_toybox_fixture.gd")
 var world=fx.World.new(); world.name="Main"; root.add_child(world); current_scene=world
 var party=fx.Party.new(); party.name="Party"; party.main=world; world.party=party; world.add_child(party); party.set_physics_process(false)
 var riders: Dictionary={}
 for id in ["1","2"]:
  var rider=fx.Human.new(); rider.name=id; world.players.add_child(rider); rider.set_multiplayer_authority(1)
  rider.visual=Node3D.new(); rider.add_child(rider.visual)
  var mesh:=MeshInstance3D.new(); mesh.mesh=BoxMesh.new(); rider.visual.add_child(mesh)
  rider.position=Vector3(float(id)*2,1,0); riders[id]=rider
 party.state.roster={"1":{"eliminated":false},"2":{"eliminated":false}}
 var moments=load("res://party/moments.gd").new(); moments.party=party; party.add_child(moments)
 party.state.phase="countdown"; moments.record("1","throw",1)
 check(moments.stats.is_empty(),"countdown cannot record awards")
 moments.reset(); party.state.phase="playing"; party.state.circuit_paused=true
 moments.record("1","throw",1); moments.tick(.2,riders)
 check(moments.stats.is_empty() and moments.frames.is_empty(),"pause holds awards and replay samples")
 moments.reset(); party.state.circuit_paused=false; party.host_sim=false
 moments.record("1","throw",1); moments.tick(.2,riders)
 check(moments.stats.is_empty() and moments.frames.is_empty(),"clients cannot author moments")
 moments.reset(); party.host_sim=true
 moments.record("intruder","goal",100); moments.record("1","throw",NAN)
 check(moments.stats.is_empty(),"invalid participant and nonfinite award amounts ignored")
 moments.reset()
 for index in 25:
  riders["1"].position.x=float(index); moments.tick(.14,riders)
 moments.record("1","throw",3); moments.record("1","delivery",1); moments.record("2","goal",2)
 for index in 8: moments.tick(.14,riders)
 check(moments.frames.size()==18 and moments.best.frames.size()<=18,"rolling highlight history is bounded")
 var points: int=party.state.roster["1"].get("points",0)
 party.state.phase="results"
 var result: Dictionary=moments.finish()
 check(result.awards.size()<=3 and result.awards.size()>=2 and result.replay.frames.size()<=18,"finish emits small snapshot-ready awards and clip")
 var awarded: Dictionary={}; var unique:=true
 for award in result.awards:
  if awarded.has(award.id): unique=false
  awarded[award.id]=true
 check(unique,"each player receives at most one fun award")
 check(party.state.roster["1"].get("points",0)==points,"fun awards do not change competitive scores")
 moments.reset(); party.state.phase="playing"
 for index in 30: moments.tick(.14,{"1":riders["1"]})
 party.state.phase="results"; result=moments.finish()
 check(result.awards.any(func(award): return award.id=="1" and award.title=="Frequent Flyer"),"round-end airtime includes players still in the air")
 check(moments.finish()==result,"finishing awards twice is idempotent")
 moments.reset(); party.state.phase="playing"; riders["1"].rotation.y=NAN; moments.tick(.14,riders)
 check(not moments.frames[0].has("1"),"nonfinite yaw excluded from replay poses")
 riders["1"].rotation.y=0; moments.reset()
 var camera:=Camera3D.new(); world.add_child(camera); camera.position=Vector3(0,12,16); camera.make_current()
 var base_environment:=Environment.new(); camera.environment=base_environment
 var replay=load("res://party/moment_replay.gd").new(); replay.party=party; party.add_child(replay); replay.set_process(false)
 party.state.phase="results"; var poses: Array=[]
 for index in 8: poses.append({"1":[float(index),0,0,float(index)*.1],"2":[-float(index),0,0,0.0]})
 var originals: Dictionary={"1":riders["1"].position,"2":riders["2"].position}
 riders["2"].visible=false
 replay.begin({"actor":"1","title":"Test Moment","interval":.14,"frames":poses})
 check(replay._copies.size()==2 and not riders["1"].visible,"replay uses isolated visual copies")
 check(replay._camera.environment==base_environment,"replay camera inherits fantasy environment immediately")
 replay._process(.28)
 check(replay._copies["1"].position.x>1.5 and riders["1"].position==originals["1"] and riders["2"].position==originals["2"],"replay animates copies without moving real bodies")
 party.state.phase="playing"; replay._process(0)
 check(replay._copies.is_empty() and riders["1"].visible and not riders["2"].visible,"leaving results restores exact rider visibility")
 check(world.get_viewport().get_camera_3d()==camera,"replay restores previous camera")
 await process_frame
 check(replay.get_child_count()==0,"replay cleanup frees clone/camera/UI nodes")
 party.state.phase="results"
 replay.begin({"actor":"1","frames":[{"1":[NAN,0,0,0]},{"1":[0,0,0,0]},{"1":[0,0,0,0]},{"1":[0,0,0,0]}]})
 check(replay._copies.is_empty() and world.get_viewport().get_camera_3d()==camera,"malformed replay cannot create nonfinite camera transforms")
 replay.finish(); world.queue_free(); await process_frame
 print("MOMENTS_RESULT failures=",failures); quit(failures)
