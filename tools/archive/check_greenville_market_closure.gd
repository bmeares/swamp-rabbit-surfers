extends SceneTree
# ARCHIVED b93: tests greenville_street_lease.gd, deleted in b93; see check_b87_racing_stream_focus (Cup street lease)
class TinyCrowd extends Node:
 var main: Node
 var _zones: Dictionary={}
var failures:=0
func _initialize(): call_deferred("run")
func check(ok: bool,label: String):
 print("MARKET_CLOSURE ","PASS " if ok else "FAIL ",label)
 if not ok: failures+=1
func run():
 for node in root.get_children(): node.process_mode=Node.PROCESS_MODE_DISABLED
 var fx=load("res://../tools/party_bots_fixture.gd")
 var world=fx.World.new();world.name="Main";root.add_child(world)
 var events: Node=root.get_node("Events")
 var before: Dictionary=events.closure_holds.duplicate(true)
 var definitions: Array=events.defs.keys().duplicate();var calendar_order: Array=events.order.duplicate()
 var prior:=PackedVector2Array([Vector2(10,10),Vector2(30,10)])
 events.hold_closure("qa_unrelated",prior,"christmas_parade")
 var crowd:=TinyCrowd.new();crowd.main=world;world.add_child(crowd)
 var traffic=load("res://crowd/traffic.gd").new();traffic.crowd=crowd;world.add_child(traffic)
 var center:=preload("res://party/greenville_routes.gd").MARKET[2]
 var inside: Dictionary={"id":1,"xz":center,"holds":[],"node":null,"dead":false}
 var outside: Dictionary={"id":2,"xz":Vector2(900,900),"holds":[],"node":null,"dead":false}
 traffic.cars.assign([inside,outside])
 events.closure_changed.connect(traffic._on_closure_changed)
 var first=load("res://party/greenville_street_lease.gd").new();world.add_child(first);first.close_street(world)
 check(events.is_road_closed(center),"actual Main Street relay corridor closes through Events API")
 check(events.is_road_closed(Vector2(20,10)),"unrelated existing closure remains closed")
 check(not traffic.cars.has(inside) and traffic.cars.has(outside),"closure removes inside cars from logical contact lists and preserves outside traffic")
 check(events.order==calendar_order,"relay closure does not activate or reorder calendar events")
 var second=load("res://party/greenville_street_lease.gd").new();world.add_child(second);second.close_street(world)
 first.free()
 check(events.is_road_closed(center),"deferred old-round cleanup cannot reopen the next relay's street")
 second.free()
 check(not events.is_road_closed(center) and events.is_road_closed(Vector2(20,10)),"final cleanup opens only relay corridor and retains prior closure")
 check(events.defs.keys()==definitions,"temporary relay label leaves no event definition behind")
 events.release_closure("qa_unrelated")
 check(events.closure_holds==before,"closure hold data restores exactly after the round")
 world.free();await process_frame
 print("MARKET_CLOSURE_RESULT failures=",failures)
 quit(failures)
