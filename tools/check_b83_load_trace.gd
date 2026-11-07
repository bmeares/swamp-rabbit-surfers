extends "res://../tools/profile_b83_party.gd"
var trace_failures:=0
class FakeWorld extends Node3D:
 var stats: Dictionary={"ms":{"terrain":12,"json":3},"mem":{"terrain":[123.0,456.0]}}
 var bc_stats: Dictionary={"loaded":"verified fixture"}
 var cache_stats: Dictionary={"loaded":2,"saved":0}
 func _ready():
  for index in 20:add_child(Node3D.new())
func check(ok: bool,label: String):
 print("LOAD_TRACE83 ","PASS " if ok else "FAIL ",label)
 if not ok:trace_failures+=1
func run():
 for node in root.find_children("*","Node",true,false):node.process_mode=Node.PROCESS_MODE_DISABLED
 host=Node3D.new();host.name="Main";root.add_child(host)
 _load_started_us=Time.get_ticks_usec();_tracing_load=true;node_added.connect(load_child_added)
 var world:=FakeWorld.new();world.name="World";host.add_child(world)
 var direct:=Node.new();direct.name="Community";host.add_child(direct)
 var outside:=Node.new();root.add_child(outside)
 _tracing_load=false;node_added.disconnect(load_child_added);capture_load_trace()
 check(report.load_direct_main_children.size()==2,"trace excludes twenty nested nodes and unrelated root nodes")
 check(report.load_direct_main_children.all(func(row):return float(row.ready_ms)>=float(row.added_ms) and float(row.added_ms)>=0 and float(row.ready_duration_ms)>=0),"direct-child added/ready timestamps use a monotonic launch-relative clock")
 check(report.world_stage_ms=={"terrain":12,"json":3} and report.world_build_cache.loaded=="verified fixture" and report.world_tile_cache.loaded==2,"world stage and cache attribution is captured in report")
 world.stats.ms.terrain=99;check(report.world_stage_ms.terrain==12,"report retains an independent copy of completed world timing")
 outside.free();host.free();await process_frame;print("LOAD_TRACE83_RESULT checks=4 failures=",trace_failures);quit(trace_failures)
