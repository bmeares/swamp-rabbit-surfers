extends SceneTree
# Actual WebTerrain generators + the exact staged lease, with no renderer/GPU.
const TRACK=preload("res://party/race_track.gd")
const NATIVE=preload("res://party/race_track_lease.gd")
const WEB=preload("res://web/web_terrain.gd")
var checks:=0
var failures:=0
class Ground extends Node3D:
 var px:=4.0
 var _aer_ready:=false
 var origin:=Vector2(-20000,-20000)
 const FAR_COL=[Color("7c8a44")]
 const AERIAL_FAR_K:=.6
 const FAR_END:=3600.0
 func height(x:float,z:float)->float:return x*.1+z*.02
 func _base_height(x:float,z:float)->float:return height(x,z)
 func _ctl_blob(_loc:Vector2i)->PackedByteArray:return PackedByteArray()
class World extends Node3D:
 var terrain:Node
 func ground_y(at:Vector2,_trail:=false,_fallback:=true,_near:=NAN)->float:return terrain.height(at.x,at.y)
class Party extends Node3D:
 var main:Node
 func _ground(at:Vector2)->Vector3:return Vector3(at.x,main.get_node("World").ground_y(at)+1.2,at.y)
func check(ok:bool,label:String):
 checks+=1
 if not ok:failures+=1;push_error(label)
 else:print("PASS ",label)
func _initialize():call_deferred("run")
func drain(lease:Node):
 var deadline:=Time.get_ticks_msec()+5000
 while lease.busy() and Time.get_ticks_msec()<deadline:lease.flush(2500);await process_frame
 check(not lease.busy(),"bounded lease worker completes")
func run():
 for child in root.get_children():child.process_mode=Node.PROCESS_MODE_DISABLED
 var script_path:="res://../build/b87-web-godot/_stage/party/race_track_lease.gd"
 for arg:String in OS.get_cmdline_user_args():
  if arg.begins_with("--web-lease="):script_path=arg.trim_prefix("--web-lease=")
 var variant:Script=load(script_path)
 check(variant!=null,"exact generated Web lease loads")
 if variant==null:quit(1);return
 var main:=Node3D.new();root.add_child(main)
 var party:=Party.new();party.main=main;main.add_child(party)
 var world:=World.new();world.name="World";main.add_child(world)
 var terrain:=Ground.new();terrain.name="Terrain";world.add_child(terrain);world.terrain=terrain
 var web:=WEB.new();terrain.add_child(web);web.T=terrain;web.name="WebTerrain";web._mat=StandardMaterial3D.new()
 var track:=TRACK.new();main.add_child(track);track.setup(TRACK.profile(party,"unity"))
 var at:Vector3=track.center[0];var key:=Vector2i(floori(at.x/256),floori(at.z/256));var out:Dictionary={}
 web._job(0,key,true,[],out);web._apply(0,key,true,out)
 var node:MeshInstance3D=web._chunks[key].mi;var original:Mesh=node.mesh
 var body:StaticBody3D=web._chunks[key].body
 var collider:CollisionShape3D=body.get_child(0);var original_shape:Shape3D=collider.shape
 var original_data:PackedFloat32Array=collider.shape.map_data
 var original_layer:=body.collision_layer;var original_mask:=body.collision_mask
 var baseline:=NATIVE.new();main.add_child(baseline);baseline.setup(track,world);await drain(baseline)
 check(node.mesh!=original and baseline.stats.triangles_removed>0,"control reproduces actual streamed ground clipping")
 baseline.restore();baseline.free()
 check(node.mesh==original,"control cleanup restores the exact original terrain")
 var prop:=MeshInstance3D.new();prop.name="WebTerrain_named_ordinary_prop";prop.mesh=BoxMesh.new();world.add_child(prop);prop.global_position=at+Vector3.UP*.7
 var lease:Node=variant.new();main.add_child(lease);lease.setup(track,world);await drain(lease)
 check(node.mesh==original and node.visible and not node.has_meta(NATIVE.VISUAL_KEY),"Web near ground remains intact and visible")
 check(not prop.visible and prop.has_meta(NATIVE.VISUAL_KEY),"ordinary trackside prop still clears despite its terrain-like name")
 check(lease.stats.worker_jobs==0 and lease.pending.is_empty(),"excluded near terrain creates no worker jobs or pending queue")
 var loc:=Vector2i(floori(at.x/1024),floori(at.z/1024));var far_out:Dictionary={}
 web._job(1,loc,false,[],far_out);web._apply(1,loc,false,far_out)
 var far_node:MeshInstance3D=web._far[loc];var far_original:Mesh=far_node.mesh
 var far_visible:=far_node.visible
 await process_frame;await drain(lease)
 check(far_node.mesh==far_original and far_node.visible==far_visible and not far_node.has_meta(NATIVE.VISUAL_KEY),"late streamed far ground retains mesh and visibility")
 var near_out:Dictionary={};web._job(0,key,true,[],near_out);web._apply(0,key,true,near_out)
 var replacement:Mesh=node.mesh
 lease.consider(node);lease._queue(node);await drain(lease)
 check(replacement!=original and node.mesh==replacement and not node.has_meta(NATIVE.VISUAL_KEY),"streamed near replacement survives direct visit and queue")
 check(collider.shape==original_shape and collider.shape.map_data==original_data and body.collision_layer==original_layer and body.collision_mask==original_mask,"terrain collider resource, heights and layers remain unchanged")
 check(node.get_parent().get_parent()==web and far_node.get_parent()==web,"terrain nodes retain original streaming parents")
 lease.restore();lease.free()
 check(node.mesh==replacement and prop.visible and far_node.mesh==far_original,"round exit restores props without overwriting newer terrain")
 # An older common lease may already have cut a resource; the Web variant
 # must rebase it once before protecting ground, even via its queue path.
 var old:=NATIVE.new();main.add_child(old);old.track=track;old.world=world
 var cut:=BoxMesh.new();old._remember(node,"mesh",replacement,cut);node.mesh=cut
 var next:Node=variant.new();main.add_child(next);next.setup(track,world);await drain(next)
 check(node.mesh==replacement and not node.has_meta(NATIVE.VISUAL_KEY),"inherited older cut ground rebases to the original surface")
 var latest:Mesh=replacement.duplicate();node.mesh=latest;old.restore();next.restore()
 check(node.mesh==latest,"superseded/current teardown preserves newest streamed resource")
 main.free();await process_frame
 print("WEB87_TERRAIN_RESULT checks=",checks," failures=",failures);quit(int(failures>0))
