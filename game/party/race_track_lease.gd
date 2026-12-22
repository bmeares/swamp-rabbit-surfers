extends Node
# An exact, temporary race-corridor lease. Mesh triangles are clipped against
# the ribbon, not hidden by a broad course bounding box. Streamed replacements
# are handled too, and original resource pointers/shape flags return on exit.
const CLEARANCE=preload("res://party/race_track_clearance.gd")
const LAYER:=16384
const VISUAL_KEY:=&"party_race_visual_lease"
const ACTOR_KEY:=&"party_race_actor_lease"
var track: Node3D
var world: Node
var visuals: Dictionary={}
var shapes: Dictionary={}
var actors: Dictionary={}
var pending: Array[WeakRef]=[]
var _pending_ids: Dictionary={}
const MAX_PENDING:=4096
const MAX_UNRESOLVED:=256
var connected:=false
var stats: Dictionary={"meshes":0,"instances":0,"shapes":0,"triangles_removed":0,"restore":0,"props":0,"flush_max_us":0,"clip_max_us":0,"setup_us":0,"worker_jobs":0,"worker_max_us":0,"upload_max_us":0,"discarded":0,"queue_max":0,"queue_overflow":0,"prefiltered":0,"unready":0,"retry_scanned":0,"retry_passes":0,"unresolved_max":0,"unresolved_overflow":0,"unresolved_retries":0}
var _sweep:=0.0
var _cell_heights: Dictionary={}
var _task:=-1
var _job: Dictionary={}
var _generation:=0
var _verified: Dictionary={}
var _height_range:=Vector2(INF,-INF)
var _retry_cursor: WeakRef
var _retry_active:=false
var _retry_required:=false
var _retry_restart:=false
var _unresolved: Array[Dictionary]=[]
var _unresolved_ids: Dictionary={}
var _unresolved_cursor:=0
var _unresolved_at:=0
var _unresolved_overflow_at:=0



func setup(road: Node3D,source: Node):
	var began:=Time.get_ticks_usec()
	_generation+=1
	track=road;world=source
	_cell_heights.clear();_height_range=Vector2(INF,-INF)
	if is_instance_valid(track):
		for key: Vector2i in track._grid:
			var heights:=Vector2(INF,-INF)
			for i: int in track._grid[key]:
				var a: Vector3=track.center[i];var b: Vector3=track.center[(i+1)%track.center.size()]
				heights.x=minf(heights.x,minf(a.y,b.y));heights.y=maxf(heights.y,maxf(a.y,b.y))
			_cell_heights[key]=heights
			_height_range.x=minf(_height_range.x,heights.x);_height_range.y=maxf(_height_range.y,heights.y)
	if not is_instance_valid(world) or not is_instance_valid(track):return
	for node in world.find_children("*","GeometryInstance3D",true,false):_queue(node)
	if not get_tree().node_added.is_connected(_node_added):get_tree().node_added.connect(_node_added);connected=true
	flush(20000)
	stats.setup_us=Time.get_ticks_usec()-began

func _owned(node: Node,key: StringName) -> bool:
	var state: Dictionary=node.get_meta(key,{})
	return state.get("owner") is WeakRef and state.owner.get_ref()==self

func actor(rider: Node):
	if not rider is CollisionObject3D or rider.get_meta("party_waiting",false):return
	var id:=rider.get_instance_id()
	if not actors.has(id):
		var prior: Dictionary=rider.get_meta(ACTOR_KEY,{})
		actors[id]={"ref":weakref(rider),"layer":prior.get("layer",rider.collision_layer),"mask":prior.get("mask",rider.collision_mask),"focus":prior.get("focus",rider.is_in_group("collide_focus")),"focus_held":bool(rider.get_meta("party_bot",false))}
	var saved: Dictionary=actors[id]
	rider.set_meta(ACTOR_KEY,{"owner":weakref(self),"layer":saved.layer,"mask":saved.mask,"focus":saved.focus,"focus_held":saved.focus_held})
	rider.collision_layer=LAYER;rider.collision_mask=LAYER
	# CPU racers use the complete round-owned road, not city-terrain tiles.
	# Human views retain their ordinary city/scenery streaming focus.
	if saved.focus_held and rider.is_in_group("collide_focus"):rider.remove_from_group("collide_focus")

func release_actor(rider: Node):
	if not is_instance_valid(rider) or not actors.has(rider.get_instance_id()):return
	var saved: Dictionary=actors[rider.get_instance_id()]
	if _owned(rider,ACTOR_KEY):
		if not rider.get_meta("party_waiting",false):rider.collision_layer=saved.layer;rider.collision_mask=saved.mask
		_restore_actor_focus(rider,saved)
		rider.remove_meta(ACTOR_KEY)
	actors.erase(rider.get_instance_id())

