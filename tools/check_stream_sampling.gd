extends SceneTree
var failures:=0
class SlopedWorld extends Node:
	var last_xz:=Vector2.INF
	func ground(xz: Vector2,_under:=false,_lift:=true,_near_y:=NAN) -> Vector3:
		last_xz=xz
		return Vector3(xz.x,xz.x,xz.y)
func check(ok: bool,message: String):
	print("STREAM_SAMPLE ","PASS " if ok else "FAIL ",message)
	if not ok: failures+=1
func _initialize(): call_deferred("run")
func run():
	var stream=load("res://../tools/smoke/mod_stream.gd")
	var world:=SlopedWorld.new()
	var rider:=Node3D.new()
	root.add_child(world)
	root.add_child(rider)
	rider.global_position=Vector3(2,2.3,7)
	var next:=Vector2(10,7)
	check(rider.global_position.y<world.ground(next).y-3.0,"old next-point comparison falsely flags a supported rider on a slope")
	var sample: Dictionary=stream._ground_sample(world,rider)
	check(not sample.below and sample.xz==Vector2(2,7) and world.last_xz==Vector2(2,7),"stream sample reads ground at current rider XZ")
	rider.global_position=Vector3(2,-1.1,7)
	sample=stream._ground_sample(world,rider)
	check(sample.below,"fault-injected rider below current ground still fails unchanged3m threshold")
	rider.global_position=Vector3(2,-0.9,7)
	check(not stream._ground_sample(world,rider).below,"rider within3m allowance remains accepted")
	world.free()
	rider.free()
	print("STREAM_SAMPLE DONE failures=",failures)
	quit(1 if failures else 0)
