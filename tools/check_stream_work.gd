extends SceneTree
# Main-thread street-height scheduling, without a world boot or cache writes.
var failures := 0
func check(ok: bool, label: String):
	print("STREAM_WORK ", "PASS " if ok else "FAIL ", label)
	if not ok: failures += 1
func _initialize(): call_deferred("run")
func job(id: int, world: Node, need) -> Dictionary:
	var task := WorkerThreadPool.add_task(func(): pass)
	while not WorkerThreadPool.is_task_completed(task): OS.delay_usec(100)
	var entry := {"task":task,"out":[[],need],"stage":0,"streets":true,"k":Vector2i(id,0),"key":"test","e":[]}
	world._cm_jobs[id] = entry
	return entry
func collect(world: Node, id: int) -> Dictionary:
	var batches := 0
	var maximum := 0
	var entry: Dictionary = world._cm_jobs[id]
	while not entry.get("submitted",false) and batches < 1000:
		if not entry.has("height_at"):
			check(false,"height continuation state exists")
			break
		var t0 := Time.get_ticks_usec()
		world._cm_heights_item(id)
		maximum = maxi(maximum,Time.get_ticks_usec()-t0)
		batches += 1
	return {"batches":batches,"maximum_us":maximum}
func run():
	for node in root.get_children(): node.process_mode = Node.PROCESS_MODE_DISABLED
	var probe := GDScript.new()
	probe.source_code = """extends "res://world/world_builder.gd"
var queries := []
var submissions := 0
var delay_us := 0
var fixture_scene: PackedScene
var fixture_skin: PackedScene
var scene_calls := []
var pretend_threads := false
var block_far := false
var far_ready_calls := 0
func _dt_scene(path: String) -> PackedScene:
	scene_calls.append(path)
	return fixture_skin if path == "fixture_hero" else fixture_scene
func _dt_threads() -> bool: return pretend_threads
func _dt_ready(_k: Vector2i) -> bool: return not block_far
func _dt_far_ready(_k: Vector2i) -> bool:
	far_ready_calls += 1
	return not block_far
func surface_y(p: Vector2, _under := false) -> float:
	queries.append(p)
	if delay_us: OS.delay_usec(delay_us)
	return p.x * 0.02 + p.y * 0.01
func _cm_conform_start(j: Dictionary, arrays: Array):
	submissions += 1
	j.submitted = true
	j.submitted_arrays = arrays
"""
	if not check_compile(probe.reload() == OK): quit(1); return
	var world = probe.new()
	var need := PackedVector2Array()
	for i in 180: need.append(Vector2(i,i%17))
	world.delay_us = 100
	var initial := job(1,world,need)
	world._cm_item(1)
	check(initial.stage == 1 and initial.height_at == 0 and world.queries.is_empty(), "worker results queue height work before any terrain query")
	var result := collect(world,1)
	check(result.batches > 1, "large request yields multiple main-thread items")
	check(initial.hc.size() == need.size() and world.queries == Array(need), "every initial request answered exactly once in original order")
	var exact := true
	for point in need: exact = exact and initial.hc[point] == point.x*0.02+point.y*0.01
	check(exact and world.submissions == 1, "identical heights reach one conform submission")
	check(not initial.has("height_need") and not initial.has("height_arrays"), "completed batch releases transient arrays")
	print("STREAM_WORK_BATCHES ",result)
	# A conform rerun preserves previous answers and answers its new misses only.
	world.queries.clear()
	initial.submitted = false
	initial.hc[&"miss"] = [Vector2(1000,2),Vector2(1001,3)]
	initial.task = WorkerThreadPool.add_task(func(): pass)
	while not WorkerThreadPool.is_task_completed(initial.task): OS.delay_usec(100)
	world._cm_item(1)
	collect(world,1)
	check(initial.reruns == 1 and world.queries == [Vector2(1000,2),Vector2(1001,3)], "rerun batches precisely the worker's missing heights")
	check(initial.hc[need[0]] == 0.0 and is_equal_approx(initial.hc[Vector2(1001,3)],20.05), "rerun preserves earlier height answers")
	world.queries.clear()
	world._cm_sync = true
	var synchronous := job(2,world,need)
	world._cm_item(2)
	var sync_result := collect(world,2)
	check(sync_result.batches == 1 and world.queries == Array(need), "synchronous build answers all heights without time slicing")
	world._cm_sync = false
	world.queries.clear()
	var canceled := job(3,world,need)
	world._cm_item(3)
	world._cm_heights_item(3)
	var query_count: int = world.queries.size()
	var submission_count: int = world.submissions
	world._cm_drop(Vector2i(3,0))
	check(not world._cm_jobs.has(3) and world._cm_heights_item(3) == null and world.queries.size() == query_count and world.submissions == submission_count, "freeing a tile cancels remaining height work without conforming")
	check(world._cm_heights_item(-1) == null, "stale height continuation safely returns")
	# An outstanding worker still follows the existing orphan reap lifecycle.
	var orphan := job(4,world,need)
	world._cm_drop(Vector2i(4,0))
	check(world._cm_orphans.size() == 1, "canceled worker job remains tracked until reaped")
	world._cm_reap()
	check(world._cm_orphans.is_empty(), "completed orphan is reaped")
	world.delay_us = 0
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_color(world._street_col("main_walk"))
	for p in [Vector3(0,0.17,0),Vector3(4,0.17,0),Vector3(0,0.17,4)]:
		st.set_uv(Vector2(p.x,p.z))
		st.set_uv2(Vector2(3,9))
		st.add_vertex(p)
	st.generate_normals()
	var arrays: Array = st.commit_to_arrays()
	var requested: PackedVector2Array = world._walk_conform_need(arrays)
	check(not requested.is_empty(), "geometry fixture requests real raised-walk heights")
	var conform_job := {"hc":{},"task":-1,"stage":1}
	world._cm_jobs[5] = conform_job
	world._cm_heights_begin(5,arrays,requested)
	collect(world,5)
	var hc: Dictionary = conform_job.hc
	var batched = null
	for retry in 4:
		hc[&"miss"] = []
		batched = world._walk_conform_arrays(arrays,"streets|0|0",{},hc)
		if hc[&"miss"].is_empty(): break
		for point in hc[&"miss"]: hc[point] = world.surface_y(point)
	var sync = world._walk_conform_arrays(arrays,"streets|0|0",{},null)
	var valid: bool = batched is Array and sync is Array and batched.size() == Mesh.ARRAY_MAX and sync.size() == Mesh.ARRAY_MAX
	if valid:
		valid = batched[Mesh.ARRAY_VERTEX] is PackedVector3Array and sync[Mesh.ARRAY_VERTEX] is PackedVector3Array and not batched[Mesh.ARRAY_VERTEX].is_empty() and not sync[Mesh.ARRAY_VERTEX].is_empty()
	check(valid, "both actual conform outputs contain valid nonempty mesh arrays")
	check(valid and batched[Mesh.ARRAY_VERTEX] != arrays[Mesh.ARRAY_VERTEX], "geometry fixture actually changes raised-walk heights")
	check(valid and var_to_bytes(batched) == var_to_bytes(sync), "actual conform arrays equal synchronous heights byte for byte")
	world._cm_jobs.clear()
	await far_tests(world)
	world.free()
	print("STREAM_WORK_RESULT failures=",failures)
	quit(1 if failures else 0)
