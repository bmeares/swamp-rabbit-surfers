extends SceneTree
const GEO=preload("res://crowd/geo.gd")
var fails:=0
class Closure extends Node:
 signal closure_changed(paths: Array)
 const CLOSE_MARGIN:=10.0
 var closed: Array=[]
 var full:=false
 func is_road_closed(p: Vector2, margin:=10.0) -> bool:
  return not closed.is_empty() and p.x>=( -1000.0 if full else 70.0)-margin and p.x<=(1000.0 if full else 130.0)+margin and absf(p.y)<margin
class Rider extends Node3D:
 var mode:="walk"
 var parked:=false
 var visual:=Node3D.new()
 func _ready(): add_child(visual)
class Main extends Node3D:
 var content: Node
 var msg:=""
 var env=null
 var p: Node3D
 func ground(at: Vector2,_under:=false,_lift:=true,_near:=NAN) -> Vector3: return Vector3(at.x,0,at.y)
 func me(): return p
class CrowdStub extends Node:
 var main: Node
 var rides:={}
 var npc_by_id:={}
 var rng:=RandomNumberGenerator.new()
 func _audio(_name,_at,_amount): pass
 func say(_who,_text,_at,_secs:=4): pass
func _initialize(): call_deferred("run")
func ok(value: bool,label: String):
 print("SERVICE_CLOSURES ","PASS " if value else "FAIL ",label)
 if not value: fails+=1
func make_bus(main: Node, at:=20.0) -> Dictionary:
 var node:=Node3D.new()
 main.add_child(node)
 node.position=Vector3(at,0,0)
 var lights:=Node3D.new()
 node.add_child(lights)
 return {"node":node,"lights":lights,"skel":null,"s":at,"pause":0.0,"next":1,"steer":0.0,"door_angle":0.0,"pts":PackedVector2Array([Vector2.ZERO,Vector2(200,0)]),"cum":PackedFloat32Array([0,200]),"route":{"id":"1","name":"Test","stops":[[20.0,"A"],[80.0,"B"],[120.0,"C"],[180.0,"D"]]},"stop_xz":[Vector2(20,30)]}