func _restore_actor_focus(rider: Node,saved: Dictionary):
	if not bool(saved.get("focus_held",false)):return
	if bool(saved.get("focus",false)):
		if not rider.is_in_group("collide_focus"):rider.add_to_group("collide_focus")
	elif rider.is_in_group("collide_focus"):rider.remove_from_group("collide_focus")

func _remember(node: Node,kind: String,original: Variant,leased: Variant=null):
	visuals[node.get_instance_id()]={"ref":weakref(node),"kind":kind,"original":original,"leased":leased}
	node.set_meta(VISUAL_KEY,{"owner":weakref(self),"kind":kind,"original":original})

func _source_visible(node: GeometryInstance3D) -> bool:
	return bool(node.get_meta("party_warmup_visible",node.visible))

func _ready_geometry(node: Node) -> bool:
	if node is MeshInstance3D:return node.mesh!=null and node.mesh.get_surface_count()>0
	if node is MultiMeshInstance3D:return node.multimesh!=null and node.multimesh.mesh!=null and node.multimesh.instance_count>0
	return false

func _ground_shoulder(node: Node) -> bool:
	if not node is MeshInstance3D or not str(node.name).begins_with("shoulder_"):return false
	var material:=node.material_override as ShaderMaterial
	return material!=null and material.shader!=null and material.shader.resource_path=="res://world/trail.gdshader" and material.get_shader_parameter("mode")==2

func _coarse_candidate(box: AABB) -> bool:
	if box.end.y<_height_range.x-.15 or box.position.y>_height_range.y+6.0:return false
	var rect:=Rect2(Vector2(box.position.x,box.position.z),Vector2(box.size.x,box.size.z)).grow(.25)
	return rect.intersects(track.bounds) and _bounds_hit(box)

func _queue(node: Node,from_retry:=false) -> int:
	if not is_instance_valid(node) or not is_instance_valid(world) or not world.is_ancestor_of(node):return 0
	if not (node is MeshInstance3D or node is MultiMeshInstance3D):return 0
	var id:=node.get_instance_id()
	if _pending_ids.has(id) or (visuals.has(id) and _owned(node,VISUAL_KEY)):return 0
	# An inherited lease must be rebased even when the new route is elsewhere.
	var inherited:=node.has_meta(VISUAL_KEY) and not _owned(node,VISUAL_KEY)
	if not _source_visible(node) and not inherited:return 0
	if not _ready_geometry(node):
		stats.unready+=1;_watch_unresolved(node)
		return 0
	# The real trail's crushed-stone skin is below the raised race road.
	# Removing whole triangles from that ground skin tears the visible edge.
	if not inherited and _ground_shoulder(node):return 0
	if not inherited:
		var candidate:=false
		if node is MeshInstance3D:
			if _verified.get(id)==node.mesh:return 0
			candidate=_coarse_candidate(node.global_transform*node.mesh.get_aabb())
		else:
			var box: AABB=node.multimesh.get_aabb()
			# Dummy/headless and a just-assigned aggregate can have no renderer
			# bounds yet. Remain conservative; the per-instance test is exact.
			if not box.size.is_zero_approx() and not card_frames(node).is_empty():
				# b93: a card batch's renderer box is its unit quads at the trunks' feet; the cards stand CARD_REACH out of it.
				box.position-=Vector3(CARD_REACH.x,0,CARD_REACH.z);box.size+=Vector3(CARD_REACH.x*2.0,CARD_REACH.y,CARD_REACH.z*2.0)
			elif not box.size.is_zero_approx() and str(node.name).begins_with("nature_"):box=box.grow(CANOPY_MARGIN)
			candidate=box.size.is_zero_approx() or _coarse_candidate(node.global_transform*box)
		if not candidate:stats.prefiltered+=1;return 0
	if pending.size()>=MAX_PENDING:
		if not from_retry:stats.queue_overflow+=1;_begin_retry(true)
		return -1
	var ref: WeakRef=weakref(node);pending.append(ref);_pending_ids[id]=ref
	stats.queue_max=maxi(int(stats.queue_max),pending.size())
	return 1

func _watch_unresolved(node: Node):
	var id:=node.get_instance_id()
	if _unresolved_ids.has(id):return
	if _unresolved.size()>=MAX_UNRESOLVED:
		stats.unresolved_overflow+=1
		if _unresolved_overflow_at==0:_unresolved_overflow_at=Time.get_ticks_msec()+2000
		return
	_unresolved.append({"id":id,"ref":weakref(node)});_unresolved_ids[id]=true
	stats.unresolved_max=maxi(int(stats.unresolved_max),_unresolved.size())