func check_compile(ok: bool) -> bool:
	check(ok,"stream work probe compiles against production builder")
	return ok

func snapshot(node: Node3D) -> Array:
	var result := []
	for mesh: MeshInstance3D in node.find_children("*","MeshInstance3D",true,false):
		result.append([mesh.name,mesh.global_transform,mesh.custom_aabb,mesh.visibility_range_begin,mesh.visibility_range_end,mesh.mesh.get_faces()])
	return result
func far_tests(world: Node3D):
	world.async_boot = true
	world.process_mode = Node.PROCESS_MODE_DISABLED
	root.add_child(world)
	world.tier = {"terrain":1200.0,"stream":300.0,"hyst":50.0}
	world.dt_root = Node3D.new()
	world.add_child(world.dt_root)
	var source := Node3D.new()
	var mesh := MeshInstance3D.new()
	mesh.mesh = BoxMesh.new()
	source.add_child(mesh); mesh.owner = source
	world.fixture_skin = PackedScene.new()
	check(world.fixture_skin.pack(source) == OK,"authored facade fixture packs visual without collisions")
	var body := StaticBody3D.new()
	source.add_child(body); body.owner = source
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	body.add_child(shape); shape.owner = source
	world.fixture_scene = PackedScene.new()
	check(world.fixture_scene.pack(source) == OK,"far fixture packs mesh and collider")
	source.free()
	var a := Vector2i(0,0)
	var b := Vector2i(1,0)
	var buildings := []
	for i in 5:
		buildings.append({"slug":"fixture_%d"%i,"lod1":"fixture_lod","path":"fixture_full","position":[i*10.0,1.0,i*3.0]})
	buildings[3].slug = "fixture_skipped"
	buildings[4].slug = "dt_m0113_p0098"
	world.dt_skip = {"fixture_skipped":true}
	world.dt_hero_skins = {"fixture_1":[{"style":"brown_brick","model":"fixture_hero","id":"fixture_hero"}]}
	world.dt_tiles = {a:{"authored":true,"far":"","b":buildings},b:{"authored":true,"far":"","b":buildings.duplicate(true)}}
	var synchronous: Node3D = world._dt_far(a,true)
	var expected := snapshot(synchronous)
	check(expected.size()==4 and synchronous.find_children("*","CollisionObject3D",true,false).is_empty(),"far synchronous fixture preserves persistent facade, skips and no collisions")
	var keep := Node3D.new()
	world.dt_root.add_child(keep)
	var asynchronous: Node3D = world._dt_far(a,false,keep)
	check(not asynchronous.visible and keep.visible and not keep.is_queued_for_deletion(),"existing proxy remains visible while replacement fills")
	world._dt_fill(2.0)
	check(asynchronous.get_child_count()==1 and not asynchronous.visible and not keep.is_queued_for_deletion(),"far work yields after one building without dropping proxy")
	var second: Node3D = world._dt_far(b,false)
	var calls: int = world.scene_calls.size()
	check(world._dt_fill_q[0][5].size()==2 and world._dt_fill_q[1][5].size()==2,"overlapping jobs retain building and authored scene references")
	world._dt_held.clear()
	world._dt_fill(-1.0)
	check(world.scene_calls.size()==calls,"completing overlapping jobs does not reload or wait for scenes")
	check(asynchronous.visible and keep.is_queued_for_deletion() and world._dt_fill_q.is_empty(),"completion reveals complete replacement and releases prior proxy")
	check(var_to_bytes(snapshot(asynchronous))==var_to_bytes(expected),"batched far geometry, transforms, ranges and tile AABBs equal synchronous output")
	check(second.get_child_count()==3,"all overlapping far tile buildings complete")
	var far_job: Node3D = world._dt_far(a,false)
	var near_job: Node3D = world._dt_near(b,null,false)
	world._dt_fill(2.0)
	check(near_job.get_child_count()==2 and far_job.get_child_count()==0 and not near_job.find_children("*","CollisionObject3D",true,false).is_empty(),"new near job precedes far backlog and installs its actual collider next")
	world._dt_fill(-1.0)
	# Exercise the real planner's rapid reversal and range-exit cancellation.
	world.dt_tiles = {a:world.dt_tiles[a]}
	world.dt_shown = {a:["near",synchronous]}
	world._dt_stream([Vector2(700,100)],false)
	var partial: Node3D = world.dt_shown[a][1]
	check(world.dt_shown[a][0]=="far" and not partial.visible and world._dt_fill_q[0][3]==synchronous,"near-to-far planner transition holds current complete proxy")
	world._dt_fill(2.0)
	world._dt_stream([Vector2(100,100)],false)
	var reversed: Node3D = world.dt_shown[a][1]
	check(partial.is_queued_for_deletion() and world._dt_fill_q.size()==1 and world._dt_fill_q[0][1]==reversed and world._dt_fill_q[0][3]==synchronous and not synchronous.is_queued_for_deletion(),"rapid reversal cancels partial far work and keeps original complete proxy")
	world._dt_stream([Vector2(10000,10000)],false)
	check(world._dt_fill_q.is_empty() and world.dt_shown.is_empty() and reversed.is_queued_for_deletion() and synchronous.is_queued_for_deletion(),"leaving range cancels replacement and releases both nodes")
	var invalid: Node3D = world._dt_far(a,false)
	invalid.free()
	world._dt_fill(2.0)
	check(world._dt_fill_q.is_empty(),"externally freed replacement does not leave orphan queue entry")
	# Cached valid resource names avoid unrelated loader requests in this isolated test.
	for building in world.dt_tiles[a].b:
		building.path="res://world/world_builder.gd"
		building.lod1="res://world/world_builder.gd"
	world.pretend_threads=true; world.block_far=true
	world._dt_stream([Vector2(100,100)],false)
	check(world.far_ready_calls==1 and world.dt_shown.is_empty() and world._dt_fill_q.is_empty(),"near-load fallback checks far readiness instead of blocking activation")
	world.pretend_threads=false; world.block_far=false
	world._dt_stream([Vector2(700,100)],true)
	check(world.dt_shown[a][1].get_child_count()==3 and world._dt_fill_q.is_empty(),"synchronous planner creates complete far tile without queued work")
	await process_frame
