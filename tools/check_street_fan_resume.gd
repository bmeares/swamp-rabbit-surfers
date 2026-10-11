extends SceneTree
func _initialize(): call_deferred("run")
func run():
	# Construct the reference from the current function with buffering disabled.
	# It retains complete reruns and the actual final terrain-dependent flip.
	var source := FileAccess.get_file_as_string("res://world/world_builder.gd")
	var start := source.find("func _walk_conform_arrays(")
	var stop := source.find("\nfunc _walk_conform_finish",start)
	var method := source.substr(start,stop-start).replace("func _walk_conform_arrays(","func reference_conform(")
	method = method.replace('if hc != null and fan_safe and fan_requests > 0 and fan_requests == hc[&"miss"].size():','if false:')
	var reference_script := GDScript.new()
	reference_script.source_code = 'extends "res://world/world_builder.gd"\n'+method+HEIGHT_OVERRIDE
	assert(reference_script.reload() == OK)
	var baseline = reference_script.new()
	var optimized_script := GDScript.new()
	optimized_script.source_code = 'extends "res://world/world_builder.gd"\n'+HEIGHT_OVERRIDE
	assert(optimized_script.reload() == OK)
	var optimized = optimized_script.new()
	var terrain = load("res://world/terrain.gd").new()
	baseline.terrain = terrain
	optimized.terrain = terrain
	var fixtures := []
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--fixture="): fixtures.append(arg.trim_prefix("--fixture="))
	if fixtures.is_empty():
		for id in [125,126,128,130,150,152,154,155,156]: fixtures.append(ProjectSettings.globalize_path("res://../build/b52-audit/street-conform-%d.var" % id))
	var tested := 0
	var last_fixture := {}
	for path in fixtures:
		if not FileAccess.file_exists(path): continue
		var fixture: Dictionary = FileAccess.open(path,FileAccess.READ).get_var()
		last_fixture = fixture
		tested += int(verify(baseline,optimized,fixture,path.get_file()))
	# Different slopes/elevations retain collinear street relationships while
	# varying every height and the final skinny-face decisions deterministically.
	for seed in [731,2026,52411]:
		baseline.height_mode = seed
		optimized.height_mode = seed
		tested += int(verify(baseline,optimized,last_fixture,"random-height-%d" % seed))
	# Duplicate all source faces at the same XZ, with a different walk kind.
	# Centres then share coordinates but must retain each emitted face's lift.
	var twins: Dictionary = last_fixture.duplicate(true)
	var src: Array = last_fixture.arrays
	var copied: Array = src.duplicate(true)
	for slot in [Mesh.ARRAY_VERTEX,Mesh.ARRAY_NORMAL,Mesh.ARRAY_TEX_UV,Mesh.ARRAY_TEX_UV2]:
		var packed = src[slot].duplicate()
		packed.append_array(src[slot])
		copied[slot] = packed
	var colors: PackedColorArray = src[Mesh.ARRAY_COLOR].duplicate()
	var second_colors: PackedColorArray = colors.duplicate()
	for i in second_colors.size():
		var color := second_colors[i]
		var kind := roundi(color.a*255.0)
		if kind == optimized.STREET_KINDS.find("sidewalk"): color.a = optimized.STREET_KINDS.find("main_walk")/255.0
		elif kind == optimized.STREET_KINDS.find("main_walk"): color.a = optimized.STREET_KINDS.find("sidewalk")/255.0
		second_colors[i] = color
	colors.append_array(second_colors)
	copied[Mesh.ARRAY_COLOR] = colors
	if src[Mesh.ARRAY_INDEX] is PackedInt32Array and not src[Mesh.ARRAY_INDEX].is_empty():
		var index: PackedInt32Array = src[Mesh.ARRAY_INDEX].duplicate()
		for vi in src[Mesh.ARRAY_INDEX]: index.append(vi+src[Mesh.ARRAY_VERTEX].size())
		copied[Mesh.ARRAY_INDEX] = index
	twins.arrays = copied
	tested += int(verify(baseline,optimized,twins,"same-xz-different-kind-lift"))
	worker_contract(baseline,optimized,last_fixture)
	assert(tested > 0,"no fixture exercised a fan continuation")
	baseline.terrain = null
	optimized.terrain = null
	baseline.free()
	optimized.free()
	terrain.free()
	print("PASS full terrain sampler, randomized heights, same-XZ lifts / skinny-face flip: ",tested," resumable fixtures")
	quit()

