extends RefCounted
var failures:=0
var checks:=0
var rays:=[]
func check(ok: bool,label: String):
	checks+=1;print("STATIC_DETAIL_PARITY ","PASS " if ok else "FAIL ",label)
	if not ok: failures+=1
func _different(a: Variant,b: Variant,path: String="") -> String:
	if typeof(a)!=typeof(b): return path+" type "+str(typeof(a))+" / "+str(typeof(b))
	if a is Dictionary:
		if a.keys()!=b.keys(): return path+" keys "+str(a.keys())+" / "+str(b.keys())+" names "+str(a.get("name",""))+" / "+str(b.get("name",""))
		for key in a:
			var result:=_different(a[key],b[key],path+"/"+str(key))
			if not result.is_empty(): return result
	elif a is Array:
		if a.size()!=b.size(): return path+" length"
		for index in a.size():
			var result:=_different(a[index],b[index],path+"/"+str(index))
			if not result.is_empty(): return result
	elif a!=b: return path+" "+str(a).left(100)+" / "+str(b).left(100)
	return ""
func _surfaces(node: Node):
	if node is CollisionShape3D and not node.disabled and node.shape is ConcavePolygonShape3D:
		var faces: PackedVector3Array=node.shape.get_faces()
		var stride:=maxi(3,(faces.size()/90/3)*3)
		for index in range(0,faces.size()-2,stride):
			var a: Vector3=node.global_transform*faces[index]
			var b: Vector3=node.global_transform*faces[index+1]
			var c: Vector3=node.global_transform*faces[index+2]
			if not a.is_finite() or not b.is_finite() or not c.is_finite(): continue
			if (b-a).cross(c-a).normalized().y<.75: continue
			rays.append((a+b+c)/3.0)
	for child: Node in node.get_children(): _surfaces(child)
func _dry_context(world: Node,loader: RefCounted,viewport: SubViewport,finger: Script):
	# The district must not depend on whether the falls' model, with its river, is loaded yet. Re-run the real source builder
	# from its original pre-district walking registration state, with every live water hidden by name.
	var renamed:=[]
	for node: Node in world.find_children("water","",true,false):
		renamed.append([node,node.name]);node.name="QA_hidden_water_"+str(renamed.size())
	var old_benches: Array=world._bench_segs
	var old_json: Dictionary=world.world_json
	world.world_json=JSON.parse_string(FileAccess.get_file_as_string("res://data/world.json"))
	load("res://world/deck_clean.gd").clean(world.world_json)
	world.falls_bench_register([])
	var wet_original: Node=world.get_node("FallsDistrict");wet_original.name="QA_wet_original"
	var dry:=FallsDistrict.new();dry.name="FallsDistrict";dry.configure(world,world.falls,world.fx_quality);world.add_child(dry)
	var group: Dictionary=loader.fetch("falls_district",world)
	check(not group.is_empty(),"a start without the falls' water keeps the cooked district fast path")
	var original_holder:=Node3D.new();viewport.add_child(original_holder)
	var cooked_holder:=Node3D.new();viewport.add_child(cooked_holder)
	dry.reparent(original_holder);dry.name="FallsDistrict"
	if not group.is_empty():
		var cooked: Node=group.nodes[0];cooked.reparent(cooked_holder);cooked.name="FallsDistrict"
		world._mob_node(dry);world._mob_node(cooked)
		var difference:=_different(finger.tree(dry),finger.tree(cooked))
		check(difference.is_empty(),"the district built without the falls' water equals the cooked one")
		if not difference.is_empty(): print("STATIC_DETAIL_DRY_DIFFERENCE ",difference)
		check(int(group.state.stats.colliders)==dry.collision_count,"cooked collider count equals the build without the falls' water")
		check(group.state.bench_segs==dry.bench_segs,"every registered walking segment is the same without the falls' water")
	for item: Array in renamed: item[0].name=item[1]
	wet_original.name="FallsDistrict";world.falls_bench_register(old_benches);world.world_json=old_json
	original_holder.free();cooked_holder.free()
const ROOTS := {
	"falls_district":["FallsDistrict"],
	"paperclip":["paperclip"],
	"corridors":["DukeLibrary","PinehurstHouse","Marquette","Pickwick","MotorMile","ExpoDrive","GreenvilleMemorial","HaywoodMall","WadeHampton","SunriftAdventures","SpinningYard"],
	"plazas":["Downtown_plaza_landmarks","PoinsettPlaza","WestEnd","CamperdownPlaza","CamperdownFronts","WestGreenvillePlaza"],
}

