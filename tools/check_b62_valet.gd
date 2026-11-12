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
  var valet=script.new(); valet.life=life; valet.rules.setup(tier,62+tier); root.add_child(valet); valet.set_process(false)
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
  valet.tick(200.0)
  check(valet.elapsed==0.0 and valet.jobs.size()==1 and not valet.finished,"first bike is untimed and prevents extra arrivals")
  valet.courier=Vector2i(0,3)
  var space:=InputEventKey.new(); space.physical_keycode=KEY_SPACE; space.pressed=true; valet._input(space)
  var first: Dictionary=valet.job(valet.carrying)
  check(first.state=="carry_in" and first.slot==-1,"Space collects a bike without an assigned rack")
  valet.courier=Vector2i(8,3); valet.interact()
  check(valet.served==0 and valet.carrying>=0,"unparked bike cannot satisfy pickup")
  valet.courier=valet.rack_cell(1)+Vector2i.DOWN; valet.interact()
  check(valet.carrying==-1 and valet.racks[1]==int(first.id) and first.slot==1 and valet.mistakes==0,"any open rack accepts the bike and remembers its ticket")
  valet.tick(0.0)
  valet.interact()
  valet.courier=valet.rack_cell(2)+Vector2i.DOWN; valet.interact()
  check(valet.racks[1]==-1 and valet.racks[2]==int(first.id) and first.slot==2 and first.state=="pickup","moving a requested bike updates its rack and keeps its owner ticket")
  valet.interact(); valet.courier=Vector2i(8,3); valet._input(space)
  check(valet.served==1 and not valet.tutorial and first.state=="done","Space returns the matching bike and starts the timed shift")
  var guard:=0
  # Since the fun rework, Y only walks during the timed shift; the player presses A.
  # A strong player reads the claim tag instead of waiting for the rack hint.
  while not valet.finished and guard<5000:
   if valet.route.is_empty():
    valet.interact()
    var owners: Array=valet.rules.waiting_owners().filter(func(q): return q.state=="pickup")
    if valet.next_task().cell.x<0 and not owners.is_empty() and valet.carrying<0: valet.route_to(valet.rack_cell(int(owners[0].slot)),false)
    else: valet.go_to_task()
   valet._process(.14)
   guard+=1
  await create_timer(valet.FINISH_DELAY+.3).timeout
  check(not life.result.is_empty() and life.result.passed and valet.served>=int(valet.config.customers)-1, "tier %d: Y-guided walking plus A returns nearly every bike (%d of %d)" % [tier,valet.served,int(valet.config.customers)])
  valet.queue_free(); life.queue_free(); main.queue_free(); await process_frame
 var main:=MainStub.new(); root.add_child(main)
 var life:=LifeStub.new(); life.main=main; root.add_child(life)
 var idle=script.new(); idle.life=life; root.add_child(idle); idle.set_process(false); idle.begin_shift()
 idle.rules.tutorial=false; idle.tick(float(idle.config.duration)+1.0); await create_timer(idle.FINISH_DELAY+.3).timeout
 check(idle.finished and not life.result.passed and idle.served==0,"ignoring the queue expires requests and fails the shift")
 idle.queue_free(); life.queue_free(); main.queue_free()
 print("VALET DONE failures=",failures); quit(1 if failures else 0)
