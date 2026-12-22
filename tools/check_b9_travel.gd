extends SceneTree
var failed:=[]
func check(ok:bool,reason:String):
 if not ok:failed.append(reason);push_error(reason)
func _initialize():call_deferred("run")
func run():
 var env=load("res://world/env.gd");env.save_quality("Basic")
 var main:Node3D=load("res://main.tscn").instantiate();root.add_child(main)
 main._offline()
 var deadline:=Time.get_ticks_msec()+150000
 while not main.world_ready and Time.get_ticks_msec()<deadline:await process_frame
 check(main.world_ready,"World must load")
 if not main.world_ready:quit(1);return
 main.menus.hide_title()
 await process_frame
 var id:=main.multiplayer.get_unique_id()
 main.trial[id]={"next":1,"t0":0};main.set_free_play(false)
 check(main._travel_allowed(id),"Mini-games must allow fast travel")
 main.save.quests = {"q_mike_pizza": {"step":0}}
 main.econ[id] = main.save
 check(not main._travel_allowed(id),"Active story mission blocks fast travel")
 main.save.quests.clear()
 main.set_free_play(true)
 check(main._travel_allowed(id),"Free play must allow mini-game travel")
 main.fly[id]={"done":true,"flying":false,"n":0,"caught":0,"at":INF};main.dlv[id]={}
 main._cancel_travel_game(id)
 check(not main.busy(id),"Travel must cancel server mini-game state")
 var p:Node3D=main.me();var origin:=p.global_position
 var w:Node3D=main.get_node("World")
 var q:Vector2=main._travel_open_xz(Vector2(-25,66))
 check(q.is_finite(),"Falls destination must have a safe landing")
 await main.teleport(Vector3(q.x,0,q.y))
 check(not main.travel_pending,"Travel must finish streaming")
 check(not p.parked,"Travel must restore control")
 check(Vector2(p.position.x,p.position.z).distance_to(q)<1,"Travel must reach destination")
 check(w.ring_progress(q,100,true)==1,"Travel must reveal only after nearby assets load")
 check(not main.menus._travel_cover.visible,"Transition must close")
 print("B9_TRAVEL ","PASS" if failed.is_empty() else "FAIL"," from=",origin," to=",p.global_position," failures=",failed)
 quit(int(not failed.is_empty()))
