extends SceneTree
# Actual mesh generation, with the production bridge profiles and CPU terrain.
const BRIDGES=preload("res://world/unity_trail_bridges.gd")
var checks:=0
var failures:=0
func _initialize(): call_deferred("run")
func check(ok: bool,label: String):
	checks+=1;failures+=int(not ok);print("SRT85_STANDIN ","PASS " if ok else "FAIL ",label)
func count_over(layer: Node3D,records: Array) -> Dictionary:
	var within:=0;var elsewhere:=0
	for mesh: MeshInstance3D in layer.nodes.values():
		var vertices: PackedVector3Array=mesh.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
		for i in range(0,vertices.size(),3):
			var at: Vector3=(vertices[i]+vertices[i+1]+vertices[i+2])/3.0
			if not is_nan(BRIDGES.floor_y(records,Vector2(at.x,at.z))): within+=1
			else: elsewhere+=1
	return {"within":within,"elsewhere":elsewhere}
func run():
	var world: Node3D=load("res://world/world_builder.gd").new();world.async_boot=true;world.tier=world.TIERS.Ultra;world.fx_quality="Ultra"
	world.terrain=load("res://world/terrain.gd").new(true)
	var raw: Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://data/world.json"))
	var records: Array=[]
	for spec: Array in BRIDGES.CROSSINGS:records.append(BRIDGES.recipe(spec,raw.trail,world.terrain))
	var lines: Array=[PackedVector2Array([Vector2(-866.5,-477.8),Vector2(-852.7,-476.4),Vector2(-843.8,-475),Vector2(-830.7,-469.2),Vector2(-806,-454.4)])]
	world._passes=[["trail",lines,PackedFloat32Array([4.0]),.2,Color.WHITE,PackedFloat32Array([0.0])]]
	root.add_child(world)
	var control: Node3D=load("res://world/srt_layer.gd").new(world);world.add_child(control);control.setup(900,.2);control.build_all()
	var before:=count_over(control,records)
	check(before.within>0,"control really renders the old asphalt stand-in across the timber approaches")
	control.free();world._unity_trail_bridges=records
	var repaired: Node3D=load("res://world/srt_layer.gd").new(world);world.add_child(repaired);repaired.setup(900,.2);repaired.build_all()
	var after:=count_over(repaired,records)
	check(after.within==0,"stand-in leaves the actual supported timber approaches visible")
	check(after.elsewhere>0,"ordinary SRT outside the bridge approaches remains drawn")
	check(repaired._kind=="trail" and repaired._up>.2,"existing trail material and safe stand-in lift remain intact")
	var constants: Dictionary=load("res://world/static_detail_cache.gd").get_script_constant_map()
	check(not world.CACHE_DATA.has("res://world/srt_layer.gd") and not constants.INPUTS.has("res://world/srt_layer.gd") and not constants.REQUIRED.has("res://world/srt_layer.gd") and not load("res://../tools/bake_prepared_city.gd").INPUTS.has("res://world/srt_layer.gd"),"runtime stand-in is outside every frozen baked-cache input set")
	print("SRT85_STANDIN_RESULT checks=",checks," failures=",failures," before=",before," after=",after)
	world.terrain.free();world.free();await process_frame;quit(failures)
