extends RefCounted
# Worker entry accepts only copied/pure arrays, transforms and numeric route
# data. No scene, Resource, renderer or owner access is permitted here.
static func _hit(data: Dictionary,box: AABB) -> bool:
 var rect:=Rect2(Vector2(box.position.x,box.position.z),Vector2(box.size.x,box.size.z))
 if not rect.intersects(data.bounds):return false
 var clipped: Rect2=rect.intersection(data.bounds)
 var lo:=Vector2i((clipped.position/data.cell).floor());var hi:=Vector2i((clipped.end/data.cell).floor())
 if lo==hi and data.heights.has(lo):
  var heights: Vector2=data.heights[lo]
  if box.end.y<heights.x-.15 or box.position.y>heights.y+6:return false
 var seen: Dictionary={}
 for x in range(lo.x,hi.x+1):
  for z in range(lo.y,hi.y+1):
   for i: int in data.grid.get(Vector2i(x,z),[]):
    if seen.has(i):continue
    seen[i]=true
    var a: Vector3=data.center[i];var b: Vector3=data.center[(i+1)%data.center.size()]
    if box.end.y<minf(a.y,b.y)-.15 or box.position.y>maxf(a.y,b.y)+6:continue
    var wide: Rect2=rect.grow(data.width*.5);var p:=Vector2(a.x,a.z);var q:=Vector2(b.x,b.z)
    if wide.has_point(p) or wide.has_point(q):return true
    var corners: Array=[wide.position,Vector2(wide.end.x,wide.position.y),wide.end,Vector2(wide.position.x,wide.end.y)]
    for edge in 4:
     if Geometry2D.segment_intersects_segment(p,q,corners[edge],corners[(edge+1)%4])!=null:return true
 return false
static func run(data: Dictionary,result: Dictionary):
 var began:=Time.get_ticks_usec();var output: Array=[];var removed:=0
 for source: Array in data.surfaces:
  var vertices: PackedVector3Array=source[Mesh.ARRAY_VERTEX]
  if vertices.is_empty():output.append([]);continue
  var positions: PackedVector3Array=data.transform*vertices
  var source_indices: PackedInt32Array=source[Mesh.ARRAY_INDEX] if source[Mesh.ARRAY_INDEX] is PackedInt32Array and not source[Mesh.ARRAY_INDEX].is_empty() else PackedInt32Array(range(vertices.size()))
  var indices:=PackedInt32Array()
  for triangle in range(0,source_indices.size()-2,3):
   var a: int=source_indices[triangle];var b: int=source_indices[triangle+1];var c: int=source_indices[triangle+2]
   var box:=AABB(positions[a],Vector3.ZERO).expand(positions[b]).expand(positions[c])
   if _hit(data,box):removed+=1
   else:indices.append_array(PackedInt32Array([a,b,c]))
  var arrays: Array=source.duplicate(false);arrays[Mesh.ARRAY_INDEX]=indices;output.append(arrays if not indices.is_empty() else [])
 result.surfaces=output;result.removed=removed;result.usec=Time.get_ticks_usec()-began
# Called on the main thread when a round ends while its independent worker
# finishes. Retire the task without blocking a new round or applying its data.
static func retire(task: int,tree: SceneTree):
 while not WorkerThreadPool.is_task_completed(task):await tree.process_frame
 WorkerThreadPool.wait_for_task_completion(task)
