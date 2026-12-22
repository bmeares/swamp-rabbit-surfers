extends "res://../tools/check_b88_movement.gd"
func apex(held_frames: int,mode_value: String,party_jump:=true) -> float:
 await place(Vector3(-20,.03,20),mode_value)
 rider._party_jump_hold=0
 rider.party_stats={"hop_scale":1.0,"speed":8.0,"accel":20.0,"turn":180.0,"hops":0} if party_jump else {}
 var start_y:=rider.position.y
 var high:=start_y
 Input.action_press(rider._act("jump"))
 for i in 90:
  if i==held_frames:Input.action_release(rider._act("jump"))
  await step()
  high=maxf(high,rider.position.y)
 release()
 Input.action_release(rider._act("jump"))
 return high-start_y
func run():
 for node in root.get_children():node.process_mode=Node.PROCESS_MODE_DISABLED
 box(Vector3(200,1,200),Vector3(0,-.5,0))
 rider=load("res://player/player.gd").new();rider.name="1";root.add_child(rider);rider.set_physics_process(false)
 for mode_value in ["walk","ebike","bmx","scooter"]:
  var tap:=await apex(1,mode_value)
  var medium:=await apex(8,mode_value)
  var hold:=await apex(25,mode_value)
  print("JUMP90_APEX ",mode_value," ",tap," ",medium," ",hold)
  check(tap>.15 and medium>tap+.1 and hold>medium+.1,mode_value+" actual tap/medium/hold heights increase")
  check(hold>1.55 and hold<2.1,mode_value+" full hold preserves ordinary roof-clearing height")
 InputMap.add_action("p2_jump");rider.input_prefix="p2_"
 var pad_tap:=await apex(1,"walk")
 var pad_hold:=await apex(25,"walk")
 check(pad_hold>pad_tap+.8,"second local controller action has the same hold control")
 rider.input_prefix="";InputMap.erase_action("p2_jump")
 var story_tap:=await apex(1,"walk",false)
 var story_hold:=await apex(25,"walk",false)
 # The Controls page teaches tap/hold in solo play too. Check both
 # ends of the range instead of asserting the retired fixed height.
 check(story_tap>.15 and story_tap<.7 and story_hold>1.55 and story_hold<2.1,"Story tap hops a curb and a held jump clears a car")
 rider.party_stats={"bounce_bump":true};rider._party_jump_hold=.3
 rider.trampoline_bounce(18.0)
 check(rider._party_jump_hold==0 and rider.velocity.y>=18,"trampoline impulse clears manual hold control")
 await place(Vector3(-20,.03,20))
 rider.party_stats={"hops":0,"speed":6.8,"accel":25.0,"turn":250.0}
 Input.action_press("jump");await step();Input.action_release("jump")
 rider.dive(Vector2(0,-8))
 check(rider._party_jump_hold==0,"dive takes impulse ownership from the previous held jump")
 for i in 100:
  await step()
  if rider._dive_floor_time>=.12:break
 Input.action_press("jump");await step();Input.action_release("jump")
 var recovery_speed:=rider.velocity.y
 await step()
 print("RECOVERY90 speed=",recovery_speed," next=",rider.velocity.y," dive=",rider._dive_t," hold=",rider._party_jump_hold)
 check(rider._dive_t==0 and recovery_speed>4.5 and rider.velocity.y>recovery_speed-.8,"releasing a recovery tap cannot cut it using an earlier jump hold")
 rider.party_stats={"bounce_bump":true};rider._party_jump_hold=.3;rider._party_jump_takeoff=8
 rider.velocity=Vector3.ZERO;rider.party_bump(Vector2.RIGHT*6,5)
 check(rider._party_jump_hold==0 and rider.velocity.y>=5,"authoritative air bump takes impulse ownership from manual hold")
 release();rider.free();quit(int(failures>0))
