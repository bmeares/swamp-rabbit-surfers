extends "res://../tools/check_b88_movement.gd"
# Actual ordinary player input and capsule movement, independent of CPU steering.
var turns: Array=[]
func check(ok: bool,label: String):
 checks+=1;failures+=int(not ok);print("CUP90_CONTROLS ","PASS " if ok else "FAIL ",label)
func corner(pace: float,brake: bool,input:=1.0) -> Dictionary:
 await place(Vector3(0,.03,0),"bike")
 rider.party_stats={"racing":true,"race_vehicle":"bike","hops":2,"hop_scale":1.0};rider.speed=pace;rider.velocity=Vector3.FORWARD*pace;rider._steer_s=0
 var start:=rider.position
 Input.action_press("move_left",input)
 if brake:Input.action_press("move_back")
 await step(22);release()
 var result: Dictionary={"start_speed":pace,"brake":brake,"input":input,"yaw":rider.rotation.y,"speed":rider.speed,"distance":rider.position.distance_to(start),"grounded":rider.grounded(),"input_curve":rider._steer_s}
 turns.append(result);print("CUP90_ACTUAL_TURN ",result);return result
func run():
 for node in root.get_children():node.process_mode=Node.PROCESS_MODE_DISABLED
 box(Vector3(200,1,200),Vector3(0,-.5,0))
 rider=load("res://player/player.gd").new();rider.name="1";root.add_child(rider);rider.set_physics_process(false)
 var slow:=await corner(6,false);var fast:=await corner(16,false);var boosted:=await corner(26,false);var braked:=await corner(16,true);var gentle:=await corner(12,false,.25)
 check(float(slow.yaw)>float(fast.yaw)*1.2 and float(fast.yaw)>float(boosted.yaw)*1.15,"owned held input turns more calmly at race and boost speed (b93 arcade grip)")
 check(float(braked.yaw)>float(fast.yaw)*1.15 and float(braked.speed)<float(fast.speed)-4,"owned brake input physically slows and tightens the turn")
 check(float(gentle.yaw)>.03 and float(gentle.yaw)<float(fast.yaw)*.45,"ordinary partial controller input produces a useful gentle curve")
 check(turns.all(func(r):return r.grounded and r.distance>.6 and r.yaw>0 and is_finite(r.yaw)),"every steering sample moves the real grounded capsule continuously")
 var out:="user://cup90-controls.json"
 for arg: String in OS.get_cmdline_user_args():
  if arg.begins_with("--out="):out=arg.trim_prefix("--out=")
 FileAccess.open(out,FileAccess.WRITE).store_string(JSON.stringify({"checks":checks,"failures":failures,"turns":turns},"\t"))
 rider.free();await process_frame;print("CUP90_CONTROLS_RESULT checks=",checks," failures=",failures);quit(int(failures>0))
