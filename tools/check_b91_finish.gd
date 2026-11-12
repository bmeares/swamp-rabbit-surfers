extends "res://../tools/check_b81_party_ui.gd"
func check(value: bool,label: String,detail: Variant=""):
 checks+=1;print("FINISH91 ","PASS " if value else "FAIL ",label," "+str(detail) if not value else "")
 if not value:failures+=1
func run():
 for child in root.get_children():child.process_mode=Node.PROCESS_MODE_DISABLED
 fixture=load("res://../tools/party_bots_fixture.gd");await setup(2)
 check(party.start_round("greenville_race","unity",{"format":"practice","arena_camera":"split","participants":[{"type":"human","id":"1"},{"type":"human","id":"local2"}]}),"two-player race starts")
 freeze();party.state.phase="playing";party._prepare();freeze()
 var actor: Node=main.me();var other: Node=main.local_riders()[1]
 var game: RefCounted=party._game_module()
 actor.cam=Camera3D.new();actor.add_child(actor.cam)
 actor.cam_xf=Transform3D(Basis.IDENTITY,actor.global_position+Vector3(0,2,8))
 party.state.roster["1"].finish=42.0
 party._prepare();freeze();await frames(3)
 var presenter: Node=actor.get_node_or_null("PartyRaceFinish")
 check(presenter!=null and not actor.party_locked and not other.party_locked and actor.collision_layer==0,"b93: the finisher stays unlocked as a ghost (no hard lock) for its victory lap")
 check(presenter.started and actor.trick_kind=="celebrate" and actor.hold_clip=="wave","finisher begins its actual mounted victory hop and wave")
 party.set_camera_view("shared");party._arena_camera.sync()
 var shared: Dictionary=party._arena_camera._view_data()
 check(shared.humans.size()==2 and shared.points.size()==2 and not shared.race_finished,"Shared camera frames the remaining live racer without including the parked finisher")
 var before: Vector3=actor.position
 var item_before:=str(party.state.roster["1"].item)
 for action in ["move_left","jump","gear"]:Input.action_press(actor._act(action))
 for i in 60:
  actor._drive(1.0/60);await physics_frame
 for action in ["move_left","jump","gear"]:Input.action_release(actor._act(action))
 var along: float=Vector2(actor.velocity.x,actor.velocity.z).dot(Vector2(game.forward_at(0).x,game.forward_at(0).z))
 check(actor.speed>2.0 and along>2.0 and actor.is_on_floor(),"b93: the victory-lap autopilot keeps the finisher riding forward (player steering/jump ignored)",[actor.speed,along])
 check(str(party.state.roster["1"].item)==item_before and float(party.state.roster["1"].finish)==42.0,"the finisher cannot use items and its result is unchanged")
 var old_xf: Transform3D=actor.cam_xf
 for i in 120:presenter.camera(1.0/60)
 check(actor.cam_xf.is_finite() and actor.cam_xf.origin.distance_to(actor.global_position)<12 and actor.cam_xf!=old_xf,"post-race camera swings to a bounded front three-quarter follow")
 check(actor.cam_fov<61 and actor.cam.global_transform.is_equal_approx(actor.cam_xf),"native camera and split-view source agree")
 presenter._process(3.5)
 check(actor.hold_clip=="" and not actor.party_locked and actor.get_node_or_null("PartyRaceFinish/../FinishedFlag")!=null,"wave ends cleanly; the ghost keeps its FINISHED flag")
 party.state.roster["local2"].finish=43.0
 party._prepare();freeze();await frames(2)
 var second: Node=other.get_node_or_null("PartyRaceFinish")
 var second_before: Transform3D=other.cam_xf
 check(other.cam==null and second.camera(.1) and other.cam_xf!=second_before,"guest finisher updates split-view source even without a rider-owned Camera3D")
 shared=party._arena_camera._view_data()
 check(shared.race_finished and shared.post_race_rider==actor,"Shared keeps its selected layout and follows first local finisher once all local racers finish")
 actor.cam_xf=Transform3D(Basis.IDENTITY,actor.global_position+Vector3(3,3,-6));party._arena_camera.frame()
 check(party._arena_camera.camera.global_transform.is_equal_approx(actor.cam_xf),"Shared post-race view uses the real finisher follow transform")
 check(actor.collision_layer==0 and other.collision_layer==0,"finishers cannot block racers crossing the finish line")
 party.stop_round();await frames(3)
 check(actor.get_node_or_null("PartyRaceFinish")==null and actor.hold_clip=="" and not actor.party_locked,"leaving race releases finish camera, pose and controls")
 await clear();print("FINISH91_RESULT checks=",checks," failures=",failures);quit(1 if failures else 0)