func _retry_unresolved(budget_usec:=250):
	var now:=Time.get_ticks_msec()
	if now<_unresolved_at:return
	_unresolved_at=now+250
	var began:=Time.get_ticks_usec();var checks:=0;var limit:=mini(16,_unresolved.size())
	while not _unresolved.is_empty() and checks<limit and Time.get_ticks_usec()-began<budget_usec:
		if _unresolved_cursor>=_unresolved.size():_unresolved_cursor=0
		var entry: Dictionary=_unresolved[_unresolved_cursor];var node: Node=entry.ref.get_ref()
		checks+=1;stats.unresolved_retries+=1
		if not is_instance_valid(node) or not is_instance_valid(world) or not world.is_ancestor_of(node):
			_unresolved.remove_at(_unresolved_cursor);_unresolved_ids.erase(entry.id);continue
		if _ready_geometry(node):
			_unresolved.remove_at(_unresolved_cursor);_unresolved_ids.erase(entry.id);_queue(node)
		else:_unresolved_cursor+=1

func _begin_retry(required: bool):
	if not is_instance_valid(world):return
	if _retry_active:
		if required:_retry_required=true;_retry_restart=true
		return
	_retry_cursor=weakref(world);_retry_active=true;_retry_required=required

func _next_retry_node(node: Node) -> Node:
	if node.get_child_count()>0:return node.get_child(0)
	var at:=node
	while at!=world:
		var parent:=at.get_parent()
		if parent==null:return null
		var next:=at.get_index()+1
		if next<parent.get_child_count():return parent.get_child(next)
		at=parent
	return null

func _retry_chunk(budget_usec:=500):
	# A rare overflow of the bounded unresolved pool gets a low-cadence
	# global retry; ordinary empty placeholders never traverse the World.
	if not _retry_active and _unresolved_overflow_at>0 and Time.get_ticks_msec()>=_unresolved_overflow_at:
		_unresolved_overflow_at=0;_begin_retry(false)
	if not _retry_active or not is_instance_valid(world):return
	var began:=Time.get_ticks_usec();var count:=0
	while _retry_active and count<96 and Time.get_ticks_usec()-began<budget_usec:
		var node: Node=_retry_cursor.get_ref() if _retry_cursor else null
		if not is_instance_valid(node) or (node!=world and not world.is_ancestor_of(node)):node=world
		if _queue(node,true)<0:return # Keep this exact cursor until capacity returns.
		stats.retry_scanned+=1;count+=1
		var next:=_next_retry_node(node)
		if next!=null:_retry_cursor=weakref(next);continue
		_retry_active=false;_retry_cursor=null;_retry_required=false;stats.retry_passes+=1
		if _retry_restart:
			_retry_restart=false;_begin_retry(true)

func _node_added(node: Node):
	if (node is MeshInstance3D or node is MultiMeshInstance3D) and is_instance_valid(world) and world.is_ancestor_of(node):
		# node_added precedes the caller assigning mesh, parent transforms and
		# visibility. Filter only after that construction call has completed.
		call_deferred("_late_added",weakref(node),_generation)

func _late_added(ref: WeakRef,generation: int):
	if generation!=_generation or not is_inside_tree():return
	var node: Node=ref.get_ref()
	if not is_instance_valid(node):return
	_queue(node)
	if not _ready_geometry(node):
		await get_tree().process_frame
		if generation==_generation and is_instance_valid(node):_queue(node)

func _process(dt: float):
	flush(2500);_sweep+=dt
	if _sweep>2:
		_sweep=0
		for id in _pending_ids.keys():
			if not is_instance_valid(_pending_ids[id].get_ref()):_pending_ids.erase(id)
		for bag in [visuals,shapes,actors]:
			for id in bag.keys():
				if not is_instance_valid(bag[id].ref.get_ref()):bag.erase(id)

func flush(budget_usec:=1000000):
	var began:=Time.get_ticks_usec()
	_finish_job()
	_retry_unresolved()
	_retry_chunk()
	if _task>=0:return
	while not pending.is_empty() and Time.get_ticks_usec()-began<budget_usec:
		var node: Node=pending.pop_front().get_ref()
		if is_instance_valid(node):
			_pending_ids.erase(node.get_instance_id());consider(node)
		if _task>=0:break
	stats.flush_max_us=maxi(int(stats.flush_max_us),Time.get_ticks_usec()-began)

