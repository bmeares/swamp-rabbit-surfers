extends SceneTree
# Off-tree streaming-step regression; never builds the world or writes shipped data.
var fails := 0
var events: Array = []
class Payload extends RefCounted:
 var bytes := PackedByteArray()
 func _init(): bytes.resize(1024*1024)
func ok(c: bool, what: String):
 print(("PASS " if c else "FAIL ")+what)
 if not c: fails+=1
func _initialize(): call_deferred("run")
func record(label: String):
 events.append(label)
 return null
func single(left: int):
 events.append("S%d" % left)
 return [single.bind(left-1)] if left>1 else null
func nested():
 events.append("nested")
 return [record.bind("C"),record.bind("D")]
func multiple():
 events.append("expand")
 return [record.bind("A"),nested]
func append_wait(c: Dictionary, left: int):
 events.append("wait%d" % left)
 if left>0: c.items.append(append_wait.bind(c,left-1))
 return null
func actual_wait(world: Node, id: int):
 events.append("actual_wait")
 return world._cm_yield(id)
func payload_start(_payload: Payload):
 events.append("payload")
 return [record.bind("released")]
func payload_case() -> Dictionary:
 var payload:=Payload.new()
 return {"case":{"items":[payload_start.bind(payload),record.bind("tail")],"i":0},"weak":weakref(payload)}
func finish(world: Node, c: Dictionary) -> int:
 var steps := 0
 while world._step(c):
  steps+=1
  if steps>100: break
 return steps
func run():
 for child in root.get_children(): child.process_mode=Node.PROCESS_MODE_DISABLED
 var world: Node = load("res://world/world_builder.gd").new()
 world.pump_prof=false
 var c: Dictionary={"items":[single.bind(3),record.bind("tail")],"i":0}
 var count:=finish(world,c)
 ok(count==4 and events==["S3","S2","S1","tail"],"single continuation preserves order and once-only execution")
 ok(c.items.size()==2,"single continuations replace their slot without historical growth")
 events.clear()
 c={"items":[multiple,record.bind("tail")],"i":0}
 count=finish(world,c)
 ok(count==6 and events==["expand","A","nested","C","D","tail"],"nested multiple continuations preserve insertion order")
 events.clear()
 c={"items":[],"i":0}
 c.items=[append_wait.bind(c,1),record.bind("tail")]
 count=finish(world,c)
 ok(count==3 and events==["wait1","tail","wait0"],"self-appending worker wait runs after remaining items")
 # Bound Dictionary points back to its item array; drop the consumed callbacks explicitly in this fixture.
 c.items.clear()
 events.clear()
 c={"items":[actual_wait.bind(world,999),record.bind("tail")],"i":0}
 world._cur=c
 world._in_pump=true
 world._cm_rot=0
 count=finish(world,c)
 ok(count==3 and events==["actual_wait","tail"],"actual cm_yield rotation preserves remaining-item order")
 events.clear()
 c={"items":[actual_wait.bind(world,999)],"i":0}
 world._cur=c
 world._cm_rot=0
 world._cm_wait=false
 ok(world._step(c) and world._cm_wait and c.i==0 and c.items.size()==1,"actual last worker wait yields without growing items")
 finish(world,c)
 world._cur={}
 world._in_pump=false
 events.clear()
 var holder:=payload_case()
 var weak: WeakRef=holder.weak
 c=holder.case
 ok(world._step(c),"bound payload emitter schedules continuation")
 ok(weak.get_ref()==null,"consumed bound payload releases before tile completion")
 finish(world,c)
 ok(events==["payload","released","tail"],"payload replacement preserves continuation and tail order")
 events.clear()
 c={"items":[single.bind(2),multiple,record.bind("tail")],"i":0}
 count=finish(world,c)
 ok(count==8 and events==["S2","S1","expand","A","nested","C","D","tail"],"mixed single and multiple continuation semantics match")
 world.free()
 print("STREAM_STEP_CHECK ","PASS" if fails==0 else "FAIL")
 quit(0 if fails==0 else 1)
