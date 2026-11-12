extends "res://../tools/check_b81_party_ui.gd"
# ARCHIVED b93: tests Bounce Bump blaster shots; Bounce has been a no-fire contact game since b88 (check_b88_bounce_bump, check_b91_bounce, check_b93_bounce_stomp).
const FEEL=preload("res://player/feel_prefs.gd")
var game: RefCounted
var raw:=Vector3(.8,.35,-.45).normalized()
func check(value: bool,label: String,detail: Variant=""):
 checks+=1;print("BOUNCE87_FEEDBACK ","PASS " if value else "FAIL ",label," "+str(detail) if not value else "")
 if not value:failures+=1
func scene(count: int):
 await setup(count)
 var crew: Array=[]
 for rider in main.local_riders():crew.append({"type":"human","id":party._id(rider)})
 check(party.start_round("platform_climb","unity",{"format":"practice","arena_camera":"shared","participants":crew}),"actual Bounce round starts")
 freeze();party.state.phase="playing";party._clock=20;party.state.elapsed=10;party._prepare();freeze();game=party._game_module()
 for actor in main.local_riders():
  actor.position=game.pads[0].at+Vector3(actor.coop_index,4,0);actor.velocity=Vector3.ZERO
  if actor.cam==null:actor.cam=Camera3D.new();actor.add_child(actor.cam)
  actor.cam.global_basis=Basis.looking_at(raw);party.state.roster[party._id(actor)].shield=2
func shoot(expected: Vector3,label: String):
 party.projectiles.clear();party.state.roster["1"].ready=0;party.rider_action(main.me(),"use")
 check(party.projectiles.size()==1 and (party.projectiles[0].vel as Vector3).is_equal_approx(expected*27),label,party.projectiles)