func _bounds_hit(box: AABB,margin:=.25) -> bool:
	var rect:=Rect2(Vector2(box.position.x,box.position.z),Vector2(box.size.x,box.size.z)).grow(margin)
	if not rect.intersects(track.bounds):return false
	var clipped:=rect.intersection(track.bounds)
	var cell_lo:=Vector2i((clipped.position/track.CELL).floor());var cell_hi:=Vector2i((clipped.end/track.CELL).floor())
	if cell_lo==cell_hi and _cell_heights.has(cell_lo):
		var heights: Vector2=_cell_heights[cell_lo]
		if box.end.y<heights.x-.15 or box.position.y>heights.y+6.0:return false
	var seen: Dictionary={}
	for x in range(cell_lo.x,cell_hi.x+1):
		for z in range(cell_lo.y,cell_hi.y+1):
			for i: int in track._grid.get(Vector2i(x,z),[]):
				if seen.has(i):continue
				seen[i]=true
				var a: Vector3=track.center[i];var b: Vector3=track.center[(i+1)%track.center.size()]
				if box.end.y<minf(a.y,b.y)-.15 or box.position.y>maxf(a.y,b.y)+6.0:continue
				var wide:=rect.grow(track.WIDTH*.5)
				var p:=Vector2(a.x,a.z);var q:=Vector2(b.x,b.z)
				if wide.has_point(p) or wide.has_point(q):return true
				var corners: Array=[wide.position,Vector2(wide.end.x,wide.position.y),wide.end,Vector2(wide.position.x,wide.end.y)]
				for edge in 4:
					if Geometry2D.segment_intersects_segment(p,q,corners[edge],corners[(edge+1)%4])!=null:return true
	return false

func _oriented_hit(bounds: AABB,xf: Transform3D) -> bool:
	# The global AABB of a rotated landmark includes empty street corners.
	# Test the actual oriented model box before reading its large mesh arrays.
	var inverse:=xf.affine_inverse();var scale_y:=maxf(.001,xf.basis.y.length())
	var radius: float=track.WIDTH*.5/maxf(.001,minf(xf.basis.x.length(),xf.basis.z.length()))+.25
	var rect:=Rect2(Vector2(bounds.position.x,bounds.position.z),Vector2(bounds.size.x,bounds.size.z))
	for i: int in _candidates(xf*bounds):
		var a: Vector3=inverse*track.center[i];var b: Vector3=inverse*track.center[(i+1)%track.center.size()]
		if bounds.end.y<minf(a.y,b.y)-.15/scale_y or bounds.position.y>maxf(a.y,b.y)+6.0/scale_y:continue
		var p:=Vector2(a.x,a.z);var q:=Vector2(b.x,b.z)
		if rect.has_point(p) or rect.has_point(q):return true
		for endpoint: Vector2 in [p,q]:
			var closest:=endpoint.clamp(rect.position,rect.end)
			if endpoint.distance_squared_to(closest)<=radius*radius:return true
		var corners: Array=[rect.position,Vector2(rect.end.x,rect.position.y),rect.end,Vector2(rect.position.x,rect.end.y)]
		for corner in 4:
			if corners[corner].distance_squared_to(Geometry2D.get_closest_point_to_segment(corners[corner],p,q))<=radius*radius:return true
			if Geometry2D.segment_intersects_segment(p,q,corners[corner],corners[(corner+1)%4])!=null:return true
	return false

func _planes(index: int) -> Array:
	var a: Vector3=track.center[index];var b: Vector3=track.center[(index+1)%track.center.size()]
	var direction: Vector3=(b-a)*Vector3(1,0,1);direction=direction.normalized();var side:=Vector3(direction.z,0,-direction.x)
	var half: float=track.WIDTH*.5+.18
	return [Plane(direction,direction.dot(a)-.025),Plane(-direction,(-direction).dot(b)-.025),Plane(side,side.dot(a)-half),Plane(-side,(-side).dot(a)-half),Plane(Vector3.UP,minf(a.y,b.y)-.15),Plane(Vector3.DOWN,-maxf(a.y,b.y)-6.0)]

static func _mix(a: Dictionary,b: Dictionary,t: float) -> Dictionary:
	var out: Dictionary={}
	for key in a:out[key]=a[key].lerp(b[key],t) if key!="t" else a[key].lerp(b[key],t)
	return out

static func _split(poly: Array,plane: Plane) -> Array:
	var inside: Array=[];var outside: Array=[]
	if poly.is_empty():return [inside,outside]
	var previous: Dictionary=poly.back();var pd:=plane.distance_to(previous.v)
	for current: Dictionary in poly:
		var distance:=plane.distance_to(current.v)
		if (pd>=0)!=(distance>=0):
			var crossing:=_mix(previous,current,pd/(pd-distance));inside.append(crossing);outside.append(crossing)
		if distance>=0:inside.append(current)
		else:outside.append(current)
		previous=current;pd=distance
	return [inside,outside]

func _subtract(poly: Array,planes: Array) -> Array:
	var outside: Array=[];var remaining: Array=poly
	for plane: Plane in planes:
		var split:=_split(remaining,plane)
		if split[1].size()>=3:outside.append(split[1])
		remaining=split[0]
		if remaining.size()<3:break
	return outside

