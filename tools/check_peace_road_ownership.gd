extends SceneTree
# Fast deterministic coverage/ownership check; no world boot or shipped-data writes.
var fails:=0
func _initialize(): call_deferred("run")
func ok(value: bool, label: String):
 print("PEACE_OWNERSHIP ","PASS " if value else "FAIL ",label)
 if not value: fails+=1
func box(left: float,top: float,right: float,bottom: float) -> PackedVector2Array:
 return PackedVector2Array([Vector2(left,top),Vector2(right,top),Vector2(right,bottom),Vector2(left,bottom)])
func area(poly: PackedVector2Array) -> float:
 var total:=0.0
 for i in poly.size(): total+=poly[i].cross(poly[(i+1)%poly.size()])
 return absf(total)*.5
func run():
 var world=load("res://world/world_builder.gd").new()
 var road:=box(-4,-284,4,-276)
 var lane:=box(-8,-282,8,-278)
 world._peace_road_register(road,"roads_tertiary",Vector3i(0,0,0),2)
 var before: int=world._peace_road_surfaces.size()
 world._peace_road_register(lane,"roads_primary",Vector3i(1,0,0),-1)
 ok(world._peace_road_surfaces.size()==before,"raised bridge surfaces excluded from flat-road ownership")
 world._peace_road_register(lane,"roads_cycleway",Vector3i(2,0,0),1)
 var later:=box(-6,-280,6,-276)
 world._peace_road_register(later,"roads_cycleway",Vector3i(2,1,0),1)
 var clips: Array=world._peace_cycleway_clips(world._surface_bounds(lane),Vector3i(2,0,0),false,Vector2.ZERO)
 ok(clips.size()==1,"first cycleway clips carriageway and keeps its own body")
 var parts: Array=world._subtract_walk_quad(lane,road)
 var remaining:=0.0
 for poly: PackedVector2Array in parts: remaining+=area(poly)
 ok(is_equal_approx(remaining,32.0),"cycleway's off-road portions survive without a hole being refilled")
 clips=world._peace_cycleway_clips(world._surface_bounds(later),Vector3i(2,1,0),false,Vector2.ZERO)
 ok(clips.size()==2,"later cycleway yields to carriageway and earlier cycleway body")
 clips=world._peace_cycleway_clips(world._surface_bounds(lane),Vector3i(2,0,0),true,Vector2(-8,-280))
 ok(clips.size()==3,"cycleway cap yields to all body strips")
 var point:=Vector2(-12,-280)
 world._peace_road_register(box(-14,-282,-10,-278),"roads_tertiary",Vector3i(0,0,1),1,true,point,true)
 world._butt_ends[world._butt_key(point)]="*junction"
 clips=world._peace_cycleway_clips(Rect2(Vector2(-14,-282),Vector2(4,4)),Vector3i(2,0,0),false,Vector2.ZERO)
 ok(clips.is_empty(),"suppressed road caps cannot carve phantom holes")
 ok(world._peace_cycleway_clips(Rect2(Vector2(800,-280),Vector2(10,10)),Vector3i(2,0,0),false,Vector2.ZERO).is_empty(),"unrelated roads outside Peace Center remain unchanged")
 ok("_peace_road_surfaces" in world._bc_vars() and "_peace_road_surface_grid" in world._bc_vars(),"ownership records survive build-cache serialization")
 var audit=load("res://../tools/geometry_audit.gd")
 var first:=PackedVector2Array([Vector2(45.1908188,-238.8091888),Vector2(44,-239.2531738),Vector2(44.5444298,-239.4538879)])
 var second:=PackedVector2Array([Vector2(44,-239.6549377),Vector2(44.5444298,-239.4538879),Vector2(44,-239.2531738)])
 ok(not audit._ground_triangles_overlap(first,second),"shared terrain triangle edge is not a duplicate surface")
 ok(audit._ground_triangles_overlap(first,first),"actual duplicate triangles remain detected")
 world.free()
 print("PEACE_OWNERSHIP COMPLETE failures=",fails)
 quit(int(fails>0))
