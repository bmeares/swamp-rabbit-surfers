extends SceneTree
# ARCHIVED b93: starts the unreachable jetpack_race kind (jetpack_games.gd deleted in b93); see check_cup_jetpack_motion (Cup jetpack item)
var failures:=0
func _initialize(): call_deferred("run")
func check(value: bool,label: String):
 print("B79_FLIGHT ","PASS " if value else "FAIL ",label)
 if not value: failures+=1
func run():
 for node in root.get_children(): node.set_process(false); node.set_physics_process(false)
 var fx=load("res://../tools/party_bots_fixture.gd")
 var world=fx.World.new(); world.name="Main"; root.add_child(world)
 var human=fx.Human.new(); human.name="1"; world.players.add_child(human)
 var party=load("res://party/competition.gd").new(); party.main=world; world.party=party; world.add_child(party); party.set_physics_process(false)
 for course in ["unity","falls","downtown"]:
  check(party.start_round("jetpack_race",course,{"participants":[{"type":"human","id":"1"}]}),course+" starts")
  var module: RefCounted=party._game_module()
  var points: Array=module.flight_points()
  var framed: Array=module.camera_points()
  check(framed.size()==8 and module.flight_points().size()==7,course+" camera framing never appends invisible collectible hoops")
  var nearest:=INF; var span:=Rect2(Vector2(points[0].x,points[0].z),Vector2.ZERO)
  for i in points.size():
   span=span.expand(Vector2(points[i].x,points[i].z))
   for j in range(i+1,points.size()): nearest=minf(nearest,points[i].distance_to(points[j]))
  check(nearest>=70,course+" hoops at least 70m apart")
  check(span.size.x>=225 and span.size.y>=245,course+" hoop footprint expands beyond 225x245m")
  check(module.play_bounds().get_area()>100000,course+" expanded flight bounds exceed 100000 square metres")
  var first: Vector3=points[0]
  var direction: Vector3=(first-human.global_position).normalized()
  check((-human.global_basis.z).dot(direction)>.99 and absf(first.y-human.global_position.y)<2,course+" first hoop directly ahead at launch height")
  check(points.all(func(point): return point.y+7<module.ceiling_y(point)),course+" complete hoop rim fits below world-height ceiling")
  check(human.party_stats.get("flight_float",false) and human.party_stats.speed==10,course+" larger flight lane keeps gentle hover and useful cruise speed")
  var route: Node=party._world.get_node("RaceRoute")
  check(route.get_child_count()<80,course+" larger routes use sparse chevrons instead of visual clutter")
  party.state.phase="playing";party._prepare()
  var row: Dictionary=party.state.roster["1"]
  human.position=points[6]; row.last=[]; module.tick(.016,party._riders())
  check(row.collected==[6] and row.points==1,course+" far return hoop collects only itself")
  var pos: Vector3=points[1]
  human.position=pos+Vector3.LEFT*30; row.last=[pos.x-30,pos.y,pos.z]
  human.position=pos+Vector3.RIGHT*30; module.tick(.016,party._riders())
  check(not row.collected.has(1),course+" teleport sweep cannot collect distant hoops")
  human.position=points[1]; row.last=[]; module.tick(.016,party._riders())
  check(row.collected.has(1),course+" legitimate contact works after correction rebase")
  party.stop_round()
 world.free(); await process_frame
 print("B79_FLIGHT_RESULT failures=",failures)
 quit(failures)
