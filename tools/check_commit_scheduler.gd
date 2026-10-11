extends SceneTree
# Commit concurrency regression: normal and conform workers share one cap;
# prepared conform work takes the next released slot before new normals.
var failed := false
func check(ok: bool,message: String):
 print("COMMIT_SCHEDULER ","PASS" if ok else "FAIL"," ",message)
 failed=failed or not ok
func hold(gate: Semaphore): gate.wait()
func _initialize(): call_deferred("run")
func run():
 var w = load("res://world/world_builder.gd").new()
 var gate := Semaphore.new()
 for i in w.CM_MAX:
  w._cm_jobs[i]={"task":WorkerThreadPool.add_task(hold.bind(gate)),"stage":0,"k":Vector2i.ZERO,"out":[]}
 var arrays := []
 arrays.resize(Mesh.ARRAY_MAX)
 arrays[Mesh.ARRAY_VERTEX]=PackedVector3Array([Vector3.ZERO,Vector3.RIGHT,Vector3.FORWARD])
 arrays[Mesh.ARRAY_COLOR]=PackedColorArray([w._street_col("parking"),w._street_col("parking"),w._street_col("parking")])
 var pending := {"key":"streets|0|0","e":[],"k":Vector2i.ZERO,"task":-1,"stage":1,"hc":{},"out":[],"out2":[]}
 w._cm_jobs[10]=pending
 w._cm_conform_start(pending,arrays)
 check(pending.task==-1 and pending.has("conform_arrays") and w._cm_inflight()==w.CM_MAX,"prepared conform waits when all four worker slots are occupied")
 var st := SurfaceTool.new()
 st.begin(Mesh.PRIMITIVE_TRIANGLES)
 for p in [Vector3.ZERO,Vector3.RIGHT,Vector3.FORWARD]: st.add_vertex(p)
 var normal := {"e":[st],"task":-1,"stage":0,"out":[],"streets":false,"k":Vector2i.ZERO}
 w._cm_jobs[11]=normal
 w._cm_fill()
 check(pending.task==-1 and normal.task==-1,"filling a saturated pool launches neither stage")
 gate.post()
 var deadline := Time.get_ticks_msec()+3000
 while w._cm_inflight()>=w.CM_MAX and Time.get_ticks_msec()<deadline: await process_frame
 w._cm_fill()
 check(pending.task>=0 and not pending.has("conform_arrays") and normal.task==-1,"released slot prioritizes prepared conform before new normal work")
 for i in w.CM_MAX-1: gate.post()
 for j in w._cm_jobs.values():
  if j.task>=0: WorkerThreadPool.wait_for_task_completion(j.task)
 check(pending.out2.size()>=2 and pending.hc[&"miss"].is_empty(),"queued conform completes its original arrays/scan without missing heights")
 w._cm_jobs.clear()
 w.free()
 quit(1 if failed else 0)