func verify(baseline,optimized,fixture: Dictionary,label: String) -> bool:
	for host in [baseline,optimized]:
		host.falls = fixture.falls
		host._walk_ends = fixture.walk_ends
	var original_heights := {&"miss":[]}
	for point in optimized._walk_conform_need(fixture.arrays):
		original_heights[point] = optimized.surface_y(point) if optimized.height_mode > 0 else fixture.hc[point]
	var base_hc: Dictionary = original_heights.duplicate(true)
	var fast_hc: Dictionary = original_heights.duplicate(true)
	baseline.reference_conform(fixture.arrays,fixture.key,{},base_hc)
	optimized._walk_conform_arrays(fixture.arrays,fixture.key,{},fast_hc)
	assert(base_hc[&"miss"] == fast_hc[&"miss"],"missing requests changed: "+label)
	var pending: Array = base_hc[&"miss"].duplicate()
	for point in pending:
		var y: float = baseline.surface_y(point)
		if baseline.height_mode <= 0: y = fixture.hc.get(point,y)
		base_hc[point] = y
		fast_hc[point] = y
	base_hc[&"miss"] = []
	fast_hc[&"miss"] = []
	var resumable: bool = fast_hc.has(&"fan_resume")
	var at := Time.get_ticks_usec()
	var expected = baseline.reference_conform(fixture.arrays,fixture.key,{},base_hc)
	var base_us := Time.get_ticks_usec()-at
	at = Time.get_ticks_usec()
	var actual = optimized._walk_conform_arrays(fixture.arrays,fixture.key,{},fast_hc)
	var fast_us := Time.get_ticks_usec()-at
	assert(var_to_bytes(actual) == var_to_bytes(expected),"FULL STAGE BYTES CHANGED: "+label)
	assert(base_hc[&"miss"] == fast_hc[&"miss"],"final height requests changed")
	assert(not fast_hc.has(&"fan_resume"),"resume did not consume prepared buffers")
	print("FAN_FIXTURE ",label," pending=",pending.size()," resumable=",resumable," rerun_ms=",base_us/1000.0," resume_ms=",fast_us/1000.0," full_bytes_equal=true")
	return resumable

const HEIGHT_OVERRIDE := """
var height_mode := 0
func surface_y(p: Vector2, under := false) -> float:
	if height_mode <= 0: return super.surface_y(p,under)
	var rng := RandomNumberGenerator.new()
	rng.seed = height_mode
	var slope_x := rng.randf_range(-.008,.008)
	var slope_z := rng.randf_range(-.008,.008)
	var offset := rng.randf_range(-8.0,12.0)
	return offset+p.x*slope_x+p.y*slope_z+.001*sin(p.x*.031+p.y*.017)
"""

func worker_contract(baseline,optimized,fixture: Dictionary):
	var hc := {&"miss":[]}
	for point in optimized._walk_conform_need(fixture.arrays): hc[point] = optimized.surface_y(point)
	var pending_out := []
	var profile := []
	var task := WorkerThreadPool.add_task(optimized._cm_conform_work.bind(fixture.arrays,fixture.key,hc,pending_out,false,profile))
	WorkerThreadPool.wait_for_task_completion(task)
	assert(hc.has(&"fan_resume") and pending_out.size() == 1 and pending_out[0] == null,"worker did not retain pending fan buffers")
	for point in hc[&"miss"]: hc[point] = optimized.surface_y(point)
	hc[&"miss"] = []
	var complete_out := []
	task = WorkerThreadPool.add_task(optimized._cm_conform_work.bind(fixture.arrays,fixture.key,hc,complete_out,false,[]))
	WorkerThreadPool.wait_for_task_completion(task)
	var expected = baseline.reference_conform(fixture.arrays,fixture.key,{},hc.duplicate(true))
	assert(complete_out.size() == 2,"resumed worker omitted its walk scan")
	assert(var_to_bytes(complete_out[0]) == var_to_bytes(expected),"resumed worker mesh changed")
	assert(var_to_bytes(complete_out[1]) == var_to_bytes(baseline._walk_collect_scan(expected)),"resumed worker scan changed")
	print("FAN_WORKER_CONTRACT two async worker passes / mesh+walk-scan bytes equal")
