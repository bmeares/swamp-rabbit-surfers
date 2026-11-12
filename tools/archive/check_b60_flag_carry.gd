extends SceneTree
# ARCHIVED b93: starts the unreachable ctf kind; see check_b88_soccer (the remaining team sport)
var failures:=0
func check(condition: bool, detail: String):
 print("FLAG_CARRY ","PASS " if condition else "FAIL ",detail)
 if not condition: failures+=1
func _initialize(): call_deferred("run")
func run():
 var PLAYER=load("res://player/player.gd")
 var FIXTURE=load("res://../tools/party_bots_fixture.gd")
 for child in root.get_children(): child.process_mode=Node.PROCESS_MODE_DISABLED
 var main=FIXTURE.World.new(); main.name="Main"; root.add_child(main)
 var rider=PLAYER.new(); rider.name="1"; main.players.add_child(rider); rider.set_physics_process(false)
 var party=load("res://party/competition.gd").new(); party.name="Party"; party.main=main; main.add_child(party); party.set_physics_process(false)
 party.start_round("ctf","unity",{"participants":[{"type":"human","id":"1"},{"type":"open"}]})
 party.state.phase="playing"
 var module=party._game_module()
 var flag: Node3D=module.flags[1]
 party.state.team_game.flags[1].carrier="1"
 party.state.team_game.flags[1].home=false
 for body in ["male","female"]:
  rider.appearance=PLAYER.normalize({"build":body}); rider.mode="walk"; rider._build_visual()
  var sk: Skeleton3D=rider.rider_skel
  for clip in ["motion/walk","motion/run","motion/sprint"]:
   var clear:=true; var grip_error:=0.0
   var animation: Animation=rider.rider_anim.get_animation(clip)
   rider.rider_anim.play(clip)
   for yaw in [0.0,PI/2,PI,-PI/2]:
    rider.rotation.y=yaw
    for frame in 33:
     rider.rider_anim.seek(animation.length*frame/33.0,true)
     rider.rider_anim.advance(0)
     sk.force_update_all_bone_transforms()
     module.sync_visuals()
     var pole: Vector3=rider.to_local(flag.global_position)
     var grip:=pole+Vector3.UP*.84
     var hand: Vector3=rider.to_local(sk.to_global(sk.get_bone_global_pose(sk.find_bone("hand.L")).origin))
     if hand.x<0: hand=rider.to_local(sk.to_global(sk.get_bone_global_pose(sk.find_bone("hand.R")).origin))
     grip_error=maxf(grip_error,grip.distance_to(hand))
     var cloth:=AABB(pole+Vector3(.0035,1.19,-.021),Vector3(.665,.42,.042))
     for entry in [["hips",.23],["spine",.27],["neck",.15],["head",.25]]:
      var joint: Vector3=rider.to_local(sk.to_global(sk.get_bone_global_pose(sk.find_bone(entry[0])).origin))
      var nearest:=Vector3(clampf(joint.x,cloth.position.x,cloth.end.x),clampf(joint.y,cloth.position.y,cloth.end.y),clampf(joint.z,cloth.position.z,cloth.end.z))
      if nearest.distance_to(joint)<=float(entry[1]): clear=false
      # Pole clearance against torso and head even while the arm swings.
      if Vector2(pole.x-joint.x,pole.z-joint.z).length()<=float(entry[1])+.046: clear=false
   check(clear,body+" "+clip+" pole and cloth clear torso/head across 132 poses")
   check(grip_error<.36,body+" "+clip+" pole grip follows wrist within arm reach (%0.3fm)"%grip_error)
 rider.mode="bike"; rider._build_visual(); rider.rider_anim.play("pedal"); rider.rider_anim.advance(0)
 module.sync_visuals()
 var bike_at: Vector3=rider.to_local(flag.global_position)
 check(absf(bike_at.x-.58)<.001 and bike_at.y>-.5 and bike_at.y<1.5,"mounted flag stays beside raised riding pose (%s)"%bike_at)
 party.state.team_game.flags[1]=module._flag(1); module.sync_visuals()
 check(flag.scale==Vector3.ONE,"returned flag restores full-size home pole")
 party.stop_round(); main.free(); await process_frame
 print("FLAG_CARRY DONE failures=",failures); quit(1 if failures else 0)
