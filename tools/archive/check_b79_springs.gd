extends SceneTree
# ARCHIVED b93: starts delivery_disaster; spring_pad.gd and mayhem_games.gd deleted in b93; see check_b91_bounce (trampolines)
var failures:=0
func _initialize(): call_deferred("run")
func check(value: bool,label: String):
 print("SPRINGS ","PASS " if value else "FAIL ",label)
 if not value: failures+=1
func run():
 for node in root.get_children(): node.process_mode=Node.PROCESS_MODE_DISABLED
 var fx=load("res://../tools/party_bots_fixture.gd")
 var world=fx.World.new(); world.name="Main"; root.add_child(world); current_scene=world
 var rider=fx.Human.new(); rider.name="1"; world.players.add_child(rider)
 var party=load("res://party/competition.gd").new(); party.name="Party"; party.main=world; world.party=party; world.add_child(party); party.set_physics_process(false)
 check(party.start_round("delivery_disaster","unity",{"participants":[{"type":"human","id":"1"}]}),"physical spring round starts")
 var pads: Array=[]
 for child in party._world.get_children():
  if child.get_script() and child.get_script().resource_path=="res://party/spring_pad.gd": pads.append(child); child.set_physics_process(false)
 check(pads.size()>=2,"round includes multiple real spring toys")
 var pad: Node3D=pads[0]
 rider.position=pad.global_position+Vector3.UP*.3; rider.velocity=Vector3(0,-2,0)
 pad._physics_process(.016)
 check(rider.velocity.y<0,"countdown cannot bounce players")
 party.state.phase="playing"; party._prepare(); pad._physics_process(.016)
 check(is_equal_approx(rider.velocity.y,pad.strength) and rider.air_hops_used==0,"spring gives owner actual upward velocity and refreshes hops")
 rider.velocity.y=-1; pad._physics_process(.016)
 check(rider.velocity.y==-1,"same rider spring cooldown prevents repeated launches")
 party._clock+=.7; party.state.circuit_paused=true; pad._physics_process(.016)
 check(rider.velocity.y==-1,"paused spring cannot launch players")
 party.state.circuit_paused=false; party.state.roster["1"].eliminated=true; pad._physics_process(.016)
 check(rider.velocity.y==-1,"eliminated players cannot use normal springs")
 party.state.roster["1"].eliminated=false; rider.toybox_holder="someone"; pad._physics_process(.016)
 check(rider.velocity.y==-1,"carried players do not get conflicting spring forces")
 rider.toybox_holder=""; rider.position+=Vector3.RIGHT*8
 var box: Node=party.toybox()
 var cargo: RigidBody3D=box.spawn_prop("spring_cargo","crate",pad.global_position+Vector3.UP*.9,{"mass":2.0})
 cargo.linear_velocity=Vector3(0,-2,0)
 await physics_frame; await physics_frame
 pad._physics_process(.016)
 await physics_frame; await physics_frame
 check(cargo.linear_velocity.y>7,"spring impulse launches a real loose rigid body")
 var maximum:=cargo.position.y
 for index in 24:
  await physics_frame
  maximum=maxf(maximum,cargo.position.y)
 check(maximum>pad.global_position.y+3,"launched cargo follows a real upward arc")
 party.stop_round(); await process_frame
 check(not is_instance_valid(pad) and not is_instance_valid(cargo),"round teardown removes spring colliders and loose cargo")
 world.queue_free(); await process_frame
 print("SPRINGS_RESULT failures=",failures); quit(failures)
