extends SceneTree
func _initialize():call_deferred("run")
func run():
 var road=load("res://content/road_guidance.gd").new()
 while road.thread.is_alive():await process_frame
 var started:=Time.get_ticks_usec()
 road.update(Vector2(-1088.7,-736.1),Vector2(-3545.3,-9159.1),1)
 var elapsed:=Time.get_ticks_usec()-started
 print("B23_ROUTE points=",road.points.size()," route=",road.path.size()," miles=",road.remaining/1609.344," update_ms=",elapsed/1000.0)
 var good:bool=road.path.size()>100 and road.remaining>8000 and road.remaining<20000
 print("B23_ROUTE ","PASS" if good else "FAIL")
 road=null
 quit(0 if good else 1)
