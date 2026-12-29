extends SceneTree
var failures:=0
func _initialize(): call_deferred("run")
func check(ok: bool, message: String):
 print("NEARBY_SCENERY ","PASS " if ok else "FAIL ",message)
 failures+=int(not ok)
func run():
 for child in root.get_children(): child.process_mode=Node.PROCESS_MODE_DISABLED
 var w: Node=load("res://world/world_builder.gd").new()
 var k:=Vector2i.ZERO
 w._later[k]=[w._boxes_emit.bind(k), w._mms_emit.bind(k), w._water_emit.bind(k)]
 var methods: Array=w._tile_items(k).map(func(f): return f.get_method())
 check(methods.find("_water_emit")<methods.find("_tile_surface_commit") and methods.find("_tile_surface_commit")<methods.find("_mms_emit"),"cold tiles commit the ground before canopy")
 check(methods.find("_mms_emit")<methods.find("_boxes_emit"),"cold tile canopy precedes building decoration")
 w._cache_dir="user://fixture"; w._cache_man[k]=[]
 methods=w._tile_items(k).map(func(f): return f.get_method())
 check(methods==[&"_cache_load",&"_mms_emit"],"cached tiles restore ground then canopy without duplicating cached emitters")
 w._specs=[["props_bench","","props",[],null,null,null,null,[]],["nature_oak_card","","trees",[],null,null,null,null,[]],["nature_oak_mature","","trees",[],null,null,null,null,[]]]
 w._mms[k]={"cells":PackedInt32Array([0,0,0,0,1, 1,0,0,1,2, 2,0,0,2,3]),"indices":PackedInt32Array([0,0,0])}
 var calls: Array=w._mms_emit(k)
 var names: Array=calls.map(func(f): return f.get_bound_arguments()[0][0])
 check(names==["nature_oak_card","nature_oak_mature","props_bench"],"coarse and detailed canopy both precede furniture")
 w.free()
 var site:=Node3D.new(); root.add_child(site)
 load("res://world/west_end.gd").gateway_label(site,Vector3.ZERO,.3)
 check(site.get_child_count()==2,"gateway has a label for each approach")
 var a: Label3D=site.get_child(0); var b: Label3D=site.get_child(1)
 check(not a.double_sided and not b.double_sided and a.basis.z.dot(b.basis.z)<-.999,"opposing single-sided fronts cannot show mirrored text")
 check(a.position.dot(a.basis.z)>0 and b.position.dot(b.basis.z)>0,"faces are separated on their own outward side")
 site.free()
 print("NEARBY_SCENERY DONE failures=",failures); quit(1 if failures else 0)
