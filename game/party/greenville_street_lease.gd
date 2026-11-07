extends Node
# Use Greenville's closure system so cars, parked bays, buses and the trolley
# stop treating this street as drivable. No hidden cars retain logical contact.
var _events: WeakRef
var _key:=""
func close_street(party: Node):
 var events:=party.get_node_or_null("/root/Events")
 if not is_instance_valid(events) or not events.has_method("hold_closure"): return
 var route: Array=preload("res://party/greenville_routes.gd").MARKET
 var direction: Vector2=(route.back()-route[0]).normalized()
 var path:=PackedVector2Array([route[0]-direction*18])
 for at: Vector2 in route: path.append(at)
 path.append(route.back()+direction*18)
 _key="cup_market_%d" % get_instance_id();_events=weakref(events)
 # A separate temporary label keeps an already-active Saturday Market's wider
 # closure intact. It never joins the event calendar/order or awards progress.
 events.defs[_key]={"content":{"display_name":"Main Street Market Relay"}}
 events.hold_closure(_key,path,_key)
 var crowd:=party.get_node_or_null("/root/Crowd")
 var traffic: Node=crowd.get("traffic") if is_instance_valid(crowd) else null
 if is_instance_valid(traffic) and traffic.has_method("_on_closure_changed"):
  traffic._on_closure_changed(events.closures())
func _exit_tree():
 var events: Node=_events.get_ref() if _events else null
 if is_instance_valid(events) and _key!="":
  events.release_closure(_key);events.defs.erase(_key)
