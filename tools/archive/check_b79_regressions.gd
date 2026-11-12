extends SceneTree
# ARCHIVED b93: starts the unreachable jetpack_race kind; see check_cup_jetpack_motion
var failures:=0
var party: Node
var world: Node
func _initialize(): call_deferred("run")
func check(ok: bool,label: String):
 print("B79_REGRESSION ","PASS " if ok else "FAIL ",label)
 if not ok: failures+=1
func options(items:=true) -> Dictionary:
 return {"items":items,"participants":[{"type":"human","id":"1"},{"type":"human","id":"2"},{"type":"open"},{"type":"open"},{"type":"open"},{"type":"open"}]}
func start(kind: String,course: String,items:=true):
 party.stop_round(); await process_frame
 check(party.start_round(kind,course,options(items)),kind+" "+course+" starts")
 party.state.phase="playing"; party._prepare()
func run():
 for child in root.get_children(): child.process_mode=Node.PROCESS_MODE_DISABLED
 var fx=load("res://../tools/party_bots_fixture.gd")
 world=fx.World.new(); world.name="Main"; root.add_child(world); current_scene=world
 for index in 2:
  var rider=fx.Human.new(); rider.name=str(index+1); world.players.add_child(rider)
 party=load("res://party/competition.gd").new(); party.name="Party"; party.main=world; world.party=party; world.add_child(party); party.set_physics_process(false)
 var rider: Node3D=world.players.get_node("1")
 for course in party.COURSES:
  await start("jetpack_race",course)
  var flight: RefCounted=party._game_module()
  check(flight.has_method("play_bounds") and flight.has_method("ceiling_y"),course+" exposes flight envelope")
  if not flight.has_method("play_bounds"): continue
  var bounds: Rect2=flight.play_bounds()
  var row: Dictionary=party.state.roster["1"]
  var farthest:=0
  var radius:=0.0
  for i in party.rings.size():
   var at: Vector3=party.rings[i]
   var distance:=Vector2(at.x,at.z).distance_to(flight.center())
   if distance>radius: radius=distance; farthest=i
  check(radius>110,course+" actually extends beyond the retired 110m rescue circle")
  var far: Vector3=party.rings[farthest]
  rider.position=far; row.last=[]
  flight.tick(.016,party._riders())
  check(rider.position.is_equal_approx(far) and row.collected.has(farthest),course+" far hoop stays playable and scores")
  var safe_y: float=party.rings[0].y
  var points: Array=[Vector2(bounds.position.x-2,bounds.get_center().y),Vector2(bounds.end.x+2,bounds.get_center().y),Vector2(bounds.get_center().x,bounds.position.y-2),Vector2(bounds.get_center().x,bounds.end.y+2)]
  for edge in points.size():
   var count: int=row.points
   rider.position=Vector3(points[edge].x,safe_y,points[edge].y); row.last=[]
   flight.tick(.016,party._riders())
   check(bounds.has_point(Vector2(rider.position.x,rider.position.z)) and rider.position.is_finite(),course+" outside edge %d rescues into expanded envelope" % edge)
   check(int(row.points)==count,course+" edge rescue does not sweep/award hoops")
  var count: int=row.points
  rider.position=Vector3(NAN,NAN,NAN)
  flight.tick(.016,party._riders())
  check(rider.position.is_finite() and int(row.points)==count,course+" invalid position safely rebases without points")
  var limit: float=flight.ceiling_y(party.rings[0])
  rider.position=Vector3(party.rings[0].x,limit+10,party.rings[0].z); rider.velocity.y=9
  flight.prepare_rider(rider,row)
  check(is_equal_approx(rider.position.y,limit) and rider.velocity.y<=0,course+" owned rider obeys the expanded world-height ceiling")
  rider.position=far; row.collected=[]; row.last=[]; row.ring=1; row.points=0
  party.state.phase="countdown"; party.state.countdown=2.0
  party._physics_process(.1)
  check(row.points==0 and row.collected.is_empty(),course+" countdown cannot award treasure")
  party.state.phase="playing"
  var elapsed: float=party.state.elapsed; var clock: float=party._clock
  paused=true; party._physics_process(.5)
  check(row.points==0 and float(party.state.elapsed)==elapsed and party._clock==clock,course+" host pause holds collection and both clocks")
  paused=false; party._physics_process(.016)
  check(row.collected.has(farthest),course+" unpause resumes collection from unchanged position")
  # A large discontinuity rebases instead of awarding a swept arrival.
  row.collected=[]; row.points=0; row.last=[party.rings[0].x,party.rings[0].y,party.rings[0].z]
  rider.position=party.rings[3]
  flight.tick(.016,party._riders())
  check(row.points==0,course+" large jump cannot immediately sweep distant treasure")
  flight.tick(.016,party._riders())
  check(row.collected.has(3),course+" valid subsequent sample recovers after rejected jump")
 party.stop_round(); world.queue_free(); await process_frame
 print("B79_REGRESSION_RESULT failures=",failures)
 quit(failures)
