extends Node
# A race owns only its temporary closure; calendar festivals keep their own holds.
var _events: WeakRef
var _key:=""
func close_route(party: Node,points: Array,title: String):
 var events:=party.get_node_or_null("/root/Events")
 if not is_instance_valid(events) or not events.has_method("hold_closure") or points.size()<3:return
 var path:=PackedVector2Array()
 for point: Vector3 in points:path.append(Vector2(point.x,point.z))
 path.append(path[0])
 _key="greenville_race_%d"%get_instance_id();_events=weakref(events)
 events.defs[_key]={"content":{"display_name":title}}
 events.hold_closure(_key,path,_key)
 # Party may begin after a traffic pool was initialized inside a newly closed lane.
 var crowd:=party.get_node_or_null("/root/Crowd")
 var traffic: Node=crowd.get("traffic") if is_instance_valid(crowd) else null
 if is_instance_valid(traffic) and traffic.has_method("_on_closure_changed"):traffic._on_closure_changed(events.closures())
func _exit_tree():
 var events: Node=_events.get_ref() if _events else null
 if is_instance_valid(events) and _key!="":events.release_closure(_key);events.defs.erase(_key)