func _clipped_mesh(mesh: Mesh,xf: Transform3D) -> Mesh:
	var output:=ArrayMesh.new();var changed:=false
	var inverse:=xf.affine_inverse()
	for surface in mesh.get_surface_count():
		if mesh is ArrayMesh and mesh.surface_get_primitive_type(surface)!=Mesh.PRIMITIVE_TRIANGLES:return null
		var source:=mesh.surface_get_arrays(surface);var vertices: PackedVector3Array=source[Mesh.ARRAY_VERTEX]
		if vertices.is_empty():continue
		if source[Mesh.ARRAY_BONES] is PackedInt32Array and not source[Mesh.ARRAY_BONES].is_empty():return null
		var source_indices: PackedInt32Array=source[Mesh.ARRAY_INDEX] if source[Mesh.ARRAY_INDEX] is PackedInt32Array and not source[Mesh.ARRAY_INDEX].is_empty() else PackedInt32Array(range(vertices.size()))
		var arrays: Array=source.duplicate(true);var indices:=PackedInt32Array()
		var positions: PackedVector3Array=xf*vertices
		for triangle in range(0,source_indices.size()-2,3):
			var ia: int=source_indices[triangle];var ib: int=source_indices[triangle+1];var ic: int=source_indices[triangle+2]
			var bounds:=AABB(positions[ia],Vector3.ZERO).expand(positions[ib]).expand(positions[ic])
			if not _bounds_hit(bounds,0.0):indices.append_array(PackedInt32Array([ia,ib,ic]));continue
			if vertices.size()>40000 or (mesh is ArrayMesh and vertices.size()>200):
				# Broad decorative batches (lamps/furniture) retain every outside
				# triangle. Their small triangles need no polygon reconstruction.
				changed=true;stats.triangles_removed+=1;continue
			var polygon: Array=[]
			for vi: int in [ia,ib,ic]:
				var vertex: Dictionary={"v":positions[vi]}
				for channel in [[Mesh.ARRAY_NORMAL,"n"],[Mesh.ARRAY_TEX_UV,"uv"],[Mesh.ARRAY_TEX_UV2,"uv2"],[Mesh.ARRAY_COLOR,"c"]]:
					if source[channel[0]]!=null and source[channel[0]].size()>vi:vertex[channel[1]]=source[channel[0]][vi]
				if source[Mesh.ARRAY_TANGENT]!=null and source[Mesh.ARRAY_TANGENT].size()>=vi*4+4:
					var values: PackedFloat32Array=source[Mesh.ARRAY_TANGENT];vertex.t=Vector4(values[vi*4],values[vi*4+1],values[vi*4+2],values[vi*4+3])
				polygon.append(vertex)
			var polygons: Array=[polygon]
			for i: int in _candidates(bounds):
				var next: Array=[]
				for piece: Array in polygons:
					var piece_bounds:=AABB(piece[0].v,Vector3.ZERO)
					for vertex: Dictionary in piece:piece_bounds=piece_bounds.expand(vertex.v)
					if not _segment_bounds(i).intersects(piece_bounds.grow(.001)):next.append(piece);continue
					next.append_array(_subtract(piece,_planes(i)))
				polygons=next
			if polygons==[polygon]:indices.append_array(PackedInt32Array([ia,ib,ic]));continue
			changed=true;stats.triangles_removed+=1
			for piece: Array in polygons:
				for j in range(1,piece.size()-1):
					for vertex: Dictionary in [piece[0],piece[j],piece[j+1]]:
						indices.append(arrays[Mesh.ARRAY_VERTEX].size());arrays[Mesh.ARRAY_VERTEX].append(inverse*vertex.v)
						for channel in [[Mesh.ARRAY_NORMAL,"n"],[Mesh.ARRAY_TEX_UV,"uv"],[Mesh.ARRAY_TEX_UV2,"uv2"],[Mesh.ARRAY_COLOR,"c"]]:
							if vertex.has(channel[1]):arrays[channel[0]].append(vertex[channel[1]])
						if vertex.has("t"):arrays[Mesh.ARRAY_TANGENT].append_array(PackedFloat32Array([vertex.t.x,vertex.t.y,vertex.t.z,vertex.t.w]))
		if not indices.is_empty():
			arrays[Mesh.ARRAY_INDEX]=indices;output.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays);output.surface_set_material(output.get_surface_count()-1,mesh.surface_get_material(surface))
	return output if changed else null

func _segment_bounds(index: int) -> AABB:
	var a: Vector3=track.center[index];var b: Vector3=track.center[(index+1)%track.center.size()]
	var box:=AABB(a,Vector3.ZERO).expand(b)
	box.position-=Vector3(track.WIDTH*.5+.2,.15,track.WIDTH*.5+.2);box.size+=Vector3(track.WIDTH+.4,6.15,track.WIDTH+.4)
	return box

