extends "res://../tools/check_b81_party_ui.gd"
func run():
 for node in root.get_children():node.process_mode=Node.PROCESS_MODE_DISABLED
 fixture=load("res://../tools/party_bots_fixture.gd")
 for count in [2,6]:
  await setup(count)
  var crew: Array=[]
  for rider in main.local_riders():
   rider._build_visual();rider.cam=Camera3D.new();rider.add_child(rider.cam);crew.append({"type":"human","id":party._id(rider)})
  check(party.start_round("baseball","unity",{"format":"practice","arena_camera":"shared","participants":crew}),"Fort Fight starts with%d owned local views"%count)
  freeze();party.state.phase="playing";party._prepare();freeze()
  var original: Node=main.coop
  var actual: Node=load("res://coop/coop.gd").new();actual.main=main;main.add_child(actual);actual.set_process(false);actual.set_physics_process(false);actual.members=original.members.duplicate();actual._party_view=1
  var game: RefCounted=party._game_module().baseball();var riders: Array=main.local_riders();var wanted: Array=[]
  for index in riders.size():
   var rider: Node3D=riders[index];var id: String=party._id(rider);var forward: Vector3=game.forward(game.team_of(id));var pitch: float=-.5 if index%2==0 else .7
   var aim: Vector3=(forward+Vector3.UP*pitch).normalized();wanted.append(aim)
   rider.cam_xf=Transform3D(Basis.looking_at(aim,Vector3.UP),rider.position+Vector3.UP*4)
   rider.cam.global_transform=rider.cam_xf
  actual._frame_shared(riders[0],.1)
  var shared: Transform3D=riders[0].cam.global_transform
  check(not (-shared.basis.z).is_equal_approx(wanted[0]),"actual Coop overview moves P1 camera independently of P1 virtual aim")
  var aim_ok:=true;var untouched:=true;var angles: Array=[]
  for index in riders.size():
   var rider: Node3D=riders[index];var id: String=party._id(rider)
   aim_ok=aim_ok and game.local_aim(rider).distance_to(wanted[index])<.00001
   angles.append(float(game.phase_info(id).angle))
   var before: Transform3D=rider.cam_xf
   party.state.roster[id].swing_ready=0;rider.party_locked=false;party.rider_action(rider,"use")
   var sent: Vector3=game._vec(party.state.roster[id].swing_aim)
   aim_ok=aim_ok and sent.distance_to(wanted[index])<.00001
   untouched=untouched and rider.cam_xf==before
  check(aim_ok,"all%d local swing requests preserve their own low/loft aim after Shared framing"%count)
  check(angles[0]<15 and angles[1]>40,"each local gauge exposes its independently chosen launch angle")
  check(untouched and riders[0].cam.global_transform==shared,"aiming and swinging never move the selected Shared overview")
  actual.members.clear();actual.main=null;actual.free();main.coop=original
  await clear()
 print("FORT_SHARED_AIM RESULT ",checks," checks ",failures," failures");quit(int(failures>0))
