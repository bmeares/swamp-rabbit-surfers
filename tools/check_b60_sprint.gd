extends SceneTree
var fails:=0
func _initialize(): call_deferred("run")
func check(value: bool, label: String):
 print("B60_SPRINT ","PASS " if value else "FAIL ",label)
 if not value: fails+=1
func run():
 for node in root.get_children(): node.process_mode=Node.PROCESS_MODE_DISABLED
 var PLAYER=load("res://player/player.gd")
 var main=load("res://../tools/party_bots_fixture.gd").World.new()
 main.name="Main"; root.add_child(main)
 var floor:=StaticBody3D.new(); var shape:=CollisionShape3D.new()
 shape.shape=WorldBoundaryShape3D.new(); floor.add_child(shape); main.add_child(floor)
 var rider: Node=PLAYER.new(); rider.name="1"; main.players.add_child(rider)
 rider.set_physics_process(false); rider.free_play=false
 var party: Node=load("res://party/competition.gd").new()
 party.name="Party"; party.main=main; main.add_child(party); party.set_physics_process(false)
 party.start_round("shootout","unity",{"vehicle":"bike"}); party.state.phase="playing"; party._prepare()
 check(rider.mode=="walk","shootout starts on foot")
 var measured: Array=[]
 for sprint in [false,true]:
  rider.position=Vector3(0,.02,0); rider.rotation=Vector3.ZERO; rider.speed=0
  rider.velocity=Vector3.ZERO; rider.stamina=1; rider.sprint_exhausted=false
  Input.action_press("move_forward")
  if sprint: Input.action_press("sprint")
  else: Input.action_release("sprint")
  for i in 90:
   await physics_frame
   rider._drive(1.0/60)
  measured.append({"speed":rider.speed,"distance":-rider.position.z,"stamina":rider.stamina})
 check(measured[1].speed>measured[0].speed*1.65 and measured[1].distance>measured[0].distance*1.4,"held sprint increases actual shootout speed and travel "+str(measured))
 check(measured[1].stamina<.85,"Party sprint consumes stamina")
 rider.stamina=0; rider.sprint_exhausted=true
 for i in 15:
  await physics_frame
  rider._drive(1.0/60)
 check(not rider.sprinting and rider.speed<=measured[0].speed+.05,"exhaustion stops sprint speed bonus")
 Input.action_release("move_forward"); Input.action_release("sprint")
 party.stop_round(); main.free()
 print("B60_SPRINT failures=",fails); quit(1 if fails else 0)
