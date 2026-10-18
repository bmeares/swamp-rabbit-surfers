extends SceneTree
# Compare identical real-terrain street geometry with and without one-slice
# sampling memoization. No world boot, GPU or user save required.
class CountingTerrain extends Node3D:
	var source: Node
	var origin := Vector2.ZERO
	var px := 4.0
	var calls := 0
	func height(x: float,z: float) -> float:
		calls+=1
		return source.height(x,z)
	func s_main_bridge_grade(p: Vector2) -> Vector2: return source.s_main_bridge_grade(p)

var failed := false
func check(ok: bool,message: String):
	print("SURFACE_MEMO %s %s" % ["PASS" if ok else "FAIL",message])
	failed=failed or not ok
func _initialize(): call_deferred("run")
func emit(builder, terrain: CountingTerrain) -> Dictionary:
	var w=load(builder).new() if builder is String else builder.new()
	w.terrain=terrain
	w.fx_quality="Ultra"
	var lines := []
	for row in 12:
		var pts := PackedVector2Array()
		for column in 25:
			pts.append(Vector2(75.37+float(row)*5.1+sin(column*.21)*2.5,-900.63+float(column)*4.0))
		lines.append(pts)
	w._ribbons("sidewalk",lines,4.5,w.Y.sidewalk,Color.WHITE)
	terrain.calls=0
	var t0:=Time.get_ticks_usec()
	var slices:=0
	for batch: Array in w._later.values():
		for job: Callable in batch:
			var todo: Array=job.call()
			slices+=1
			while not todo.is_empty():
				var next: Callable=todo.pop_back()
				todo.append_array(next.call())
				slices+=1
	var ms: float=(Time.get_ticks_usec()-t0)/1000.0
	var geometry := {}
	var triangles := 0
	for key: String in w.sts:
		var arrays: Array=w.sts[key][0].commit_to_arrays()
		geometry[key]=arrays
		triangles+=arrays[Mesh.ARRAY_VERTEX].size()/3
	var clean: bool = not w._surface_memo_active and w._surface_memo.is_empty() if w.get("_surface_memo") is Dictionary else true
	var result := {"ms":ms,"calls":terrain.calls,"geometry":geometry,"triangles":triangles,"slices":slices,"clean":clean}
	w.free()
	return result
func run():
	var terrain := CountingTerrain.new()
	terrain.source=load("res://world/terrain.gd").new()
	terrain.origin=terrain.source.origin
	terrain.px=terrain.source.px
	# The reference runs the same geometry algorithm with direct sampling.
	# An optional historical builder also permits before/after timing audits.
	var baseline = GDScript.new()
	baseline.source_code="extends \"res://world/world_builder.gd\"\nfunc _surface_sample(p: Vector2, under := false) -> float:\n\treturn surface_y(p,under)\n"
	if baseline.reload()!=OK:
		quit(1)
		return
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--baseline="): baseline=arg.trim_prefix("--baseline=")
	if baseline is String and not FileAccess.file_exists(baseline):
		push_error("Supply --baseline=path/to/pre-memo/world_builder.gd")
		quit(1)
		return
	var before := emit(baseline,terrain)
	var after := emit("res://world/world_builder.gd",terrain)
	check(before.geometry==after.geometry,"every emitted vertex, paint UV, color and triangle remains identical")
	check(after.calls<before.calls and after.clean,"sampling reuse reduces terrain calls and no memo survives an emitter yield")
	print("SURFACE_MEMO BENCH before_ms=",before.ms," after_ms=",after.ms," before_calls=",before.calls," after_calls=",after.calls," triangles=",after.triangles," slices=",after.slices)
	# A new emission after a terrain edit must observe the current raster.
	terrain.source.img.fill(Color(5,0,0))
	var changed := emit("res://world/world_builder.gd",terrain)
	check(changed.geometry!=after.geometry and changed.clean,"a later emitter observes changed ground rather than stale cached heights")
	terrain.source.free()
	terrain.free()
	quit(1 if failed else 0)