func _candidates(box: AABB) -> Array[int]:
	var rect:=Rect2(Vector2(box.position.x,box.position.z),Vector2(box.size.x,box.size.z)).grow(track.WIDTH*.5+.2).intersection(track.bounds)
	var seen: Dictionary={};var result: Array[int]=[]
	for x in range(floori(rect.position.x/track.CELL),floori(rect.end.x/track.CELL)+1):
		for z in range(floori(rect.position.y/track.CELL),floori(rect.end.y/track.CELL)+1):
			for i: int in track._grid.get(Vector2i(x,z),[]):
				if seen.has(i):continue
				seen[i]=true
				if _segment_bounds(i).intersects(box.grow(.001)):result.append(i)
	return result

# b93: trees. The city's trees are MultiMesh batches, and most of what stands beside a race is an impostor CARD batch
# (world/impostor.gdshader per species, world/impostor_far.gdshader for the far field): its mesh is a unit quad the
# vertex shader sizes from frame_w / frame_h / center_h, so the instance's mesh box was a 1 m square at the trunk's foot.
# That box never met the corridor (and lay "below" every raised lane), so no tree was ever leased: canopies stood
# beside the rooftop lanes and rose through them. A card instance is now tested with the box the shader draws, and any
# tree (card or mesh, TREE_MIN_HEIGHT or taller) with CANOPY_MARGIN more room round it: the corridor is WIDTH wide and
# the rooftop lanes and leap arcs lie inside it (racing_routes.ROOF_OUTER < WIDTH / 2), so this clears them too.
const TREE_MIN_HEIGHT:=3.0
const CANOPY_MARGIN:=4.0
const CARD_REACH:=Vector3(14.0,48.0,14.0)  # the most a card stands out of its batch's flat instance box (prefilter)
const CARD_SHADERS:={"res://world/impostor.gdshader":1,"res://world/impostor_far.gdshader":16}
## The card frames [Vector4(frame_w, frame_h, center_h, _)] of an impostor batch; [] for a batch of real meshes.
func card_frames(node: MultiMeshInstance3D,source: MultiMesh=null) -> Array:
	var multimesh: MultiMesh=source if source!=null else node.multimesh
	var material: Material=node.material_override
	if material==null and multimesh!=null and multimesh.mesh!=null and multimesh.mesh.get_surface_count()>0:material=multimesh.mesh.surface_get_material(0)
	var shaded:=material as ShaderMaterial
	if shaded==null or shaded.shader==null or not CARD_SHADERS.has(shaded.shader.resource_path):return []
	if int(CARD_SHADERS[shaded.shader.resource_path])==1:
		return [Vector4(float(shaded.get_shader_parameter("frame_w")),float(shaded.get_shader_parameter("frame_h")),float(shaded.get_shader_parameter("center_h")),0)]
	var frames: Variant=shaded.get_shader_parameter("frames");var out: Array=[]
	if frames is Array or frames is PackedVector4Array:
		for frame: Variant in frames:
			if frame is Vector4:out.append(frame)
	return out
func is_tree_batch(node: MultiMeshInstance3D,cards: Array) -> bool:
	return not cards.is_empty() or str(node.name).begins_with("nature_")

func filtered_buffer(buffer: PackedFloat32Array,count: int,stride: int,bounds: AABB,to_world: Transform3D,cards: Array=[],custom:=-1,tree:=false) -> Dictionary:
	var out:=buffer.duplicate();var hidden:=0
	if buffer.size()<count*stride:return {"buffer":out,"hidden":0}
	for index in count:
		var offset:=index*stride
		var basis:=Basis(Vector3(buffer[offset],buffer[offset+4],buffer[offset+8]),Vector3(buffer[offset+1],buffer[offset+5],buffer[offset+9]),Vector3(buffer[offset+2],buffer[offset+6],buffer[offset+10]))
		if absf(basis.determinant())<.00001:continue
		var position:=Vector3(buffer[offset+3],buffer[offset+7],buffer[offset+11]);var box: AABB
		if cards.is_empty():box=(to_world*Transform3D(basis,position))*bounds
		else:
			# What the card shader draws: frame_w wide about the trunk (it turns to the camera), frame_h tall about center_h.
			var frame: Vector4=cards[clampi(int(buffer[offset+custom]+.5),0,cards.size()-1) if custom>=0 and cards.size()>1 else 0]
			var foot: Vector3=to_world*position;var wide:=frame.x*.5*maxf(basis.x.length(),basis.z.length());var tall:=basis.y.length()
			box=AABB(Vector3(foot.x-wide,foot.y+(frame.z-frame.y*.5)*tall,foot.z-wide),Vector3(wide*2.0,frame.y*tall,wide*2.0))
		if tree and box.size.y>=TREE_MIN_HEIGHT:
			box.position-=Vector3(CANOPY_MARGIN,0,CANOPY_MARGIN);box.size+=Vector3(CANOPY_MARGIN,0,CANOPY_MARGIN)*2.0
		if not _bounds_hit(box):continue
		# A card keeps a (tiny) invertible basis: its shader inverts MODEL_MATRIX to face the camera.
		for part in [0,1,2,4,5,6,8,9,10]:out[offset+part]=0.0 if cards.is_empty() else buffer[offset+part]*.0001
		out[offset+7]=-4096;hidden+=1
	return {"buffer":out,"hidden":hidden}

