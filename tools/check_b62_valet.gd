extends SceneTree
var failures:=0
class MainStub extends Node:
 var save:={"difficulty":0}
class LifeStub extends Node:
 var main: Node
 var result:={}
 func finish_bike_valet(passed: bool, returned: int, mistakes: int): result={"passed":passed,"returned":returned,"mistakes":mistakes}
 func end_story_concert(): pass
 func close_panel(): pass
func check(ok: bool, label: String):
 print("VALET ","PASS " if ok else "FAIL ",label)
 if not ok: failures+=1
func _initialize(): call_deferred("run")
func run():
 var script=load("res://ui/bike_valet.gd")
 var previous_goal:=0
 for tier in 3:
  var main:=MainStub.new(); main.save.difficulty=tier; root.add_child(main)
  var life:=LifeStub.new(); life.main=main; root.add_child(life)
  var valet=script.new(); valet.life=life; root.add_child(valet); valet.set_process(false)
  check(not valet.running and valet.elapsed==0, "clock waits for explicit Start")
  check(int(valet.config.goal)>previous_goal, "return workload scales at tier %d" % tier); previous_goal=int(valet.config.goal)
  valet.begin_shift()
  Input.action_press("move_right"); valet._process(.14); valet._process(.14); Input.action_release("move_right")
  check(valet.courier==Vector2i(6,3),"held movement advances through legal aisle cells")
  var pad:=InputEventJoypadButton.new(); pad.button_index=JOY_BUTTON_DPAD_LEFT; pad.pressed=true; valet._input(pad)
  valet._process(.14); valet._process(.14); pad.pressed=false; valet._input(pad)
  check(valet.courier==Vector2i(4,3) and valet.pad_direction==Vector2i.ZERO,"D-pad repeats while held and stops on release")
  var path: Array=valet.path_to(Vector2i(8,3))
  var legal:=true
  var prior: Vector2i=valet.courier
  for at: Vector2i in path:
   if prior.distance_to(at)!=1.0: legal=false
   for slot in valet.racks.size():
    if at==valet.rack_cell(slot): legal=false
   prior=at
  check(legal and prior==Vector2i(8,3),"click route walks adjacent cells and never crosses racks")
  valet.courier=Vector2i(0,3); valet.interact()
  var first: Dictionary=valet.job(valet.carrying)
  valet.courier=valet.rack_cell(1)+Vector2i.DOWN; valet.interact()
  check(valet.carrying==int(first.id) and valet.racks[1]==-1 and valet.served==0, "wrong rack rejects bike and keeps its ticket")
  valet.courier=Vector2i(8,3); valet.interact()
  check(valet.served==0 and valet.carrying>=0,"unparked bike cannot satisfy pickup")
  var guard:=0
  while not valet.finished and guard<400:
   if valet.carrying>=0:
    var j: Dictionary=valet.job(valet.carrying)
    valet.courier=valet.rack_cell(int(j.slot))+Vector2i(0,1 if int(j.slot)<3 else -1) if j.state=="carry_in" else Vector2i(8,3)
    valet.interact()
   else:
    var waiting: Dictionary={}
    for j in valet.jobs:
     if j.state=="pickup": waiting=j; break
    if not waiting.is_empty():
     valet.courier=valet.rack_cell(int(waiting.slot))+Vector2i(0,1 if int(waiting.slot)<3 else -1); valet.interact()
    else:
     valet.courier=Vector2i(0,3); valet.interact()
   valet.tick(1.5); guard+=1
  await process_frame
  check(not life.result.is_empty() and life.result.passed and valet.served==int(valet.config.customers), "tier %d: multi-customer carry / park / retrieve / return shift completes" % tier)
  valet.queue_free(); life.queue_free(); main.queue_free(); await process_frame
 var main:=MainStub.new(); root.add_child(main)
 var life:=LifeStub.new(); life.main=main; root.add_child(life)
 var idle=script.new(); idle.life=life; root.add_child(idle); idle.set_process(false); idle.begin_shift()
 idle.tick(96); await process_frame
 check(idle.finished and not life.result.passed and idle.served==0,"ignoring the queue expires requests and fails the shift")
 idle.queue_free(); life.queue_free(); main.queue_free()
 print("VALET DONE failures=",failures); quit(1 if failures else 0)