func run():
 for child in root.get_children():child.process_mode=Node.PROCESS_MODE_DISABLED
 fixture=load("res://../tools/party_bots_fixture.gd");FEEL.set_first_person(false)
 await scene(2);var original_targets: Array=game.targets;game.targets=[]
 var camera: Node=party._arena_camera
 party.set_camera_view("shared");camera.sync();camera.frame()
 check(camera.enabled(),"nearby local humans actually use overview")
 shoot(Vector3.FORWARD,"actual overview shoots along flat body heading")
 party.set_camera_view("split");camera.sync()
 shoot(raw,"actual split shoots along the firing rider's pitched camera")
 party.set_camera_view("shared");main.players.get_node("local2").position=game.pads[10].at+Vector3.UP*15;main.me().position=game.pads[7].at+Vector3.UP*15
 camera._retry_at=0;camera.sync();camera.frame()
 check(not camera.enabled() and party.camera_view()=="shared","far local humans force split while shared preference remains saved")
 main.me().cam.global_basis=Basis.looking_at(raw);shoot(raw,"forced split fallback preserves camera aim instead of saved preference")
 for preference in ["shared","split"]:
  party.set_camera_view(preference)
  check(game._assisted_aim("1",main.me(),main.me().position+Vector3.UP,raw).is_equal_approx(raw),"receiver preference "+preference+" cannot reinterpret a target-free normalized shot")
 var rival: Node3D=main.players.get_node("local2");var origin: Vector3=main.me().position+Vector3.UP
 rival.position=origin+raw*12-Vector3.UP;party.state.roster.local2.shield=0
 check(game._assisted_aim("1",main.me(),origin,raw).is_equal_approx(raw),"valid rival assist remains aligned with supplied aim under crossed preference")
 game.targets=original_targets
 var sound: Node=load("res://party/audio.gd").new();sound.observe(party.state,["1","local2"])
 for actor in main.local_riders():actor.position=game.pads[0].at+Vector3(0,5,0);party.state.roster[party._id(actor)].shield=0
 # Simultaneous local shots hit distinct actual moving balloons in one tick.
 party.projectiles=[]
 for entry: Array in [["1",0,true],["local2",1,false]]:
  var at: Vector3=game._target_at(entry[1]);party.projectiles.append({"owner":entry[0],"at":at-Vector3.RIGHT*3,"vel":Vector3.RIGHT*27,"life":2.0,"weapon":"foam","airborne":entry[2]})
 game._targets_tick(.2)
 check(party.state.roster["1"].points==2 and party.state.roster.local2.points==1,"simultaneous local air/ground balloon shots award exactly2 and1")
 check(party.state.roster["1"].bounce_notice.text=="+2 AIR BALLOON" and party.state.roster.local2.bounce_notice.text=="+1 BALLOON","each local scorer receives its own authoritative balloon notice")
 check(game.team_score(party.team_of("1"))==2 and game.team_score(party.team_of("local2"))==1,"team totals sum the actual per-player awards")
 check(sound.observe(party.state,["1","local2"])==["party_tag"] and sound.observe(party.state,["1","local2"]).is_empty(),"simultaneous scores reuse one existing party_tag cue and never replay")
 # The rival collision path uses the same authoritative award function.
 var attacker: Node3D=main.me();rival.position=attacker.position+Vector3(0,0,-5);rival.velocity=Vector3.ZERO
 party.projectiles=[{"owner":"1","at":attacker.position+Vector3.UP,"vel":Vector3.FORWARD*27,"life":2.0,"weapon":"foam","airborne":true}]
 party._projectile_tick(.25,party._riders())
 check(party.state.roster["1"].points==4 and party.state.roster["1"].bounce_notice.text=="+2 AIR TAG" and party.state.roster.local2.hits==1,"actual airborne rival contact uses the same2-point award and AIR TAG notice")
 check(game.team_score(party.team_of("1"))==4 and "+2 AIR TAG" in game.status("1"),"authoritative team sum and compact own status show the earned bonus")
 tags.sync(party.state.roster,party._riders(),main.local_riders())
 check("\n+2 AIR TAG" in tags.labels["1"].text and "\n+1 BALLOON" in tags.labels.local2.text and tags.labels["1"].font_size==30,"temporary compact second lines preserve simultaneous player-specific feedback")
 party.state.roster["1"].shield=0
 party.projectiles=[{"owner":"local2","at":rival.position+Vector3.UP,"vel":Vector3.BACK*27,"life":2.0,"weapon":"foam","airborne":false}]
 party._projectile_tick(.25,party._riders())
 check(party.state.roster.local2.points==2 and party.state.roster.local2.bounce_notice.text=="+1 TAG" and game.team_score(party.team_of("local2"))==2,"actual ground rival contact awards exactly1 and updates only its owner and team")
 var before: Dictionary=party.state.duplicate(true);party.state.circuit_paused=true
 check(not game.award("1",true,"tag") and party.state.roster==before.roster,"pause cannot manufacture points or bonus notices")
 party.state.circuit_paused=false;party.state.elapsed+=1.31;tags.sync(party.state.roster,party._riders(),main.local_riders())
 check("\n" not in tags.labels["1"].text and tags.labels["1"].font_size==36 and "AIR TAG" not in game.status("1"),"notice expiry restores ordinary compact HUD and original name sizing")
 party.state.kind="manhunt";tags.sync(party.state.roster,party._riders(),main.local_riders())
 check(not tags.labels["1"].visible,"bonus labels never bypass Manhunt name concealment")
 party.state.kind="platform_climb";sound.free();await clear()
 await scene(1);game.targets=[];FEEL.set_first_person(true);party.set_camera_view("shared");party._arena_camera.sync();main.me().cam.global_basis=Basis.looking_at(raw)
 check(not party._arena_camera.enabled() and party.camera_view()=="shared","first-person retains saved shared preference without enabling overview")
 shoot(raw,"first-person with saved shared shoots along actual camera")
 FEEL.set_first_person(false);await clear();game=null
 var audio: Node=root.get_node("Audio")
 for voice in audio._pool2d+audio._pool3d:voice.stop();voice.stream=null
 for voice in audio.music.sp:voice.stop();voice.stream=null
 await create_timer(.15).timeout
 print("BOUNCE87_FEEDBACK_RESULT ",checks," checks ",failures," failures");quit(1 if failures else 0)