func consider(node: Node):
	if not is_instance_valid(world) or not world.is_ancestor_of(node) or not is_instance_valid(track):return
	# Rebase a superseded round to the real city resources before applying
	# this corridor. A different course may no longer need the old cutout.
	if node.has_meta(VISUAL_KEY) and not _owned(node,VISUAL_KEY):
		var previous: Dictionary=node.get_meta(VISUAL_KEY)
		if previous.kind=="mm":node.multimesh=previous.original
		elif previous.kind=="mesh":node.mesh=previous.original
		elif previous.kind=="hide":node.visible=previous.original
		node.remove_meta(VISUAL_KEY)
	if _ground_shoulder(node):return
	if node is GeometryInstance3D and not _source_visible(node) and not node.has_meta(VISUAL_KEY):return
	var id:=node.get_instance_id()
	# Actors use the dedicated track mask; city collision stays untouched.
	if node is MultiMeshInstance3D:
		if node.multimesh==null or node.multimesh.mesh==null or visuals.has(id):return
		var prior: Dictionary=node.get_meta(VISUAL_KEY,{})
		var original: MultiMesh=prior.get("original",node.multimesh) if prior.get("kind","")=="mm" else node.multimesh
		var stride:=12+(4 if original.use_colors else 0)+(4 if original.use_custom_data else 0)
		var cards:=card_frames(node,original);var tree:=is_tree_batch(node,cards)
		var result:=filtered_buffer(preload("res://world/world_builder.gd").instances_of(node,original),original.instance_count,stride,original.mesh.get_aabb(),node.global_transform,cards,12+(4 if original.use_colors else 0) if original.use_custom_data else -1,tree)
		if result.hidden>0:
			# Not duplicate(): that copies the buffer too, by way of the graphics card.
			var leased:=MultiMesh.new();leased.transform_format=original.transform_format;leased.use_colors=original.use_colors;leased.use_custom_data=original.use_custom_data
			leased.custom_aabb=original.custom_aabb;leased.mesh=original.mesh;leased.instance_count=original.instance_count;leased.visible_instance_count=original.visible_instance_count;leased.buffer=result.buffer
			_remember(node,"mm",original,leased);node.multimesh=leased;stats.instances+=result.hidden
			if tree:stats["trees"]=int(stats.get("trees",0))+int(result.hidden)
	elif node is MeshInstance3D:
		if node.mesh==null or visuals.has(id) or _verified.get(id)==node.mesh or not _bounds_hit(node.global_transform*node.mesh.get_aabb()):return
		var prior: Dictionary=node.get_meta(VISUAL_KEY,{})
		var source: Mesh=prior.get("original",node.mesh) if prior.get("kind","")=="mesh" else node.mesh
		var box: AABB=node.global_transform*source.get_aabb()
		if not _oriented_hit(source.get_aabb(),node.global_transform):return
		# Individual props can leave the closed road without re-triangulating a
		# bench or sign. Large city/landmark batches are clipped precisely.
		var path:=str(node.get_path()).to_lower()
		var discrete:=maxf(box.size.x,box.size.z)<12.0
		discrete=discrete or (maxf(box.size.x,box.size.z)<80.0 and ("unity_park_bridge" in path or "food_truck" in path or "unity_park_playground" in path or "brownrivertruss" in path))
		if discrete:
			_remember(node,"hide",prior.get("original",node.visible) if prior.get("kind","")=="hide" else _source_visible(node));node.visible=false;stats.props+=1;return
		var original: Mesh=source
		var count:=0
		if original is ArrayMesh:
			for surface in original.get_surface_count():count+=original.surface_get_array_len(surface)
		if original is ArrayMesh and count>200:
			if _task>=0:_queue(node);return
			_start_job(node,original);return
		var began:=Time.get_ticks_usec();var leased:=_clipped_mesh(original,node.global_transform)
		var clip_us:=Time.get_ticks_usec()-began
		stats.clip_max_us=maxi(int(stats.clip_max_us),clip_us)
		if clip_us>10000:print("RACE_LEASE_CLIP node=",node.get_path()," usec=",clip_us)
		if leased!=null:
			_remember(node,"mesh",original,leased);node.mesh=leased;stats.meshes+=1

