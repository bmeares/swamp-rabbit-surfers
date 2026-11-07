extends SceneTree
var checks:=0
var failures:=0
class Clock:
	extends Node
	signal changed
	var hour:=12.0
class ClockHost:
	extends Node3D
	var env: Node
func _initialize(): call_deferred("run")
func check(ok: bool,label: String):
	checks+=1;print("STATIC_DETAIL ","PASS " if ok else "FAIL ",label)
	if not ok: failures+=1
static func _pending_reader(out: Dictionary):
	OS.delay_msec(35);out.done=true
func run():
	var cache: Script=load("res://world/static_detail_cache.gd")
	var finger: Script=load("res://../tools/static_detail_fingerprint.gd")
	var world_script: Script=load("res://world/world_builder.gd")
	check(world_script!=null,"WorldBuilder and portable helper compile after autoload initialization")
	var world: Node=world_script.new();world.async_boot=true
	check(not world.party_boot and "party_boot" in world.BC_SKIP and "_static_detail" in world.BC_SKIP,"Story is the default and runtime/baker state cannot leak into the build cache")
	var original:=Node3D.new();original.name="ExactGeometry";original.position=Vector3(4.125,1,-3.75);original.add_to_group("authored_fixture")
	root.add_child(original)
	var visual:=MeshInstance3D.new();visual.name="VisibleDeck";visual.mesh=BoxMesh.new();visual.mesh.size=Vector3(4,.4,6)
	var mat:=ShaderMaterial.new();mat.shader=load("res://world/falls_bank.gdshader");mat.set_shader_parameter("lawn_tint",Vector3(.25,.5,.1));visual.material_override=mat;visual.visibility_range_end=317
	original.add_child(visual)
	var body:=StaticBody3D.new();body.name="MatchingCollision";body.collision_layer=1;original.add_child(body)
	var shape:=CollisionShape3D.new();shape.name="PhysicalDeck";shape.shape=BoxShape3D.new();shape.shape.size=visual.mesh.size;body.add_child(shape)
	var cook: RefCounted=cache.new();cook.begin("Ultra",1.0,false,"user://static_fixture")
	cook.record("falls_district",[original],{"bank_mat":mat,"bench_segs":[[Vector2.ZERO,Vector2.ONE,2.0,3.0,1.2]],"stats":{"colliders":1}})
	check(cook.records.has("falls_district"),"cooks a native portable scene with physical shapes and shader references")
	var loader: RefCounted=cache.new();loader.io={"scenes":cook.records};var host:=Node3D.new();root.add_child(host)
	var loaded: Dictionary=loader.fetch("falls_district",host)
	check(loaded.nodes.size()==1,"loads one original root without changing its hierarchy")
	var replica: Node=loaded.nodes[0]
	check(replica.get_script()==null and replica.name==original.name,"cached root is native and retains its semantic name")
	check(replica.is_in_group("authored_fixture"),"nonpersistent runtime groups survive packing")
	check(finger.tree(original)==finger.tree(replica),"render arrays, shader parameters, ranges, transforms, collision and groups are identical")
	check(loaded.state.bank_mat==replica.get_node("VisibleDeck").material_override,"sidecar bank binding refers to the material actually drawn")
	check(loaded.state.bench_segs==[[Vector2.ZERO,Vector2.ONE,2.0,3.0,1.2]],"typed walking-surface registrations round trip exactly")
	loaded.state.bank_mat.set_shader_parameter("lawn_tint",Vector3(9,8,7))
	var again: Dictionary=loader.fetch("falls_district",host)
	check(again.state.bank_mat!=loaded.state.bank_mat and again.state.bank_mat.get_shader_parameter("lawn_tint")==Vector3(.25,.5,.1),"a second world receives fresh mutable shader resources")
	original.free() # Only the cooked collider may satisfy the following physical ray.
	var before:=host.get_child_count();check(loader.fetch("missing",host).is_empty() and host.get_child_count()==before,"a missing recipe leaves a clean procedural fallback")
	await physics_frame;await physics_frame
	var query:=PhysicsRayQueryParameters3D.create(Vector3(4.125,5,-3.75),Vector3(4.125,-5,-3.75),1)
	var hit: Dictionary=root.world_3d.direct_space_state.intersect_ray(query)
	check(not hit.is_empty() and absf(hit.position.y-1.2)<.0001,"cooked deck has working real physics at its visible top")
	var manifest: Dictionary={"version":cache.VERSION,"inputs":{},"qualities":{"Ultra":{"density":1.0,"profile":{"tier":"test"},"scenes":{}}}}
	for path: String in cache.INPUTS+cache.REQUIRED: manifest.inputs[path]=FileAccess.get_md5(path)
	for key: String in ["falls_district","bank_rails","plazas"]: manifest.qualities.Ultra.scenes[key]=cook.records.falls_district
	var path: String="user://static_fixture.json";FileAccess.open(path,FileAccess.WRITE).store_string(JSON.stringify(manifest))
	var out: Dictionary={};cache._validate(path,"Ultra",1.0,out,{"tier":"test"});check(out.has("scenes"),"complete exact source, output and profile signatures validate")
	out={};cache._validate(path,"Ultra",.5,out);check(out.get("reason")=="quality recipe","density mismatch falls back")
	out={};cache._validate(path,"Ultra",1.0,out,{"tier":"other"});check(out.get("reason")=="runtime profile","effective runtime tier mismatch falls back")
	manifest.inputs.erase(cache.REQUIRED[0]);FileAccess.open(path,FileAccess.WRITE).store_string(JSON.stringify(manifest));out={};cache._validate(path,"Ultra",1.0,out);check(str(out.get("reason","")).begins_with("incomplete signature"),"truncated source provenance is rejected")
	manifest.inputs[cache.REQUIRED[0]]="bad";FileAccess.open(path,FileAccess.WRITE).store_string(JSON.stringify(manifest));out={};cache._validate(path,"Ultra",1.0,out);check(str(out.get("reason","")).begins_with("source changed"),"changed builder code is rejected without rewriting headers")
	manifest.inputs[cache.REQUIRED[0]]=FileAccess.get_md5(cache.REQUIRED[0]);manifest.qualities.Ultra.scenes.bank_rails.md5="bad";FileAccess.open(path,FileAccess.WRITE).store_string(JSON.stringify(manifest));out={};cache._validate(path,"Ultra",1.0,out);check(str(out.get("reason","")).begins_with("cooked scene changed"),"damaged cooked output is rejected before loading")
	var context_cook: RefCounted=cache.new();context_cook.begin("Ultra",1.0,false,"user://context_fixture")
	var wet:=Node3D.new();wet.name="WetDistrict"
	var kept:=MeshInstance3D.new();kept.name="UnchangedGeometry";kept.material_override=mat;wet.add_child(kept)
	for child_name: String in ["Reedy_upstream_join","Reedy_upstream_bed","Reedy_upstream_bed_collision","Reedy_upstream_shores","Reedy_upstream_shore_collision"]:
		var child:=Node3D.new();child.name=child_name;wet.add_child(child)
	context_cook.record("falls_district",[wet],{"stats":{"colliders":7},"bank_mat":mat});wet.free()
	var context_load: RefCounted=cache.new();context_load.io={"scenes":context_cook.records}
	var filtered: Dictionary=context_load.fetch("falls_district",world)
	check(not filtered.is_empty() and world.get_child_count()==1 and filtered.nodes[0].get_child_count()==1 and filtered.state.stats.colliders==5,"distant start prunes exactly five connector children and two colliders before attachment")
	check(filtered.state.bank_mat==filtered.nodes[0].get_node("UnchangedGeometry").material_override,"filtered sidecar keeps the actual drawn material binding")
	for node: Node in filtered.nodes: node.free()
	var water:=MeshInstance3D.new();water.name="water";world.add_child(water)
	var wet_group: Dictionary=context_load.fetch("falls_district",world)
	check(not wet_group.is_empty() and world.find_child("Reedy_upstream_join",true,false)!=null,"matching live water source accepts the cooked connector")
	for node: Node in wet_group.nodes: node.free()
	var dry:=Node3D.new();dry.name="DryDistrict";context_cook.record("falls_district",[dry]);dry.free()
	check(context_load.fetch("falls_district",world).is_empty() and world.get_child_count()==1,"dry cook falls back cleanly when the start has a water source")
	water.free()
	var dry_group: Dictionary=context_load.fetch("falls_district",world)
	check(not dry_group.is_empty() and world.find_child("Reedy_upstream_join",true,false)==null,"matching distant/no-water context accepts the dry cook")
	var clock_host:=ClockHost.new();clock_host.env=Clock.new();clock_host.add_child(clock_host.env);root.add_child(clock_host)
	var plaza_world:=Node3D.new();clock_host.add_child(plaza_world)
	var plaza:=Node3D.new();plaza.name="CamperdownPlaza";plaza_world.add_child(plaza)
	var totem:=MeshInstance3D.new();totem.name="Common_Thread_illuminated_bobbins";totem.material_override=ShaderMaterial.new();totem.material_override.shader=load("res://world/camperdown_totems.gdshader");plaza.add_child(totem)
	var shade:=MeshInstance3D.new();shade.name="GuildWorks_fabric_shades";shade.material_override=StandardMaterial3D.new();plaza.add_child(shade)
	cache.bind_plaza(plaza_world,[plaza])
	check(clock_host.env.changed.get_connections().size()==1 and totem.material_override.get_shader_parameter("night")==0.0,"cached plaza binds once to the real day/night clock")
	clock_host.env.hour=23.0;clock_host.env.changed.emit()
	check(totem.material_override.get_shader_parameter("night")==1.0 and is_equal_approx(shade.material_override.emission_energy_multiplier,.4),"cached bobbins and fabric respond to nighttime exactly")
	plaza.free();check(clock_host.env.changed.get_connections().is_empty(),"plaza cleanup disconnects the clock without a retained callback")
	clock_host.free()
	var loading: Node=world_script.new();loading.async_boot=true;loading.set_process(false);root.add_child(loading)
	var background: Dictionary={};loading._bc_tasks=[WorkerThreadPool.add_task(_pending_reader.bind(background),false,"cancelled-cache-reader"),-1]
	var read: RefCounted=cache.new();read.manifest_path=path;read.begin("Ultra",1.0,true);loading._static_detail=read
	check(read.worker>=0,"real authored provenance validation can run while loading is covered")
	loading.free()
	check(background.get("done",false) and read.worker==-1,"cancelling the world joins both background cache readers before deletion")
	host.free();world.free();await process_frame
	print("STATIC_DETAIL_RESULT checks=",checks," failures=",failures);quit(1 if failures else 0)
