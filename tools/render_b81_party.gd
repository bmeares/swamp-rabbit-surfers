extends "res://../tools/render_greenville_cup.gd"
func active():
 party.set_physics_process(true)
 party._arena_camera.set_physics_process(true)
 party.toybox().set_physics_process(true)
 for body in party.toybox()._bodies.values():
  if is_instance_valid(body): party.toybox()._set_frozen(body,false);body.sleeping=false
 if is_instance_valid(party._bots):
  party._bots.set_physics_process(true)
 for rider in party._riders().values(): rider.set_physics_process(true)
func freeze_views():
 freeze()
 for rider in host.local_riders(): rider._cam_fresh=true;rider._follow_cam(.016)
 party._arena_camera.sync()
 if party._arena_camera.enabled(): party._arena_camera.frame()
 host.coop._process(0);party._hud_text()
func kick_phases():
 var game: RefCounted=party._game_module();var actor: Node3D=host.me();var body: RigidBody3D=game.soccer_body()
 actor.position=game.floor_at(game.center())+Vector3(-2,0,0);actor.rotation.y=-PI/2;actor.reset_physics_interpolation();party.toybox().reset_prop(game.BALL_ID,game.ball_start());body.freeze=true
 var camera:=Camera3D.new();camera.fov=58;host.add_child(camera);host.coop.set_party_view(1);host.coop.set_process(false);root.disable_3d=false
 var hidden: Array=[]
 for layer: CanvasLayer in root.find_children("*","CanvasLayer",true,false): hidden.append({"ref":weakref(layer),"visible":layer.visible});layer.visible=false
 var row: Dictionary=party.state.roster[party._id(actor)];row.kick_at=30;row.kick_seq+=1;var pose: Node=actor.get_node("PartyKickPose")
 camera.position=actor.position+Vector3(1.4,1.7,4.4);camera.look_at(actor.position+Vector3(.9,.85,0));camera.make_current()
 for entry in [[0.0,"ready"],[.09,"backswing"],[game.KICK.CONTACT,"contact"],[.28,"follow-through"],[.49,"recovery"]]:
  party.state.elapsed=30+float(entry[0]);pose.sync(party.state.elapsed);await frames(4)
  if str(entry[1])=="contact":
   var toe: Vector3=actor.rider_skel.global_transform*actor.rider_skel.get_bone_global_pose(actor.rider_skel.find_bone("toe.R")).origin
   check(toe.distance_to(pose.strike_point())<.025 and toe.distance_to(body.position)<game.BALL_RADIUS+.55,"native foot contact matches actual kicking toe")
  await capture("kick-"+str(entry[1]))
 camera.free()
 for record in hidden:
  var layer=record.ref.get_ref()
  if is_instance_valid(layer): layer.visible=record.visible
 host.coop.set_process(true)
func run():
 if not await boot(): quit(1);return
 if not await humans(2): quit(1);return
 var profiles=load("res://party/profiles.gd")
 var look=load("res://player/player.gd").normalize({"outfit":"jogger","gear":{"costume":"party_costume_frog","head":"party_hat_frog"}})
 party.set_profile("1","Riley",look)
 party.set_profile("local2","Sam",load("res://player/player.gd").normalize({"outfit":"cycling","gear":{"costume":"party_costume_slugger","head":"party_hat_ballpark"}}))
 for kind in ["trail_sprint","soccer","baseball"]:
  await begin_event(kind);freeze_views();await capture(kind+"-gameplay")
  if kind=="soccer": await kick_phases()
  if kind=="baseball":
   await preview(kind)
   active()
   var began:=Time.get_ticks_msec();var seen:={}
   while Time.get_ticks_msec()-began<38000 and party.state.get("phase","")=="playing":
    await physics_frame
    var phase: String=party.state.longball.phase
    if phase in ["launch","flight","result"] and not seen.has(phase):
     seen[phase]=true;freeze_views();await capture("launch-off-"+phase);active()
    if seen.has("result"): break
   check(seen.has("launch") and seen.has("flight") and seen.has("result") and int(party.state.longball.launch_seq)>0 and float(party.state.longball.totals[0])+float(party.state.longball.totals[1])>0,"real native Launch Off launches physical bags and awards actual landing distance")
   freeze_views()
  if kind!="baseball": await preview(kind)
  party.stop_round();await frames(3)
 party._last_config={};party.open_menu()
 var cards=party.panel.get_meta("participant_cards");var began:=Time.get_ticks_msec()
 while Time.get_ticks_msec()-began<15000 and (cards.portraits.busy or not cards.portraits.queue.is_empty()): await process_frame
 await capture("new-lobby")
 cards.edit(0);await frames(8);await capture("name-costume-editor");cards.close_editor()
 for size in [Vector2i(390,844),Vector2i(844,390)]:
  root.size=size;DisplayServer.window_set_size(size);await frames(6);party._fit_lobby_panel();await capture("lobby-"+str(size.x)+"x"+str(size.y))
 party._close_menu();party.stop_round();host.coop.leave_all();host.queue_free();await frames(4)
 print("PARTY81_RENDER_RESULT failures=",failures);quit(failures)
