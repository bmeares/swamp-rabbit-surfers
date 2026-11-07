extends SceneTree
var failures:=0
var world: Node3D
var party: Node
var toys: Node
func _initialize(): call_deferred("run")
func check(ok: bool,label: String):
 print("TOYBOX ","PASS " if ok else "FAIL ",label)
 if not ok: failures+=1
func wait_physics(frames: int):
 for index in frames: await physics_frame
func run():
 for child in root.get_children(): child.process_mode=Node.PROCESS_MODE_DISABLED
 var fx=load("res://../tools/physics_toybox_fixture.gd")
 world=fx.World.new(); world.name="Main"; root.add_child(world); current_scene=world; fx.new().floor_at(world)
 for index in 2:
  var rider=fx.Human.new(); rider.name=str(index+1); world.players.add_child(rider); rider.set_physics_process(true); rider.simulate=true
  rider.set_multiplayer_authority(1)
  rider.position=Vector3(index*1.8,0,0)
 party=fx.Party.new(); party.name="Party"; party.main=world; world.party=party; world.add_child(party)
 party.state.roster={"1":{"eliminated":false},"2":{"eliminated":false}}
 toys=party.toybox()
 var actor: Node3D=world.players.get_node("1"); var victim: Node3D=world.players.get_node("2")
 var ball: RigidBody3D=toys.spawn_prop("ball","ball",Vector3(0,5,-1),{"radius":1.0,"mass":2.0,"bounce":.8,"color":Color.GREEN})
 check(ball is RigidBody3D and ball.mass==2 and ball.get_child(1).shape.radius==1,"configured props use real sized rigid bodies")
 await wait_physics(24)
 check(ball.position.y<4.5 and ball.linear_velocity.y< -1,"host prop falls under real gravity")
 await wait_physics(42)
 check(ball.position.y>1.3,"physical ball bounces against real floor")
 toys.reset_prop("ball",Vector3(0,1,-1.4)); await wait_physics(1)
 check(toys.grab_prop("1","ball"),"nearby live rider picks up prop")
 await wait_physics(2)
 check(toys.held_prop("1")=="ball" and ball.freeze,"held body follows fixed carry anchor")
 check(not toys.grab_prop("2","ball"),"fresh catch prevents immediate stealing")
 party.state.elapsed+=1.0
 check(toys.grab_prop("2","ball"),"nearby rival steals after catch immunity")
 check(toys.held_prop("1")=="" and toys.held_prop("2")=="ball","steal detaches old holder atomically")
 check(not ball.get_collision_exceptions().has(actor) and ball.get_collision_exceptions().has(victim),"steal replaces collision exception instead of accumulating old holders")
 toys.release("2",true,Vector3.FORWARD)
 var before:=ball.position
 await wait_physics(6)
 check(ball.position.z<before.z-.8 and ball.linear_velocity.length()>5,"throw velocity persists through real physics frames")
 check(toys.prop_state("ball").last_thrower=="2","last thrower retained for scoring")
 var cargo: RigidBody3D=toys.spawn_prop("cargo","parcel",Vector3(8,12,0),{"fragile":true,"durability":4,"color":Color.CORAL})
 await wait_physics(100)
 check(toys.prop_state("cargo").broken and toys.prop_state("cargo").damage>=4 and cargo.freeze,"real floor collision breaks fragile cargo")
 check(absf(cargo.position.x-8)<.2,"broken cargo keeps its collision position")
 actor.toybox_effect("",Vector3.ZERO,0); actor.position=Vector3.ZERO; actor.velocity=Vector3.ZERO
 victim.position=Vector3(0,0,-6); toys.reset_prop("ball",Vector3(0,1.1,-1.2))
 check(toys.grab_prop("1","ball"),"throwable prop can be readied for a physical player impact")
 await wait_physics(2); toys.release("1",true,Vector3.FORWARD)
 await wait_physics(35)
 var hit:=false
 for event in party.state.toybox.events:
  if event.kind=="prop_hit" and event.target=="2": hit=true
 check(hit,"real thrown body contact launches a rider and records actor credit")
 party.state.elapsed+=3.2
 toys.reset_prop("ball",Vector3(20,1,20)); victim.position=Vector3(1.4,0,0)
 check(toys.grab_player("1","2"),"host grabs nearby player")
 await wait_physics(12)
 check(victim.toybox_holder=="1" and victim.position.distance_to(actor.position)<2.2,"owner moves held capsule toward carrier")
 check(toys.action("2","escape"),"held rider can escape with bound action")
 check(victim.toybox_holder=="" and toys.held_player("1")=="","escape clears both hold references")
 check(not toys.grab_player("1","2"),"escaped player has regrab immunity")
 party.state.elapsed+=3.2; victim.position=Vector3(1.3,0,0)
 check(toys.grab_player("1","2"),"player can be grabbed after immunity")
 party.state.elapsed+=2.0; toys.tick(.016)
 check(victim.toybox_holder=="" and toys.held_player("1")=="","maximum hold time always frees carried player")
 party.state.elapsed+=3.2; victim.position=Vector3(1.3,0,0)
 check(toys.grab_player("1","2"),"player hold available again")
 await wait_physics(10); toys.release("1",true,Vector3.FORWARD)
 var launch:=victim.position
 await wait_physics(10)
 check(victim.position.z<launch.z-.7 and victim.velocity.z< -5 and victim._toybox_throw_t>0,"player throw remains ballistic across owner physics frames")
 check(not toys.grab_player("1","2"),"thrown player cannot be stun locked")
 await wait_physics(65)
 check(victim._toybox_throw_t<=0,"thrown rider regains normal movement")
 var pause_at:=ball.position
 party.state.phase="countdown"; toys.tick(.016); await wait_physics(3)
 check(not toys.action("1","grab") and ball.freeze,"countdown rejects actions and freezes props")
 check(ball.position.distance_to(pause_at)<.01,"freezing a live prop preserves its world position")
 party.state.phase="results"; toys.tick(.016)
 check(not toys.grab_prop("1","ball",true) and not toys.impulse_prop("ball",Vector3.ONE*20),"result screens reject forced pickup and impulses")
 party.state.phase="playing"; party.state.circuit_paused=true; toys.tick(.016)
 check(not toys.action("1","grab") and ball.freeze,"host pause rejects actions and freezes props")
 party.state.circuit_paused=false; toys.tick(.016)
 check(not toys.grab_or_throw("1",Vector3(NAN,0,0)),"nonfinite direct aim rejected")
 party.state.roster["1"].eliminated=true; actor.party_locked=true
 check(not toys.grab_or_throw("1") and not toys.grab_prop("1","ball",true),"eliminated players cannot use normal props")
 check(toys.ghost_action("1",Vector3.FORWARD),"eliminated rider gets limited ghost projectile")
 check(not toys.ghost_action("1",Vector3.FORWARD),"ghost cooldown prevents spam")
 check(not toys.ghost_action("2",Vector3.FORWARD),"active players cannot request ghost powers")
 for index in 5:
  party.state.elapsed+=GHOST_COOLDOWN_FOR_TEST
  toys.ghost_action("1",Vector3.FORWARD)
 var ghosts:=0
 for row in party.state.toybox.props.values():
  if row.kind=="mischief": ghosts+=1
 check(ghosts<=4,"ghost projectiles have hard concurrent cap")
 actor.party_stats={"speed":10}; actor.party_locked=false; party.state.roster["1"].eliminated=false
 check(is_equal_approx(actor.gravity_acceleration(),9.8),"default Party gravity matches exploration")
 party.venue_scale=.38; toys.tick(.016)
 check(is_equal_approx(actor.gravity_acceleration(),9.8*.38) and is_equal_approx(ball.gravity_scale,.38),"Moon gravity affects players and rigid props together")
 actor.toybox_effect("",Vector3(0,4,0),.8); actor._toybox_drive(.1)
 check(actor.velocity.y>3.6,"Moon player throws keep reduced ballistic gravity")
 actor.toybox_effect("",Vector3.ZERO,0); actor.party_stats={}
 check(is_equal_approx(actor.gravity_acceleration(),9.8),"leaving Party restores exploration gravity")
 party.venue_scale=1
 for index in 50: toys.spawn_prop("cap_"+str(index),"crate",Vector3(index,2,8))
 check(party.state.toybox.props.size()<=32,"prop count bounded")
 toys.reset()
 check(toys.held_player("1")=="" and toys.held_prop("1")=="" and victim.toybox_holder=="" and victim._toybox_throw_t==0,"round reset removes holds and lingering owner effects")
 await process_frame
 check(toys.get_child_count()==0,"round reset frees all real prop bodies")
 world.queue_free(); await process_frame
 print("TOYBOX_RESULT failures=",failures); quit(failures)
const GHOST_COOLDOWN_FOR_TEST:=5.6
