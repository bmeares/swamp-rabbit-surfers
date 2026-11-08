extends SceneTree
# Buffer math runs headless. A native run additionally proves actual renderer
# resources, late-stream foliage, and exact byte restoration after event exit.
var failures:=0
class BufferResource extends RefCounted:
 var buffer:=PackedFloat32Array()
class FakeVisual extends Node:
 var multimesh: RefCounted
func _initialize(): call_deferred("run")
func check(value: bool,label: String):
 print("SCENERY_LEASE ","PASS " if value else "FAIL ",label)
 if not value: failures+=1
func source_buffer() -> PackedFloat32Array:
 var out:=PackedFloat32Array(); out.resize(80)
 for index in 4:
  var offset:=index*20
  out[offset]=1; out[offset+5]=1; out[offset+10]=1; out[offset+3]=[0.0,5.8,10.0,-20.0][index]
  for i in range(12,20): out[offset+i]=float(index*20+i)/100
 return out
func visual(buffer: PackedFloat32Array) -> MultiMeshInstance3D:
 var node:=MultiMeshInstance3D.new(); node.name="nature_lease_test"
 var mm:=MultiMesh.new(); mm.transform_format=MultiMesh.TRANSFORM_3D; mm.use_colors=true; mm.use_custom_data=true
 var tree:=BoxMesh.new(); tree.size=Vector3(2,8,2); mm.mesh=tree; mm.instance_count=4; mm.buffer=buffer; node.multimesh=mm
 return node
func run():
 var script=load("res://party/scenery_lease.gd"); var lease: Node=script.new()
 lease.area=Rect2(-5,-5,10,10)
 var original:=source_buffer(); var result: Dictionary=lease.filtered_buffer(original,4,20,AABB(Vector3(-1,0,-1),Vector3(2,8,2)),Transform3D.IDENTITY)
 check(result.hidden==2,"clears trunks inside and crowns overhanging the marked pitch only")
 var outside:=true; var attributes:=true
 for index in 4:
  var offset:=index*20
  if index>=2:
   for i in 20: outside=outside and result.buffer[offset+i]==original[offset+i]
  for i in range(12,20): attributes=attributes and result.buffer[offset+i]==original[offset+i]
 check(outside and attributes,"preserves all outside instances, vertex colors, and custom seasonal data exactly")
 check(original==source_buffer(),"filter never mutates saved original bytes")
 var shifted: Dictionary=lease.filtered_buffer(original,4,20,AABB(Vector3(-1,0,-1),Vector3(2,8,2)),Transform3D(Basis.IDENTITY,Vector3(100,0,0)))
 check(shifted.hidden==0 and shifted.buffer==original,"respects world-space transform of streamed MultiMesh cells")
 var grass: Dictionary=lease.filtered_buffer(original,4,20,AABB(Vector3(-1,0,-1),Vector3(2,.25,2)),Transform3D.IDENTITY)
 check(grass.hidden==0,"keeps low native grass and flowers")
 lease.minimum_height=0
 grass=lease.filtered_buffer(original,4,20,AABB(Vector3(-1,0,-1),Vector3(2,.25,2)),Transform3D.IDENTITY)
 check(grass.hidden==2 and grass.buffer[40]==original[40],"mown sports closure opts into clearing low clumps while preserving outside turf")
 var held:=BufferResource.new(); held.buffer=result.buffer; var fake:=FakeVisual.new(); fake.multimesh=held
 lease.entries[1]={"visual":weakref(fake),"resource":held,"original":original}; lease.restore()
 check(held.buffer==original and lease.entries.is_empty(),"event cleanup restores exact saved bytes and clears its lease")
 fake.free(); lease.free()
 var sample:=visual(original); root.add_child(sample); await process_frame
 if sample.multimesh.buffer.size()==original.size():
  sample.get_parent().remove_child(sample)
  var world:=Node3D.new(); root.add_child(world); world.add_child(sample)
  lease=script.new(); root.add_child(lease); lease.setup(world,Rect2(-5,-5,10,10)); await process_frame
  check(lease.hidden_instances==2 and sample.multimesh.buffer!=original,"native renderer hides only two encroaching tree instances")
  var late:=visual(original); late.name="nature_lease_late"; world.add_child(late); await process_frame; await process_frame
  check(lease.hidden_instances==4 and late.multimesh.buffer!=original,"late-stream foliage obeys the same temporary closure")
  lease.queue_free(); await process_frame
  check(sample.multimesh.buffer==original and late.multimesh.buffer==original,"native stage exit restores both original and late-stream trees exactly")
  world.queue_free(); await process_frame
 else:
  print("SCENERY_LEASE renderer integration requires native run; headless buffer algorithm and restoration verified")
  sample.queue_free(); await process_frame
 print("SCENERY_LEASE_RESULT failures=",failures); quit(failures)
