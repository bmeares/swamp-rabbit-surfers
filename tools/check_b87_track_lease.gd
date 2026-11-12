extends SceneTree
const TRACK=preload("res://party/race_track.gd")
const LEASE=preload("res://party/race_track_lease.gd")
class Party extends Node3D:
 var main: Node
 func _ground(at: Vector2)->Vector3:return Vector3(at.x,1.2,at.y)
var checks:=0
var failures:=0
func _initialize():call_deferred("run")
func check(value: bool,label: String):checks+=1;failures+=int(not value);print("RACE87_LEASE ","PASS " if value else "FAIL ",label)
func run():
 var party:=Party.new();party.main=Node3D.new();root.add_child(party.main);root.add_child(party)
 var data: Dictionary=TRACK.profile(party,"unity");var track:=TRACK.new();root.add_child(track);track.setup(data)
 var world:=Node3D.new();root.add_child(world)
 var at: Vector3=track.center[20];var direction: Vector3=(track.center[21]-track.center[19]).normalized();var side:=direction.cross(Vector3.UP)
 var prop:=MeshInstance3D.new();var box:=BoxMesh.new();box.size=Vector3(.8,1,.8);prop.mesh=box;world.add_child(prop);prop.position=at+Vector3.UP*.7
 var distant:=MeshInstance3D.new();distant.mesh=box;world.add_child(distant);distant.position=at+side*25
 var actor:=CharacterBody3D.new();actor.collision_layer=5;actor.collision_mask=37;root.add_child(actor)
 var lease:=LEASE.new();root.add_child(lease);lease.setup(track,world);lease.actor(actor);lease.flush(1000000)
 check(not prop.visible and distant.visible,"small encroaching prop hidden while city outside course remains visible")
 check(actor.collision_layer==16384 and actor.collision_mask==16384,"rider owns only dedicated track collision")
 var replacement:=LEASE.new();root.add_child(replacement);replacement.setup(track,world);replacement.actor(actor);replacement.flush(1000000);lease.restore()
 check(not prop.visible and actor.collision_layer==16384 and actor.collision_mask==16384,"superseded lease cannot restore over new round")
 replacement.restore()
 check(prop.visible and distant.visible and prop.mesh==box,"final lease restores exact original city visibility/resource")
 check(actor.collision_layer==5 and actor.collision_mask==37 and not actor.has_meta(LEASE.ACTOR_KEY),"final lease restores original arbitrary actor mask and layer")
 var planar:=PlaneMesh.new();planar.size=Vector2(60,20);var wall:=MeshInstance3D.new();wall.mesh=planar;world.add_child(wall);wall.position=at+Vector3.UP*.6;wall.basis=Basis.looking_at(direction)
 var clipper:=LEASE.new();root.add_child(clipper);clipper.track=track;clipper.world=world;clipper.consider(wall)
 check(wall.mesh!=planar,"combined city mesh clipped into a round-owned copy")
 var in_corridor:=0;var outside:=0
 for surface in wall.mesh.get_surface_count():
  var vertices: PackedVector3Array=wall.mesh.surface_get_arrays(surface)[Mesh.ARRAY_VERTEX]
  for v in vertices:
   var p: Vector3=wall.global_transform*v;var near: Dictionary=track.nearest(Vector2(p.x,p.z))
   if float(near.distance)<5.9:in_corridor+=1
   if float(near.distance)>8:outside+=1
 check(in_corridor==0 and outside>0,"precise clipping clears ribbon and retains surrounding city mesh")
 clipper.restore();check(wall.mesh==planar,"combined mesh exact original pointer restored")
 var f:=PackedFloat32Array([1,0,0,at.x,0,1,0,at.y+1,0,0,1,at.z,1,0,0,at.x+side.x*40,0,1,0,at.y+1,0,0,1,at.z+side.z*40])
 var filtered: Dictionary=clipper.filtered_buffer(f,2,12,AABB(Vector3(-.5,-.5,-.5),Vector3.ONE),Transform3D.IDENTITY)
 check(filtered.hidden==1 and filtered.buffer[0]==0 and filtered.buffer[12]==1 and f[0]==1,"foliage filtering hides only corridor instance without mutating original buffer")
 # b93: tree impostor cards. The mesh is a unit quad at the trunk's foot; the lease must test the card the shader draws
 # (frame_w x frame_h about center_h) plus a canopy margin, hide every LOD batch alike, and restore the exact resource.
 var card_material:=ShaderMaterial.new();card_material.shader=load("res://world/impostor.gdshader")
 card_material.set_shader_parameter("frame_w",12.0);card_material.set_shader_parameter("frame_h",16.0);card_material.set_shader_parameter("center_h",8.0)
 var quad:=QuadMesh.new();quad.size=Vector2.ONE;quad.material=card_material
 var trees:=MultiMesh.new();trees.transform_format=MultiMesh.TRANSFORM_3D;trees.mesh=quad;trees.instance_count=3
 var feet: Array[Vector3]=[at+side*17.0,at+side*21.5,at+side*60.0]  # canopy over the kerb; canopy within the margin; a tree down the block
 for i in 3:trees.set_instance_transform(i,Transform3D(Basis.IDENTITY,feet[i]))
 var grove:=MultiMeshInstance3D.new();grove.name="nature_willow_oak_card_0_0";grove.multimesh=trees;world.add_child(grove)
 var tree_rows:=PackedFloat32Array()
 for foot: Vector3 in feet:tree_rows.append_array(PackedFloat32Array([1,0,0,foot.x,0,1,0,foot.y,0,0,1,foot.z]))
 var as_quads: Dictionary=clipper.filtered_buffer(tree_rows,3,12,quad.get_aabb(),Transform3D.IDENTITY)
 check(as_quads.hidden==0,"the cause: a card's unit-quad box at the trunk never meets the corridor")
 var frames: Array=clipper.card_frames(grove)
 check(frames.size()==1 and frames[0].x==12.0 and frames[0].y==16.0 and frames[0].z==8.0 and clipper.is_tree_batch(grove,frames),"card batch recognised with its shader frame")
 var as_cards: Dictionary=clipper.filtered_buffer(tree_rows,3,12,quad.get_aabb(),Transform3D.IDENTITY,frames,-1,true)
 check(as_cards.hidden==2 and as_cards.buffer[7]==-4096 and as_cards.buffer[19]==-4096 and as_cards.buffer[31]==tree_rows[31] and as_cards.buffer[24]==1,"trees whose canopy reaches the corridor (plus margin) are hidden, the tree down the block stays")
 check(as_cards.buffer[0]>0.0 and as_cards.buffer[0]<.001 and tree_rows[0]==1,"a hidden card keeps an invertible basis and the source buffer is untouched")
 var high_rows:=tree_rows.duplicate();high_rows[7]=at.y-40.0
 check(clipper.filtered_buffer(high_rows,3,12,quad.get_aabb(),Transform3D.IDENTITY,frames,-1,true).hidden==1,"a tree wholly below a raised lane stays")
 var far_frames: Array=[Vector4(1,1,0,.5),Vector4(12,16,8,.5)];var layered:=PackedFloat32Array()
 for i in 2:layered.append_array(PackedFloat32Array([1,0,0,feet[0].x,0,1,0,feet[0].y,0,0,1,feet[0].z,float(i),0,0,0]))
 var by_layer: Dictionary=clipper.filtered_buffer(layered,2,16,quad.get_aabb(),Transform3D.IDENTITY,far_frames,12,true)
 check(by_layer.hidden==1 and by_layer.buffer[7]==feet[0].y and by_layer.buffer[23]==-4096,"far-field cards use their own layer's frame (INSTANCE_CUSTOM.r)")
 if trees.buffer.size()==36:  # a renderer with MultiMesh storage: the whole node path, and the leak proof
  var tree_lease:=LEASE.new();root.add_child(tree_lease);tree_lease.setup(track,world);tree_lease.flush(1000000)
  check(grove.multimesh!=trees and int(tree_lease.stats.get("trees",0))==2 and trees.get_instance_transform(0).origin.is_equal_approx(feet[0]),"race start leases a filtered copy of the tree batch once")
  var began_idle:=Time.get_ticks_usec();for frame in 3:tree_lease._process(.016)
  check(int(tree_lease.stats.get("trees",0))==2 and Time.get_ticks_usec()-began_idle<20000,"no per-frame tree filtering after the start")
  tree_lease.restore()
  var leaked:=0
  for node in world.find_children("*","MultiMeshInstance3D",true,false):
   leaked+=int(node.has_meta(LEASE.VISUAL_KEY))
   for i in node.multimesh.instance_count:leaked+=int(node.multimesh.get_instance_transform(i).origin.y<-4000.0)
  check(grove.multimesh==trees and leaked==0,"race end restores the exact tree batch: no hidden tree leaks into Story")
  tree_lease.free()
 else:print("RACE87_LEASE note: no MultiMesh storage on this renderer; node-path tree checks skipped")
 grove.free()
 # A dense procedural city batch follows the pure-array worker path.
 var detail:=PlaneMesh.new();detail.size=Vector2(60,20);detail.subdivide_width=90;detail.subdivide_depth=30
 var source:=ArrayMesh.new();source.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,detail.surface_get_arrays(0));wall.mesh=source
 var async_lease:=LEASE.new();root.add_child(async_lease);async_lease.setup(track,world);async_lease.consider(wall)
 check(async_lease._task>=0,"large combined city batch starts exactly one independent array worker")
 async_lease.restore();check(wall.mesh==source and not wall.has_meta(LEASE.VISUAL_KEY),"stop during pending worker leaves original mesh and clears ownership")
 var next_lease:=LEASE.new();root.add_child(next_lease);next_lease.setup(track,world)
 var deadline:=Time.get_ticks_msec()+5000
 while next_lease.busy() and Time.get_ticks_msec()<deadline:next_lease.flush(2500);await process_frame
 check(not next_lease.busy() and wall.mesh!=source,"replacement round receives its own clipped mesh after old worker retirement")
 var current: Mesh=wall.mesh
 for frame in 5:await process_frame
 check(wall.mesh==current,"retired previous worker cannot overwrite new round result")
 next_lease.restore();check(wall.mesh==source,"worker-produced mesh restores exact original resource")
 var mutation:=LEASE.new();root.add_child(mutation);mutation.setup(track,world);mutation.consider(wall);mutation.set_process(false)
 var newer:=BoxMesh.new();newer.size=Vector3(40,1,40);wall.mesh=newer
 deadline=Time.get_ticks_msec()+5000
 while mutation._task>=0 and not WorkerThreadPool.is_task_completed(mutation._task) and Time.get_ticks_msec()<deadline:await process_frame
 mutation._finish_job()
 check(wall.mesh==newer and int(mutation.stats.discarded)>0,"changed source pointer rejects worker result instead of applying stale arrays")
 mutation.restore();check(wall.mesh==newer,"discarded job never restores an obsolete source over streamed replacement")
 async_lease.free();next_lease.free();mutation.free()
 # Real Input/physics fixtures cover actor behavior; this fixture proves exact leases.
 check(lease.shapes.is_empty() and replacement.shapes.is_empty(),"city collision shapes are never disabled or rebuilt")
 for bad: Variant in [null,[],"wide",Vector3.ONE]:
  var invalid: Dictionary=data.duplicate(true);invalid.width=bad;check(not TRACK.valid(invalid),"malformed width safely rejected "+str(typeof(bad)))
 var invalid: Dictionary=data.duplicate(true);invalid.center=Array(data.center,TYPE_NIL,"",null);invalid.center[10]="bad";check(not TRACK.valid(invalid),"nonvector future sample rejected before segment distance")
 party.main.free();party.free();world.free();actor.free();lease.free();replacement.free();clipper.free();track.free();await process_frame
 print("RACE87_LEASE_RESULT checks=",checks," failures=",failures);quit(int(failures>0))
