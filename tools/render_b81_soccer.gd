extends "res://../tools/render_greenville_cup.gd"
# Native actual-Unity pitch and real, visible kicking leg proof. Muted via Dummy.
func run():
 if not await boot(): quit(1); return
 if not await humans(2): quit(1); return
 await begin_event("soccer")
 var game: RefCounted=party._game_module(); var actor: Node3D=host.me(); var body: RigidBody3D=game.soccer_body()
 actor.position=game.floor_at(game.center())+Vector3(-2,0,0); actor.rotation.y=-PI/2; actor.reset_physics_interpolation()
 party.toybox().reset_prop(game.BALL_ID,game.ball_start()); body.freeze=true
 var camera:=Camera3D.new(); camera.fov=58; camera.far=3000; host.add_child(camera)
 host.coop.set_party_view(1); host.coop.set_process(false); root.disable_3d=false
 for layer: CanvasLayer in root.find_children("*","CanvasLayer",true,false): layer.visible=false
 for layer in root.find_children("CoopControls","CanvasItem",true,false): layer.visible=false
 var center: Vector3=game.ball_start()
 camera.position=center+Vector3(-39,33,44); camera.look_at(center); camera.make_current()
 await capture("soccer-enclosed-overview")
 camera.position=actor.position+Vector3(1.4,1.7,4.4); camera.look_at(actor.position+Vector3(.9,.85,0)); camera.make_current()
 var row: Dictionary=party.state.roster[party._id(actor)]; row.kick_at=30; row.kick_seq+=1
 var pose: Node=actor.get_node("PartyKickPose"); var samples: Array=[]
 for entry in [[0.0,"ready"],[.09,"backswing"],[game.KICK.CONTACT,"contact"],[.28,"follow-through"],[.49,"recovery"]]:
  party.state.elapsed=30+float(entry[0]); pose.sync(party.state.elapsed)
  await frames(4)
  var toe: Vector3=actor.rider_skel.global_transform*actor.rider_skel.get_bone_global_pose(actor.rider_skel.find_bone("toe.R")).origin
  samples.append({"phase":entry[1],"time":entry[0],"toe":str(toe),"ball_distance":toe.distance_to(body.position),"gameplay_strike":str(pose.strike_point())})
  if str(entry[1])=="contact": check(toe.distance_to(pose.strike_point())<.025 and toe.distance_to(body.position)<game.BALL_RADIUS+.55,"native contact uses the actual rendered toe")
  await capture("kick-"+str(entry[1]))
 FileAccess.open(shots.path_join("kick-evidence.json"),FileAccess.WRITE).store_string(JSON.stringify(samples,"  "))
 print("SOCCER81_RENDER_RESULT failures=",failures)
 camera.free(); party.stop_round(); host.coop.leave_all(); host.queue_free(); await frames(4); quit(failures)