func run(world: Node,records: Dictionary) -> bool:
	var helper: Script=load("res://world/static_detail_cache.gd")
	var finger: Script=load("res://../tools/static_detail_fingerprint.gd")
	var loader: RefCounted=helper.new();loader.io={"scenes":records}
	var viewport:=SubViewport.new();viewport.own_world_3d=true;world.get_tree().root.add_child(viewport)
	var holder:=Node3D.new();viewport.add_child(holder)
	var original_nodes:=[]
	var loaded_groups: Dictionary={}
	for key: String in records:
		var original: Array=[]
		var group: Dictionary=loader.fetch(key,holder);loaded_groups[key]=group
		# The rails have no names of their own: they are the last nodes before the first trail bridge (world_builder _trail_features()).
		var bank_end:=world.get_node("srt_bridge_0").get_index()
		var bank_start: int=bank_end-group.get("nodes",[]).size()
		for child: Node in world.get_children():
			if key=="bank_rails":
				if child.get_index()>=bank_start and child.get_index()<bank_end:
					original.append(child)
			elif child.name in ROOTS.get(key,[]):
				original.append(child)
		check(original.size()==group.get("nodes",[]).size(),key+" root count/hierarchy")
		for index in mini(original.size(),group.get("nodes",[]).size()):
			world._mob_node(group.nodes[index])
			var before: Variant=finger.tree(original[index]);var after: Variant=finger.tree(group.nodes[index])
			var different:=_different(before,after)
			check(different.is_empty(),key+" render/physics arrays, materials, groups, ranges "+str(index))
			if not different.is_empty(): print("STATIC_DETAIL_DIFFERENCE ",different)
			_surfaces(original[index]);original_nodes.append(original[index])
	if loaded_groups.has("falls_district"):
		var district: Dictionary=loaded_groups.falls_district
		check(district.state.bench_segs==world._bench_segs,"all registered Falls walking segments round trip exactly")
		var expected_heights:=[]
		for index in range(0,world._bench_segs.size(),37):
			var seg: Array=world._bench_segs[index];var at: Vector2=(seg[0]+seg[1])*.5
			expected_heights.append([at,world._falls_bench_y(at)])
		helper.bind_falls(world,district.nodes,district.state)
		var wrong:=0
		for item: Array in expected_heights:
			var actual: float=world._falls_bench_y(item[0])
			if not (is_nan(actual) and is_nan(item[1])) and not is_equal_approx(actual,item[1]): wrong+=1
		check(wrong==0,"restored walking queries preserve "+str(expected_heights.size())+" real path heights")
		_dry_context(world,loader,viewport,finger)
	# Use a separate real physics space so background Terrain3D collision does
	# not satisfy rays for the authored surfaces under test.
	for node: Node in original_nodes: node.reparent(holder)
	await world.get_tree().physics_frame;await world.get_tree().physics_frame
	var excluded: Array[RID]=[]
	for group: Dictionary in loaded_groups.values():
		for node: Node in group.nodes:
			for body: CollisionObject3D in node.find_children("*","CollisionObject3D",true,false): excluded.append(body.get_rid())
			if node is CollisionObject3D: excluded.append(node.get_rid())
	var baseline:=[]
	for index in range(0,rays.size(),maxi(1,rays.size()/180)):
		var at: Vector3=rays[index]
		var query:=PhysicsRayQueryParameters3D.create(at+Vector3.UP*.08,at-Vector3.UP*.08,1,excluded)
		var hit: Dictionary=holder.get_world_3d().direct_space_state.intersect_ray(query)
		if not hit.is_empty(): baseline.append([at,hit.position])
	# Remove the original collision before testing the cooked physical surfaces.
	for node: Node in original_nodes: node.free()
	await world.get_tree().physics_frame;await world.get_tree().physics_frame
	var hits:=0;var missing:=0
	for item: Array in baseline:
		var at: Vector3=item[0]
		var query:=PhysicsRayQueryParameters3D.create(at+Vector3.UP*.08,at-Vector3.UP*.08,1)
		var hit: Dictionary=holder.get_world_3d().direct_space_state.intersect_ray(query)
		if not hit.is_empty() and hit.position.distance_to(item[1])<.0001: hits+=1
		else: missing+=1
	check(hits>=80 and missing==0,"real cooked top surfaces remain physically supported hits="+str(hits)+" missing="+str(missing))
	viewport.free();return failures==0
