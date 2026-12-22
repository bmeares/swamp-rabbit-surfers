extends Node
# A temporary sports closure changes only encroaching foliage instances. The
# exact original buffers return when the event exits, including late streams.
var world: Node
var area:=Rect2()
var entries: Dictionary={}
var hidden_instances:=0
var _connected:=false
var minimum_height:=.75
func setup(source: Node,footprint: Rect2,include_low_foliage:=false):
 world=source; area=footprint; minimum_height=0.0 if include_low_foliage else .75
 if not is_instance_valid(world): return
 for visual in world.find_children("nature_*","MultiMeshInstance3D",true,false): consider(visual)
 if not get_tree().node_added.is_connected(_node_added): get_tree().node_added.connect(_node_added); _connected=true
func _node_added(node: Node):
 if node is MultiMeshInstance3D and str(node.name).begins_with("nature_"): call_deferred("_streamed",weakref(node))
func _streamed(reference: WeakRef):
 var node: Node=reference.get_ref()
 if is_instance_valid(node): consider(node)
func filtered_buffer(buffer: PackedFloat32Array,count: int,stride: int,bounds: AABB,to_world: Transform3D) -> Dictionary:
 var out:=buffer.duplicate(); var hidden:=0
 if buffer.size()<count*stride or bounds.size.y<minimum_height: return {"buffer":out,"hidden":hidden}
 for index in count:
  var offset:=index*stride
  var basis:=Basis(Vector3(buffer[offset],buffer[offset+4],buffer[offset+8]),Vector3(buffer[offset+1],buffer[offset+5],buffer[offset+9]),Vector3(buffer[offset+2],buffer[offset+6],buffer[offset+10]))
  if basis.determinant()==0: continue
  var origin:=Vector3(buffer[offset+3],buffer[offset+7],buffer[offset+11])
  var box: AABB=(to_world*Transform3D(basis,origin))*bounds
  if not area.intersects(Rect2(Vector2(box.position.x,box.position.z),Vector2(box.size.x,box.size.z))): continue
  for part in [0,1,2,4,5,6,8,9,10]: out[offset+part]=0
  out[offset+7]=-4096
  hidden+=1
 return {"buffer":out,"hidden":hidden}
func consider(node: Node):
 if not is_instance_valid(world) or not is_instance_valid(node) or not world.is_ancestor_of(node) or not node is MultiMeshInstance3D: return
 var visual: MultiMeshInstance3D=node; var mm:=visual.multimesh
 if not is_instance_valid(mm) or not is_instance_valid(mm.mesh) or entries.has(mm.get_instance_id()): return
 var original:=preload("res://world/world_builder.gd").instances_of(visual)
 if original.is_empty(): return # The headless dummy renderer has no instance buffer.
 var stride:=12+(4 if mm.use_colors else 0)+(4 if mm.use_custom_data else 0)
 var result:=filtered_buffer(original,mm.instance_count,stride,mm.mesh.get_aabb(),visual.global_transform)
 if int(result.hidden)==0: return
 entries[mm.get_instance_id()]={"visual":weakref(visual),"resource":mm,"original":original,"hidden":int(result.hidden)}
 mm.buffer=result.buffer; hidden_instances+=int(result.hidden)
func restore():
 if _connected and is_inside_tree() and get_tree().node_added.is_connected(_node_added): get_tree().node_added.disconnect(_node_added)
 _connected=false
 for entry in entries.values():
  var visual: Node=entry.visual.get_ref()
  if is_instance_valid(visual) and visual.multimesh==entry.resource: entry.resource.buffer=entry.original
 entries.clear()
func _exit_tree(): restore()
