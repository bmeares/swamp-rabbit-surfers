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
 for kind in ["trail_sprint","soccer","baseball","market_relay","manhunt"]:
  box.reset(); party.state.kind=kind
  var ball: RigidBody3D=box.spawn_prop("sports_ball","ball",Vector3(0,1,-1),{"grabbable":true})
  check(is_instance_valid(ball),kind+" still supports host physical props")
  check(not box.grab_player("1","2") and not box.grab_or_throw("1"),kind+" denies universal player grab and prop pickup")
  check(not box.grab_prop("1","sports_ball",true),kind+" denies forced sports ball pickup")
  party.state.roster["1"].eliminated=true
  check(not box.ghost_action("1") and not box.action("1","ghost"),kind+" denies direct ghost action bypass")
  party.state.roster["1"].eliminated=false
 box.reset(); party.state.kind="market_relay"
 var basket: RigidBody3D=box.spawn_prop("market_basket_1","basket",Vector3(0,1,-1),{"hold_seconds":180,"data":{"team":0,"owner":"1"}})
 check(box.grab_prop("1","market_basket_1",true),"Market accepts own-team tagged basket")
 check(is_equal_approx(float(box.prop_state("market_basket_1").held_until)-float(party.state.elapsed),180),"basket holds use configured full event lifetime")
 party.state.elapsed+=9; box.tick(.016)
 check(box.held_prop("1")=="market_basket_1","basket does not silently drop after old eight-second limit")
 box.release("1")
 check(not box.grab_prop("2","market_basket_1",true),"forced pass cannot cross Cup teams")
 box.spawn_prop("wrong_prefix","basket",Vector3(0,1,-1),{"data":{"team":0}})
 box.spawn_prop("market_basket_wrong_kind","crate",Vector3(0,1,-1),{"data":{"team":0}})
 box.spawn_prop("market_basket_bool_team","basket",Vector3(0,1,-1),{"data":{"team":true}})
 check(not box.grab_prop("1","wrong_prefix",true) and not box.grab_prop("1","market_basket_wrong_kind",true) and not box.grab_prop("1","market_basket_bool_team",true),"Market requires basket prefix, kind and exact integer team marker")
 for value in [-99,999,NAN,true]:
  var id: String="market_basket_hold_"+str(value)
  box.spawn_prop(id,"basket",Vector3(8,1,-1),{"hold_seconds":value,"data":{"team":0}})
  var seconds: float=box.prop_state(id).hold_seconds
  check(is_finite(seconds) and seconds>=2 and seconds<=180,"hold duration sanitized for "+str(value))
 box.release("1")
 var victim: CharacterBody3D=world.players.get_node("2"); victim.position=Vector3(0,0,-5)
 box.reset_prop("market_basket_1",victim.position+Vector3.UP*3)
 box.prop_state("market_basket_1").last_thrower="1"; box.prop_state("market_basket_1").thrown_at=party.state.elapsed
 basket.linear_velocity=Vector3.DOWN*7
 var contact:=false
 for index in 32:
  await physics_frame
  contact=contact or basket.get_colliding_bodies().has(victim)
 check(contact,"thrown basket makes real physical contact with another player")
 check(victim.knock_t==0 and victim._toybox_throw_t==0 and victim.toybox_holder=="" and box._state().players.is_empty(),"basket impacts never knock down or seize riders")
 box.release("1"); box.reset(); world.queue_free(); await process_frame
 print("GREENVILLE_CONTROLS_RESULT failures=",failures); quit(failures)
