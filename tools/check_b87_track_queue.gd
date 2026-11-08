extends SceneTree
const TRACK=preload("res://party/race_track.gd")
const LEASE=preload("res://party/race_track_lease.gd")
const WARMUP=preload("res://world/pipeline_warmup.gd")
class Party extends Node3D:
 var main: Node
 func _ground(at: Vector2)->Vector3:return Vector3(at.x,1.2,at.y)
var checks:=0
var failures:=0
func _initialize():call_deferred("run")
func check(value: bool,label: String):checks+=1;failures+=int(not value);print("RACE87_QUEUE ","PASS " if value else "FAIL ",label)
func drain(lease: Node,deadline_ms:=12000):
 var deadline:=Time.get_ticks_msec()+deadline_ms
 while lease.busy() and Time.get_ticks_msec()<deadline:lease.flush(2500);await process_frame
 check(not lease.busy(),"bounded queue and required retry cursor finish before deadline")
func prop(world: Node,mesh: Mesh,at: Vector3) -> MeshInstance3D:
 var node:=MeshInstance3D.new();node.mesh=mesh;node.position=at;world.add_child(node);return node
func run():
 var party:=Party.new();party.main=Node3D.new();root.add_child(party.main);root.add_child(party)
 var track:=TRACK.new();root.add_child(track);track.setup(TRACK.profile(party,"unity"))
 var at: Vector3=track.center[20]+Vector3.UP*.7;var box:=BoxMesh.new();box.size=Vector3(.8,1,.8)
 var world:=Node3D.new();root.add_child(world)
 for i in 7000:prop(world,box,Vector3(10000+i%100,at.y,10000+floorf(i/100)))
 var empty:=MultiMeshInstance3D.new();empty.position=Vector3(10000,at.y,10000)
 var empty_resource:=MultiMesh.new();empty_resource.transform_format=MultiMesh.TRANSFORM_3D;empty_resource.mesh=box;empty.multimesh=empty_resource;world.add_child(empty)
 var relevant:=prop(world,box,at)
 var lease:=LEASE.new();root.add_child(lease);var began:=Time.get_ticks_usec();lease.setup(track,world);await drain(lease)
 check(not relevant.visible and lease.stats.queue_max<10,"7000 unrelated city meshes never occupy the relevant queue")
 check(int(lease.stats.prefiltered)>=7000 and lease.stats.queue_overflow==0,"large full-game-sized tree is spatially filtered without overflow")
 await create_timer(.6).timeout
 check(lease.stats.retry_scanned==0 and lease.stats.retry_passes==0 and lease._unresolved.size()==1,"permanently empty far MultiMesh retries only itself without repeated whole-World DFS")
 var late:=MeshInstance3D.new();world.add_child(late)
 for frame in 4:await process_frame
 late.position=at;late.mesh=box
 var deadline:=Time.get_ticks_msec()+5000
 while late.visible and Time.get_ticks_msec()<deadline:lease.flush(2500);await process_frame
 check(not late.visible and lease.stats.retry_scanned==0,"late mesh assignment is retried from its weakref without traversing unrelated city nodes")
 var holder:=Node3D.new();world.add_child(holder);var moved:=MeshInstance3D.new();holder.add_child(moved);moved.mesh=box;holder.position=at
 for frame in 3:await process_frame
 await drain(lease)
 check(not moved.visible,"deferred candidate test uses final parent transform and assigned resource")
 var cancelled:=MeshInstance3D.new();world.add_child(cancelled);lease.restore();cancelled.mesh=box;cancelled.position=at
 for frame in 3:await process_frame
 check(cancelled.visible and not cancelled.has_meta(LEASE.VISUAL_KEY),"stop cancels deferred node-added work by lease generation")
 check(relevant.visible and late.visible and moved.visible,"queue fix preserves exact visibility restoration")
 print("RACE87_QUEUE_CITYLIKE usec=",Time.get_ticks_usec()-began," stats=",lease.stats)
 lease.free();world.free()
 # Exercise genuine relevant backpressure separately: no candidate may be lost.
 var crowded:=Node3D.new();root.add_child(crowded);var count:=LEASE.MAX_PENDING+129
 for i in count:prop(crowded,box,at)
 var backlog:=LEASE.new();root.add_child(backlog);backlog.set_process(false);backlog.setup(track,crowded)
 var urgent:=prop(crowded,box,at);backlog._queue(urgent)
 await drain(backlog)
 var hidden:=0
 for node in crowded.get_children():hidden+=int(not node.visible)
 check(hidden==count+1,"all relevant models including a late arrival survive genuine backpressure")
 check(int(backlog.stats.queue_max)<=LEASE.MAX_PENDING and int(backlog.stats.queue_overflow)>0,"pending queue stays bounded and reports only genuine candidate backpressure")
 check(int(backlog.stats.retry_passes)>0,"bounded tree cursor completes retry rather than dropping overflowed candidates")
 backlog.restore();var restored:=true
 for node in crowded.get_children():restored=restored and node.visible and node.mesh==box
 check(restored,"every backpressured model restores its original visibility and mesh")
 print("RACE87_QUEUE_BACKPRESSURE stats=",backlog.stats)
 backlog.free();crowded.free()
 # Rare unresolved-pool overflow keeps bounded memory and eventually finds
 # a relevant model whose resource appears outside the bounded weakref pool.
 var overflow_world:=Node3D.new();root.add_child(overflow_world);var overflow_node: MeshInstance3D
 for i in LEASE.MAX_UNRESOLVED+1:
  overflow_node=MeshInstance3D.new();overflow_node.position=at;overflow_world.add_child(overflow_node)
 var fallback:=LEASE.new();root.add_child(fallback);fallback.setup(track,overflow_world)
 overflow_node.mesh=box;deadline=Time.get_ticks_msec()+5000
 while overflow_node.visible and Time.get_ticks_msec()<deadline:fallback.flush(2500);await process_frame
 check(not overflow_node.visible and fallback.stats.unresolved_max==LEASE.MAX_UNRESOLVED,"rare unresolved-pool overflow remains bounded and eventually leases an unpooled late model")
 check(fallback.stats.retry_scanned>0 and fallback.stats.unresolved_overflow>0,"global fallback is reserved for genuine bounded-pool overflow")
 fallback.restore();check(overflow_node.visible and fallback._unresolved.is_empty(),"stop clears unresolved references and restores overflow fallback models")
 fallback.free();overflow_world.free()
 # Actual covered warmup/lease interaction: the warmup's temporary false value
 # must neither suppress a candidate nor overwrite the road's prop lease.
 var scene:=Node3D.new();root.add_child(scene);var warm_prop:=prop(scene,box,at);var saved: Array=[]
 WARMUP._isolate_node(warm_prop,saved)
 check(not warm_prop.visible and warm_prop.get_meta("party_warmup_visible",false),"real warmup records temporary visibility while isolating geometry")
 var warm_lease:=LEASE.new();root.add_child(warm_lease);warm_lease.setup(track,scene);await drain(warm_lease)
 check(warm_prop.get_meta(LEASE.VISUAL_KEY,{}).get("kind","")=="hide","temporarily isolated geometry is still considered for a race lease")
 WARMUP._restore_geometry(saved)
 check(not warm_prop.visible and not warm_prop.has_meta("party_warmup_visible"),"warmup restore preserves live race hide and clears temporary metadata")
 warm_lease.restore();check(warm_prop.visible,"round cleanup restores the pre-warmup original visibility")
 warm_lease.free();scene.free()
 var late_scene:=Node3D.new();root.add_child(late_scene)
 var late_lease:=LEASE.new();root.add_child(late_lease);late_lease.setup(track,late_scene);late_lease.set_process(false)
 var instances:=MultiMeshInstance3D.new();late_scene.add_child(instances)
 await process_frame
 var aggregate:=MultiMesh.new();aggregate.transform_format=MultiMesh.TRANSFORM_3D;aggregate.mesh=box;aggregate.instance_count=1;aggregate.set_instance_transform(0,Transform3D(Basis.IDENTITY,at));instances.multimesh=aggregate
 for frame in 3:await process_frame
 check(late_lease._pending_ids.has(instances.get_instance_id()),"late MultiMesh and mesh resource assignments enter the deferred candidate queue")
 var abandoned:=MeshInstance3D.new();late_scene.add_child(abandoned);late_lease.free();abandoned.mesh=box;abandoned.position=at
 for frame in 3:await process_frame
 check(abandoned.visible and not abandoned.has_meta(LEASE.VISUAL_KEY),"freed lease cannot resume deferred resource work into the next scene")
 late_scene.free();track.free();party.main.free();party.free();await process_frame
 print("RACE87_QUEUE_RESULT checks=",checks," failures=",failures);quit(int(failures>0))
