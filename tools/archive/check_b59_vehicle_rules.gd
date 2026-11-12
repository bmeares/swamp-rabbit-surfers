extends SceneTree
# ARCHIVED b93: iterates race, bumper, ctf, crown_chase, bulldog, jetpack kinds and the removed hub stations; see check_cup_vehicle_picker (Cup rides), check_b88_ragdoll (knockdowns)
const RULES=preload("res://party/vehicle_rules.gd")
const BONKS=preload("res://party/bonks.gd")
var failures:=0
func check(condition: bool, detail: String):
 print("VEHICLE_RULES ","PASS " if condition else "FAIL ",detail)
 if not condition: failures+=1
func _initialize(): call_deferred("run")
func finish_pose(rider: Node):
 var pose: Node=rider.get_node_or_null("PartyBonkPose")
 if pose: pose.finish()
 rider.knock_t=0.0
func run():
 for node in root.get_children(): node.process_mode=Node.PROCESS_MODE_DISABLED
 var PARTY=load("res://party/competition.gd")
 var PLAYER=load("res://player/player.gd")
 var FIXTURE=load("res://../tools/party_bots_fixture.gd")
 var main=FIXTURE.World.new(); main.name="Main"; root.add_child(main)
 var floor:=StaticBody3D.new(); var collider:=CollisionShape3D.new()
 collider.shape=WorldBoundaryShape3D.new(); floor.add_child(collider); main.add_child(floor)
 var a: Node3D=PLAYER.new(); a.name="1"; main.players.add_child(a); a.set_physics_process(false)
 var b: Node3D=PLAYER.new(); b.name="2"; main.players.add_child(b); b.set_multiplayer_authority(1); b.set_physics_process(false)
 var party: Node=PARTY.new(); party.name="Party"; party.main=main; main.add_child(party); party.set_physics_process(false)
 var seats: Array=[{"type":"human","id":"1","vehicle":"trishaw"},{"type":"human","id":"2","vehicle":"ebike"},{"type":"open"},{"type":"open"},{"type":"open"},{"type":"open"}]
 for kind in ["race","bumper","shootout","ctf","soccer"]:
  check(party.start_round(kind,"unity",{"participants":seats}),kind+" starts chosen vehicle match")
  party.state.phase="playing"; party._prepare()
  check(a.mode==("walk" if kind=="shootout" else "trishaw") and b.mode==("walk" if kind=="shootout" else "ebike") and a.allowed==["walk","trishaw"],kind+" keeps each fixed chosen ride")
  a.allowed.append("bmx")
  check(a.select_vehicle("walk") and not a.select_vehicle("bmx") and a.select_vehicle("trishaw"),kind+" allows walking and returning to only chosen wheel")
  party._prepare()
  Input.action_press("cycle_mode"); await physics_frame; a._mode_input(.016)
  Input.action_release("cycle_mode"); await physics_frame; a._mode_input(.016)
  check(a.mode=="walk",kind+" quick controller tap dismounts even in debug build")
  Input.action_press("cycle_mode"); await physics_frame; a._mode_input(.016)
  Input.action_release("cycle_mode"); await physics_frame; a._mode_input(.016)
  check(a.mode=="trishaw",kind+" quick controller tap remounts chosen wheel")
  if kind=="shootout":
   var weapon_station: Dictionary=party.stations.filter(func(s): return s.kind in party.WEAPONS)[0]
   a.position=weapon_station.at; party._action("1","interact")
   check(a.mode=="trishaw","shootout toy pickup keeps mounted loadout")
   var docks: Array=party.stations.filter(func(s): return s.kind=="ride")
   check(docks.size()==6,"shootout offers six universal chosen-ride docks")
   a.select_vehicle("walk")
   party.state.roster["1"].pickup=0.0; a.position=docks[0].at
   Input.action_press("use"); await physics_frame; a._drive(.016)
   Input.action_release("use"); await physics_frame
   check(a.mode=="trishaw","shootout actual mount input equips chosen trishaw from walking")
   b.select_vehicle("walk")
   party.state.roster["2"].pickup=0.0; b.position=docks[0].at; party._action("2","interact")
   check(b.mode=="ebike","same shootout dock mounts other rider chosen e-bike")
   party._station_prompts()
   check(docks[0].tag.verb_label.text.begins_with("Mount "),"ride station advertises mounting chosen ride")
   a.position=docks[0].at+Vector3.RIGHT*4.0; b.position=a.position
   party._station_prompts()
   check(not docks[0].tag.row.visible,"ride mount button hides outside actual interaction reach")
   party.apply_effect("1","vehicle",Vector3.ZERO,Vector2.ZERO,"ebike")
   check(a.mode=="trishaw","network vehicle effect validates selected loadout")
  party.stop_round()
 for kind in ["manhunt","crown_chase","bulldog","jetpack_race","jetpack_battle"]:
  party.start_round(kind,"unity",{"participants":seats})
  party.state.phase="playing"; party._prepare()
  check(a.mode==("jetpack" if kind in RULES.FLIGHT else "walk") and not a.can_select_vehicle(),kind+" preserves required mode")
  party.stop_round()
 party.start_round("soccer","unity",{"participants":seats}); party.state.phase="playing"; party._prepare()
 a.position=Vector3(0,0,0); b.position=Vector3(10,0,0)
 a._contact_push=Vector2.ZERO
 BONKS.apply(a,Vector2.RIGHT*20)
 check(a.knock_t==0.0 and a.get_node_or_null("PartyBonkPose")==null and a._contact_push.length()<5,"heavy trishaw resists overturning with reduced shove")
 var start: Vector3=a.position
 for i in 60: a._drive(1.0/60)
 check(a.position.x>start.x+.2 and a.position.x<start.x+2.0 and a.visual.visible,"stable trishaw yields in real movement without hiding its mesh")
 BONKS.apply(b,Vector2.RIGHT*10)
 check(is_equal_approx(b._knock_vel.length(),14.5) and b.knock_t>2.0,"fragile e-bike takes stronger recoil and longer recovery")
 BONKS.flop(b,Vector2.RIGHT)
 check(is_equal_approx(b.get_node("PartyBonkPose").duration,2.2),"FreePlay omitted flop duration preserves fragile vehicle recovery")
 finish_pose(b)
 a.position=Vector3.ZERO; b.position=Vector3(1,0,0); a.mode="walk"; a.velocity=Vector3(4.5,0,0); b.velocity=Vector3.ZERO
 var contacts:=BONKS.new()
 check(contacts.contacts({"a":a,"b":b},.1).size()==1,"gentle running contact can topple fragile e-bike")
 b.mode="bike"; contacts=BONKS.new()
 check(contacts.contacts({"a":a,"b":b},.1).is_empty(),"same contact leaves steady bike upright")
 party.stop_round()
 party.start_round("race","unity",{"participants":seats}); party.state.phase="playing"; party._prepare()
 Input.action_press("move_forward")
 var measured: Array=[]
 for rider in [a,b]:
  rider.position=Vector3(-100 if rider==a else 100,0,0); rider.rotation=Vector3.ZERO; rider.velocity=Vector3.ZERO; rider.speed=0; rider._contact_push=Vector2.ZERO
  var began: Vector3=rider.position
  for i in 180: rider._drive(1.0/60)
  measured.append({"distance":rider.position.distance_to(began),"speed":rider.speed})
 Input.action_release("move_forward")
 check(measured[1].distance>measured[0].distance*2.5 and measured[1].speed>measured[0].speed*2.5,"real match movement preserves fast e-bike and slow heavy trishaw")
 print("VEHICLE_RULES movement=",JSON.stringify(measured))
 party.stop_round(); main.free(); await process_frame
 print("VEHICLE_RULES DONE failures=",failures); quit(1 if failures else 0)