func run():
 for child in root.get_children(): child.process_mode=Node.PROCESS_MODE_DISABLED
 var fixture=load("res://../tools/service_closure_fixture.gd")
 var helper=load("res://crowd/service_closure.gd")
 var events:=Closure.new()
 root.add_child(events)
 var main:=Main.new()
 root.add_child(main)
 var p:=Rider.new()
 main.add_child(p)
 main.p=p
 var bus=fixture.Bus.new()
 bus.main=main
 bus.events=events
 main.add_child(bus)
 bus.talk.visible=false
 bus.menu.visible=false
 main.content=bus
 var state:=make_bus(main)
 bus.buses=[state]
 bus._bus_tick(0.0)
 events.closed=[true]
 bus._bus_recompute_closures()
 bus._bus_tick(30.0)
 ok(state.closure_held and not events.is_road_closed(Vector2(state.node.position.x,state.node.position.z),16.1),"large-step visible bus stops before closure with full nose clearance")
 var held: float=state.s
 for i in 20: bus._bus_tick(1.0)
 ok(state.node.visible and state.s==held and state.pause>0,"bus stays visible and still, without hidden speed-up")
 ok(not bus.board(p,state) and bus.riding==null,"held bus rejects new boarding with paused-service notice")
 # Already boarded when an instant closure begins inside the bus's route position.
 events.closed=[]
 bus._bus_recompute_closures()
 state.s=100.0
 state.next=2
 bus.board(p,state)
 events.closed=[true]
 bus._bus_recompute_closures()
 ok(state.closure_held and bus.riding==state and state.node.visible and not events.is_road_closed(Vector2(state.node.position.x,state.node.position.z),16.1),"instant closure relocates occupied bus visibly outside crowd")
 ok(state.s<100 and state.next==1,"backward bus relocation selects correct future stop")
 ok(main.msg.contains("get off"),"aboard player sees why service paused and can exit")
 ok(bus.bus_key(p) and bus.riding==null and not p.parked and p.visual.visible,"rider can alight immediately during service hold")
 var backward: float=state.s
 events.closed=[]
 bus._bus_recompute_closures()
 bus._bus_tick(0.1)
 ok(state.s>backward and state.s<80,"bus reopens after backward relocation without stop snap")
 # Forward relocation must reindex a stale stop and resume without a backward snap.
 events.closed=[]
 bus._bus_recompute_closures()
 state.s=145.0
 state.next=1
 events.closed=[true]
 bus._bus_recompute_closures()
 var forward: float=state.s
 ok(forward>145 and state.next==3,"forward relocation selects next future stop")
 events.closed=[]
 bus._bus_recompute_closures()
 bus._bus_tick(0.1)
 ok(state.s>=forward and not state.closure_held,"bus reopening resumes forward without stale-stop snapback")
 # Entire route closes: prefer a safe stop curb off the route.
 state.s=100.0
 events.full=true
 events.closed=[true]
 bus._bus_recompute_closures()
 bus._bus_tick(1.0)
 var safe:=Vector2(state.node.position.x,state.node.position.z)
 ok(state.closure_held and state.node.visible and safe==Vector2(20,30) and not events.is_road_closed(safe,17),"fully closed bus route waits visibly at safe open stop curb")
 for i in 5: bus._bus_tick(10.0)
 ok(state.node.position==Vector3(20,0,30),"fully closed route never invisibly carries passengers through closure")
 events.closed=[]
 bus._bus_recompute_closures()
 bus._bus_tick(0.1)
 ok(not state.closure_held and state.s>100,"fully closed bus route resumes after reopening")
 # Trolley uses the same real hold/boarding logic while preserving its lane.
 var crowd:=CrowdStub.new()
 crowd.main=main
 main.add_child(crowd)
 var trolley=fixture.Trolley.new()
 trolley.crowd=crowd
 trolley.events=events
 crowd.add_child(trolley)
 trolley.line=GEO.line([Vector2.ZERO,Vector2(200,0)])
 trolley.stops=[[20.0,"A"],[80.0,"B"],[120.0,"C"],[180.0,"D"]]
 trolley.t=make_bus(main,20)
 trolley.t.v=5.0
 trolley.t.xz=Vector2(20,1.8)
 trolley.t.rang=false
 events.full=false
 events.closed=[true]
 trolley._recompute_spans()
 trolley.tick(30,Vector2(500,500))
 ok(trolley.t.closure_held and trolley.t.node.visible and not trolley.hidden_by_closure and not events.is_road_closed(trolley.t.xz,16.1),"visible trolley holds before closure without hidden detour")
 events.closed=[]
 trolley._recompute_spans()
 trolley.t.s=100.0
 trolley.t.next=2
 bus.board(p,trolley.t)
 events.closed=[true]
 trolley._recompute_spans()
 trolley.tick(0.1,Vector2(500,500))
 ok(trolley.riding_me() and trolley.t.closure_held and not events.is_road_closed(trolley.t.xz,16.1),"occupied trolley obeys instant closure without rider exemption")
 ok(trolley.t.s<100 and trolley.t.next==1,"backward trolley relocation selects correct future stop")
 ok(bus.bus_key(p) and bus.riding==null,"trolley rider can alight during service hold")
 p.position=trolley.t.node.position
 ok(trolley.use(p) and bus.riding==null,"held trolley reports paused service instead of boarding")
 events.closed=[]
 trolley._recompute_spans()
 backward=trolley.t.s
 trolley.tick(0.1,Vector2(500,500))
 ok(trolley.t.s>backward and trolley.t.s<80,"trolley reopens after backward relocation without stop snap")
 trolley.t.s=145
 trolley.t.next=1
 events.closed=[true]
 trolley._recompute_spans()
 forward=trolley.t.s
 ok(forward>145 and trolley.t.next==3,"forward trolley relocation selects next future stop")
 events.closed=[]
 trolley._recompute_spans()
 trolley.tick(0.1,Vector2(500,500))
 ok(trolley.t.s>=forward and not trolley.t.closure_held,"trolley resumes forward after reopening")
 trolley.t.s=100
 events.full=true
 events.closed=[true]
 trolley._recompute_spans()
 trolley.tick(0.1,Vector2(500,500))
 ok(trolley.t.node.visible and trolley.t.closure_held and not events.is_road_closed(trolley.t.xz,17),"fully closed trolley route stages outside festival footprint")
 var wrap: Dictionary=helper.advance(195,50,200,[[0.0,50.0]])
 ok(wrap.held and wrap.s<200,"closure across route wrap cannot be jumped with a large step")
 var valid: Callable=func(at: Vector2): return at.x<0
 var off: Vector2=helper.safe_point(events,Vector2(100,0),17,valid,[])
 ok(off.is_finite() and off.x<0 and not events.is_road_closed(off,17),"off-route fallback rejects blocked/building staging candidates")
 print("SERVICE_CLOSURES COMPLETE failures=",fails)
 quit(int(fails>0))
