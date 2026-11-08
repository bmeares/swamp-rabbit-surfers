extends SceneTree
# Focused helper CPU microbenchmark; this is NOT a game FPS/hardware score.
# Compare source vs immutable native pack, using the same six actual rigs.
var actors: Array=[]
func _initialize():call_deferred("run")
func run():
 for node in root.get_children():node.process_mode=Node.PROCESS_MODE_DISABLED
 var floor:=StaticBody3D.new();var col:=CollisionShape3D.new();col.shape=BoxShape3D.new();col.shape.size=Vector3(100,1,100);col.position.y=-.5;floor.add_child(col);root.add_child(floor)
 for i in 6:
  var rider: Node3D=load("res://player/player.gd").new();rider.name=str(i+1);rider.coop_index=i+1;root.add_child(rider);rider.party_stats={"hops":3};rider.position=Vector3(i*3,.03,0);actors.append(rider)
 for i in 60:await physics_frame
 var poses: Array=[]
 for rider in actors:
  var pose: Node=load("res://party/physical_ragdoll.gd").find_pose(rider);poses.append(pose)
  rider.set_physics_process(false);pose.set_process(false);pose.set_physics_process(false)
 var results: Array=[]
 for trial in 5:
  var start:=Time.get_ticks_usec()
  for i in 100:
   for pose in poses:pose._physics_process(0)
  var physics:=Time.get_ticks_usec()-start;start=Time.get_ticks_usec()
  for i in 100:
   for pose in poses:pose._process(0)
  var render_time:=Time.get_ticks_usec()-start
  results.append({"six_rigs_physics_us":float(physics)/100,"six_rigs_visual_us":float(render_time)/100})
 print("RAG88_HELPER_PROFILE ",JSON.stringify({"scope":"six real rigs, CPU method cost only; solver/render frame not included","samples":results}))
 for rider in actors:rider.free()
 await process_frame;await process_frame;quit()
