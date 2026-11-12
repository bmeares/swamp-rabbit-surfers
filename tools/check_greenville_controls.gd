extends SceneTree
var failures:=0
func _initialize(): call_deferred("run")
func check(value: bool,label: String):
 print("GREENVILLE_CONTROLS ","PASS " if value else "FAIL ",label)
 if not value: failures+=1
func run():
 for node in root.get_children(): node.process_mode=Node.PROCESS_MODE_DISABLED
 var fx=load("res://../tools/physics_toybox_fixture.gd")
 var world=fx.World.new(); world.name="Main"; root.add_child(world); current_scene=world
 for id in ["1","2"]:
  var rider=fx.Human.new(); rider.name=id; world.players.add_child(rider); rider.set_multiplayer_authority(1); rider.position=Vector3(float(int(id)-1),0,0)
 var party=fx.Party.new(); party.name="Party"; party.main=world; world.party=party; world.add_child(party); party.set_physics_process(false)
 party.state.roster={"1":{"eliminated":false,"team":0},"2":{"eliminated":false,"team":1}}
 var box: Node=party.toybox()
 for kind in ["soccer","baseball","manhunt"]: # b93: the reachable calm events (trail_sprint / market_relay are gone)
  box.reset(); party.state.kind=kind
  var ball: RigidBody3D=box.spawn_prop("sports_ball","ball",Vector3(0,1,-1),{"grabbable":true})
  check(is_instance_valid(ball),kind+" still supports host physical props")
  check(not box.grab_player("1","2") and not box.grab_or_throw("1"),kind+" denies universal player grab and prop pickup")
  check(not box.grab_prop("1","sports_ball",true),kind+" denies forced sports ball pickup")
  party.state.roster["1"].eliminated=true
  check(not box.ghost_action("1") and not box.action("1","ghost"),kind+" denies direct ghost action bypass")
  party.state.roster["1"].eliminated=false
 # b93: the Market Relay own-team basket exception left with that unreachable kind: calm events deny every pickup,
 # and a flying prop still makes physical contact without knocking anyone down.
 box.reset(); party.state.kind="soccer"
 var crate: RigidBody3D=box.spawn_prop("calm_crate","crate",Vector3(0,1,-1),{"data":{"team":0,"owner":"1"}})
 check(not box.grab_prop("1","calm_crate",true) and not box.grab_prop("2","calm_crate",true) and box.held_prop("1")=="","calm events deny even a forced, own-team tagged prop pickup")
 var victim: CharacterBody3D=world.players.get_node("2"); victim.position=Vector3(0,0,-5)
 box.reset_prop("calm_crate",victim.position+Vector3.UP*3)
 box.prop_state("calm_crate").last_thrower="1"; box.prop_state("calm_crate").thrown_at=party.state.elapsed
 crate.linear_velocity=Vector3.DOWN*7
 var contact:=false
 for index in 32:
  await physics_frame
  contact=contact or crate.get_colliding_bodies().has(victim)
 check(contact,"a flying prop makes real physical contact with another player")
 check(victim.knock_t==0 and victim._toybox_throw_t==0 and victim.toybox_holder=="" and box._state().players.is_empty(),"calm-event prop impacts never knock down or seize riders")
 box.release("1"); box.reset(); world.queue_free(); await process_frame
 print("GREENVILLE_CONTROLS_RESULT failures=",failures); quit(failures)
