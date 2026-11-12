extends SceneTree
# ARCHIVED b93: written for hidden-search rules; offline Downtown has used the couch pursuit since b88/b91 (check_b88_pursuit, check_b91_finder, check_b93_downtown).
var failures:=0
func _initialize(): call_deferred("run")
func check(ok: bool,label: String):
 print("B78_DOWNTOWN ","PASS " if ok else "FAIL ",label)
 if not ok: failures+=1
func run():
 for child in root.get_children(): child.set_process(false); child.set_physics_process(false)
 var fx=load("res://../tools/party_bots_fixture.gd")
 var main=fx.World.new(); main.name="Main"; root.add_child(main)
 var human=fx.Human.new(); human.name="1"; main.players.add_child(human)
 var party=load("res://party/competition.gd").new(); party.main=main; main.party=party; main.add_child(party); party.set_physics_process(false)
 var floor:=StaticBody3D.new(); var shape:=CollisionShape3D.new(); shape.shape=WorldBoundaryShape3D.new(); floor.add_child(shape); main.add_child(floor)
 var crew: Array=[{"type":"human","id":"1"}]
 for i in 5: crew.append({"type":"bot","difficulty":"hard"})
 check(party.start_round("manhunt","downtown",{"participants":crew,"duration":240}),"downtown game starts with six riders")
 party.state.phase="playing"; party._prepare()
 for rider in party._riders().values(): rider.set_physics_process(false)
 var module=party._game_module(); var city=module.downtown(); var game: Dictionary=party.state.playground
 check(module.center().distance_to(Vector2(127.5,-367.5))<.1 and module.half().x*module.half().y*4>100000,"real downtown footprint exceeds 100,000 square meters")
 check(float(game.headstart)==12.0,"hiders receive twelve seconds to disperse")
 check(city.graph.get_point_count()>500,"CPU routes cover actual streets and sidewalk corners")
 var connected:=true
 var first: int=city.graph.get_closest_point(city.SPAWNS[0])
 for point: Vector2 in city.SPAWNS+city.HIDES:
  var last: int=city.graph.get_closest_point(point)
  connected=connected and not city.graph.get_point_path(first,last).is_empty()
 check(connected,"every start and hideout is in one reachable street network")
 var unique:=true
 for role in party.state.roster:
  for id in party.state.roster: party.state.roster[id].searcher=id==role
  var positions: Array=[]
  for id in party.state.roster:
   var at: Vector3=module.spawn(id,party.state.roster.keys().find(id))
   for other: Vector3 in positions: unique=unique and other.distance_to(at)>2.5
   positions.append(at)
 for id in party.state.roster: party.state.roster[id].searcher=id==party.state.roster.keys()[0]
 check(unique,"rotating searcher roles never puts two hiders in the same spawn")

 var source: String=party.state.roster.keys().filter(func(id): return party.state.roster[id].searcher)[0]
 var victim: String=party.state.roster.keys().filter(func(id): return not party.state.roster[id].searcher)[0]
 var hunter: Node3D=party._riders()[source]; var hider: Node3D=party._riders()[victim]
 hunter.position=Vector3(140,0,-450); hider.position=hunter.position+Vector3(0,0,1.5)
 var wall:=StaticBody3D.new(); wall.position=hunter.position+Vector3(0,1,.75)
 var collider:=CollisionShape3D.new(); var volume:=BoxShape3D.new(); volume.size=Vector3(5,3,.25); collider.shape=volume; wall.add_child(collider); main.add_child(wall)
 for other in party.state.roster:
  if other not in [source,victim]: party._riders()[other].position=Vector3(20+party.state.roster.keys().find(other)*5,0,-300)
 await physics_frame; await physics_frame
 game.headstart=0; module.tick(.01,party._riders())
 check(not party.state.roster[victim].searcher,"a solid wall prevents a close range infection tag")
 check(module.guidance_target(source).is_empty(),"seeker arrows do not reveal a hidden hider through a wall")
 wall.free(); await physics_frame
 check(not module.guidance_target(source).is_empty(),"a nearby visible hider can receive an honest pursuit hint")
 module.tick(.01,party._riders())
 check(party.state.roster[victim].searcher,"clear contact infects the hider and keeps them in the game")
 hunter.position=Vector3(-600,0,-900)
 module.tick(.01,party._riders())
 var rescued:=Vector2(hunter.position.x,hunter.position.z)
 check(rescued.distance_to(city.nearest(rescued))<.05,"boundary recovery returns to a real walkable route instead of a building corner")
 party.stop_round()
 check(party.start_round("crown_chase","unity",{"participants":crew}),"larger Crown Chase starts")
 party.state.phase="playing"; party._prepare(); module=party._game_module()
 check(module.half()==Vector2(48,30) and module.pads.size()==4,"Crown Chase has a larger ramp arena and four spring pads")
 # A head that changes both yaw and height verifies the full skeletal transform.
 var root_rider:=Node3D.new(); root.add_child(root_rider)
 var skeleton:=Skeleton3D.new(); root_rider.add_child(skeleton); skeleton.add_bone("head"); skeleton.set_bone_rest(0,Transform3D(Basis.IDENTITY,Vector3(0,1.5,0)))
 skeleton.set_bone_pose_position(0,Vector3(0,1.9,0)); skeleton.set_bone_pose_rotation(0,Quaternion(Vector3.UP,.8)); skeleton.force_update_all_bone_transforms()
 # Real player owns rider_skel; assign this skeleton to a fresh fixture Human.
 human.rider_skel=skeleton
 var transformed: Transform3D=module.head_transform(human)
 check(absf(transformed.origin.y-2.19)<.02 and transformed.basis.z.distance_to(Basis(Vector3.UP,.8).z)<.02,"crown attachment follows animated head height and rotation")
 human.rider_skel=null; root_rider.free()
 party.stop_round(); main.free(); await process_frame
 print("B78_DOWNTOWN failures=",failures)
 quit(1 if failures else 0)
