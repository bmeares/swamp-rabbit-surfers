extends "res://../tools/check_b81_party_ui.gd"
# Focused headless regression checks for waiting participants. No renderer or ENet server.

func late(id: String, hidden:=false) -> Node3D:
 var rider=fixture.Human.new();rider.name=id;main.players.add_child(rider)
 rider.global_position=Vector3(101,3,202);rider.velocity=Vector3(3,2,-4);rider.speed=4.5
 rider.collision_layer=9;rider.collision_mask=37;rider.visible=not hidden
 rider.party_stats={"speed":9.1,"nested":{"custom":true}};rider.party_locked=hidden
 rider.cam=Camera3D.new();rider.add_child(rider.cam)
 return rider

func original(rider: Node3D) -> Dictionary:
 return {"position":rider.global_position,"velocity":rider.velocity,"speed":rider.speed,"layer":rider.collision_layer,"mask":rider.collision_mask,"visible":rider.visible,"locked":rider.party_locked,"stats":rider.party_stats.duplicate(true)}

func held(rider: Node3D,label: String):
 check(rider.party_locked and rider.get_meta("party_waiting",false),label+" is locked and explicitly waiting")
 check(not rider.visible and rider.collision_layer==0 and rider.collision_mask==0,label+" is invisible and cannot collide in either direction")
 check(rider.velocity==Vector3.ZERO and rider.speed==0 and rider.party_stats.get("stationary",false),label+" has no movement or residual velocity")

func restored(rider: Node3D,before: Dictionary,label: String):
 check(rider.collision_layer==before.layer and rider.collision_mask==before.mask and rider.visible==before.visible,label+" restores exact collision bits and prior visibility")
 check(rider.party_locked==before.locked and rider.party_stats==before.stats and not rider.has_meta("party_waiting"),label+" restores previous lock/stats and removes waiting metadata")
 check(rider.global_position==before.position and rider.velocity==before.velocity,label+" restores original position and velocity")
 check(is_equal_approx(rider.speed,float(before.speed)),label+" restores original speed")

func start():
 check(party.start_round("soccer","unity",{"format":"practice","participants":[{"type":"human","id":"1"},{"type":"bot"}]}),"practice starts for focused waiting checks")
 freeze();party.state.phase="playing";party._prepare()

func run():
 for node in root.get_children():node.process_mode=Node.PROCESS_MODE_DISABLED
 fixture=load("res://../tools/party_bots_fixture.gd")
 setup(1);start()
 var visitor:=late("42");var before:=original(visitor)
 party._prepare();held(visitor,"newcomer")
 check("42" in party.state.spectators and not party.state.roster.has("42"),"host lists newcomer as spectator without changing current competitors")
 var saved: Dictionary=party._waiting["42"].duplicate(true)
 for index in 8:party._prepare()
 held(visitor,"repeated prepare")
 check(party._waiting["42"]==saved,"repeated prepare retains original restoration state")
 check(party.state.spectators.count("42")==1,"repeated prepare does not duplicate spectator identity")
 await physics_frame
 check(load("res://party/spectator_view.gd").apply(visitor),"spectator follow camera works without a render window")
 var target: Node3D=party._riders().get(party.state.roster.keys()[0]);var focus:=target.global_position+Vector3.UP*1.3
 check(visitor.cam.global_transform.is_finite() and (-visitor.cam.global_basis.z).dot((focus-visitor.cam.global_position).normalized())>.999,"spectator camera frames a real active participant")
 party.stop_round();restored(visitor,before,"stop while waiting")
 visitor.free();await frames(1)

 start();visitor=late("42",true);before=original(visitor);party._prepare();party._release_waiting("42");restored(visitor,before,"explicit release of already hidden/locked rider")
 visitor.free();party.stop_round();await frames(1)

 start();visitor=late("42");before=original(visitor);party._prepare()
 check(party.start_round("soccer","unity",{"format":"practice","participants":[{"type":"human","id":"1"},{"type":"human","id":"42"}]}),"next event admits waiting friend")
 freeze()
 check(party.state.roster.has("42") and not party._waiting.has("42") and not visitor.has_meta("party_waiting"),"admission removes waiting state")
 check(visitor.visible==before.visible and visitor.collision_layer==before.layer and visitor.collision_mask==before.mask,"admitted friend regains original rendering and collision bits")
 check(party.participants["42"].pos==before.position,"admission records the original exploration position for later stop")
 party.stop_round();check(visitor.global_position==before.position,"stopping after admission returns friend to original position")
 visitor.free();await frames(1)

 start();visitor=late("42");party._prepare();visitor.free()
 visitor=late("42");before=original(visitor);party._prepare();held(visitor,"replacement with same waiting identity")
 party.stop_round();restored(visitor,before,"replacement stop")
 visitor.free();await frames(1)

 start();var snapshot: Dictionary=party.state.duplicate(true)
 var guest_script:=GDScript.new();guest_script.source_code="extends \"res://party/competition.gd\"\nfunc _authority() -> bool: return false\n"
 check(guest_script.reload()==OK,"guest fixture loads after project autoload registration")
 party.stop_round();party.free();party=guest_script.new();party.main=main;main.party=party;main.add_child(party);party.set_physics_process(false)
 visitor=late("42");before=original(visitor)
 party.receive_state(snapshot,{})
 held(visitor,"guest snapshot newcomer")
 check(party.state.spectators==snapshot.spectators,"guest cannot mutate authoritative spectator list")
 for index in 6:party.receive_state(snapshot,{})
 held(visitor,"repeated guest snapshot")
 check(party._waiting["42"].position==before.position and party._waiting["42"].stats==before.stats,"guest snapshots preserve original restoration state")
 party.receive_state({},{});restored(visitor,before,"authoritative guest stop")
 party.receive_state(snapshot,{})
 var admitted: Dictionary=snapshot.duplicate(true);admitted.round=int(admitted.round)+1
 admitted.roster["42"]=admitted.roster["1"].duplicate(true);admitted.roster["42"].name="Joining guest"
 party.receive_state(admitted,{})
 check(not visitor.has_meta("party_waiting") and visitor.visible==before.visible and visitor.collision_layer==before.layer and visitor.collision_mask==before.mask,"fresh guest snapshot admits newcomer and restores original visibility/collision")
 check(party.participants["42"].pos==before.position,"guest admission preserves original return position")
 party.receive_state({},{});check(visitor.global_position==before.position,"guest stop after admission restores original return position")
 visitor.free();main.free();await frames(1)
 print("SPECTATOR81_RESULT checks=",checks," failures=",failures)
 quit(failures)