func busy() -> bool:return _task>=0 or not pending.is_empty() or (_retry_active and _retry_required)

func _start_job(node: MeshInstance3D,original: Mesh):
	var arrays: Array=[]
	for surface in original.get_surface_count():
		if original.surface_get_primitive_type(surface)!=Mesh.PRIMITIVE_TRIANGLES:return
		var value: Array=original.surface_get_arrays(surface)
		if value[Mesh.ARRAY_BONES] is PackedInt32Array and not value[Mesh.ARRAY_BONES].is_empty():return
		arrays.append(value)
	var data: Dictionary={"surfaces":arrays,"transform":node.global_transform,"center":track.center.duplicate(),"grid":track._grid.duplicate(true),"bounds":track.bounds,"cell":track.CELL,"width":track.WIDTH,"heights":_cell_heights.duplicate()}
	var result: Dictionary={}
	_job={"node":weakref(node),"source":original,"generation":_generation,"result":result}
	_remember(node,"pending",original)
	_task=WorkerThreadPool.add_task(CLEARANCE.run.bind(data,result),false,"race city visual clearance")
	stats.worker_jobs+=1

func _finish_job():
	if _task<0 or not WorkerThreadPool.is_task_completed(_task):return
	WorkerThreadPool.wait_for_task_completion(_task);_task=-1
	var work: Dictionary=_job;_job={};var result: Dictionary=work.result
	stats.worker_max_us=maxi(int(stats.worker_max_us),int(result.get("usec",0)))
	var node: MeshInstance3D=work.node.get_ref()
	if not is_instance_valid(node) or work.generation!=_generation or not _owned(node,VISUAL_KEY) or node.mesh!=work.source or not is_instance_valid(world) or not world.is_ancestor_of(node):
		stats.discarded+=1
		if is_instance_valid(node) and _owned(node,VISUAL_KEY):
			visuals.erase(node.get_instance_id());node.remove_meta(VISUAL_KEY)
			if is_instance_valid(world) and world.is_ancestor_of(node):_queue(node)
		return
	_verified[node.get_instance_id()]=work.source
	if int(result.get("removed",0))==0:
		visuals.erase(node.get_instance_id());node.remove_meta(VISUAL_KEY);return
	var began:=Time.get_ticks_usec();var mesh:=ArrayMesh.new()
	for surface in result.surfaces.size():
		var arrays: Array=result.surfaces[surface]
		if arrays.is_empty():continue
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
		mesh.surface_set_material(mesh.get_surface_count()-1,work.source.surface_get_material(surface))
	_remember(node,"mesh",work.source,mesh);node.mesh=mesh;stats.meshes+=1;stats.triangles_removed+=int(result.removed)
	stats.upload_max_us=maxi(int(stats.upload_max_us),Time.get_ticks_usec()-began)

func restore():
	_generation+=1
	if _task>=0:
		CLEARANCE.retire(_task,get_tree());_task=-1;_job={};stats.discarded+=1
	_verified.clear();_retry_cursor=null;_retry_active=false;_retry_required=false;_retry_restart=false
	_unresolved.clear();_unresolved_ids.clear();_unresolved_cursor=0;_unresolved_at=0;_unresolved_overflow_at=0
	if connected and is_inside_tree() and get_tree().node_added.is_connected(_node_added):get_tree().node_added.disconnect(_node_added)
	connected=false;pending.clear();_pending_ids.clear()
	for entry: Dictionary in visuals.values():
		var node: Node=entry.ref.get_ref()
		if not is_instance_valid(node) or not _owned(node,VISUAL_KEY):continue
		if entry.kind=="mm" and node.multimesh==entry.leased:node.multimesh=entry.original
		elif entry.kind=="mesh" and node.mesh==entry.leased:node.mesh=entry.original
		elif entry.kind=="hide" and not node.visible:node.visible=entry.original
		node.remove_meta(VISUAL_KEY)
	for entry: Dictionary in shapes.values():
		var node: Node=entry.ref.get_ref()
		if is_instance_valid(node):node.set_deferred("disabled",entry.disabled)
	for entry: Dictionary in actors.values():
		var node: Node=entry.ref.get_ref()
		if is_instance_valid(node) and _owned(node,ACTOR_KEY):
			if not node.get_meta("party_waiting",false):node.collision_layer=entry.layer;node.collision_mask=entry.mask
			_restore_actor_focus(node,entry)
			node.remove_meta(ACTOR_KEY)
	visuals.clear();shapes.clear();actors.clear();stats.restore+=1

func _exit_tree():restore()
