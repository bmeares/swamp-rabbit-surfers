extends SceneTree
# Run through tools/run_check.sh, or against an exported pack on an isolated Deck profile.
var host:Node
var failures:=0
var output:=""
func _initialize():call_deferred("run")
func check(ok:bool,label:String):
 print("B69_RECOVERY ","PASS " if ok else "FAIL ",label)
 if not ok:failures+=1
func until(predicate:Callable,seconds:float)->bool:
 var deadline:=Time.get_ticks_msec()+int(seconds*1000)
 while not predicate.call() and Time.get_ticks_msec()<deadline:await process_frame
 return predicate.call()
func fades()->Array:
 return host.content.find_children("*","CanvasLayer",false,false).filter(func(f):return f.get("fade")!=null)
func shot(label:String):
 if output=="" or DisplayServer.get_name()=="headless":return
 await RenderingServer.frame_post_draw
 root.get_texture().get_image().save_png(output.path_join(label+".png"))
func bridge_contacts(p:Node3D):
 var crowd:=root.get_node("Crowd")
 var traffic:Node=crowd.traffic
 var old_cars:Array[Dictionary]=traffic.cars
 var old_agents:Array[Dictionary]=crowd.agents
 var original:Vector3=p.global_position
 var point:=Vector2(-38.4,-27.0)
 var car:Dictionary={"id":6900,"dead":false,"xz":point,"yaw":0.0,"v":5.0}
 var probe_cars:Array[Dictionary]=[car]
 var probe_agents:Array[Dictionary]=[]
 traffic.cars=probe_cars
 crowd.agents=probe_agents
 var deck:float=traffic._gy(car,1.0)
 var feet:Vector3=host.ground(point,false,true,0.0)
 check(deck-feet.y>2.0,"Main Street road and underpass have separate world heights")
 p.global_position=Vector3(point.x,feet.y,point.y-2.5)
 p.parked=false
 p.contact._list_frame=-1
 p.contact.carry(.016)
 var hits:int=p.contact.hits
 p.contact.after_move(.016)
 check(p.contact.hits==hits and crowd.push_out(Vector2(p.position.x,p.position.z),.35,p.position.y)==Vector2.ZERO,"actual Main Street bridge car cannot knock or push an underpass walker")
 traffic.cars=old_cars
 crowd.agents=old_agents
 p.global_position=original
 p.contact._list_frame=-1
func run():
 for arg in OS.get_cmdline_user_args():
  if arg.begins_with("--out="):output=arg.trim_prefix("--out=")
 var music:AudioStream=load("res://assets/v3/audio/missions/gymnopedie.ogg")
 check(absf(music.get_length()-230.4)<.05,"export contains Ben Lord's complete replacement track")
 var scenes:Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://data/content/cutscenes.json"))
 check(scenes.scenes.finale.credits.any(func(card):return card.get("text", "")=="Music by Ben Lord. \"Greenville\" by Steve Eager."),"export contains the requested music credit")
 host=load("res://main.tscn").instantiate()
 root.add_child(host)
 current_scene=host
 # b93: Shannon's chapter became untimed (content/greenville_welcome/), so the timed Hard retry is exercised on Mike's first shift.
 host.save={"owned":[],"free_play":false,"difficulty":2,"position":[-76.0,1.93,-93.0],"done":[],"cutscenes_seen":["opening","pre:q_mike_pizza","meet:q_mike_pizza"],"quests":{"q_mike_pizza":{"step":0,"n":0.0,"tier":2,"v":66,"elapsed":5.0}}}
 await host.begin(false)
 var p:Node3D=host.me()
 if p.cam==null:
  p.cam=Camera3D.new()
  host.add_child(p.cam)
  p.cam.make_current()
 var c:Node=host.content
 var world:Node=host.get_node("World")
 bridge_contacts(p)
 p.parked=false
 c._mission_hit(1.0)
 check(await until(func():return not fades().is_empty(),5),"hard tour retry presents a transition")
 host.menus.open_pause()
 check(not paused and host.menus.pause_ui==null,"pause cannot stop streaming behind the retry fade")
 check(await until(func():return not c._mission_resetting,35),"hard tour restart finishes")
 check(not p.parked and fades().is_empty() and p.cam.is_current(),"retry restores control, camera and an uncovered frame")
 await shot("tour_retry_finished")
 # Stall destination streaming deliberately: the fade must have a safe exit.
 p.global_position=host.ground(Vector2(-76,-93))
 p._follow_cam(.016)
 var origin:Vector3=p.global_position
 c._mission_hit(1.0)
 check(await until(func():return not fades().is_empty(),5),"fault case starts a retry")
 var giver:Node3D=c.npcs.get("main_st_mike")
 var target:Vector2=c.xz(giver.global_position)
 var erased:=[]
 for key:Vector2i in world._built:
  if world._tile_dist(key,[target])<24:erased.append(key)
 for key in erased:world._built.erase(key)
 world.set_process(false)
 # A non-menu interruption can also pause a session; SceneTree deadlines still run.
 paused=true
 await create_timer(1.0).timeout
 check(p.parked and p.velocity==Vector3.ZERO,"panel cleanup cannot release the rider during covered loading")
 await shot("covered_unready_destination")
 check(await until(func():return not c._mission_resetting,34),"unavailable collision cannot hold an infinite black fade")
 check(fades().is_empty() and not p.parked and p.global_position.distance_to(origin)<.25,"failed landing restores the safe origin and removes its cover")
 paused=false
 world.set_process(true)
 await create_timer(.5).timeout
 await shot("safe_origin_restored")
 print("B69_RECOVERY_RESULT ","PASS" if failures==0 else "FAIL")
 quit(1 if failures else 0)
