extends SceneTree
# ARCHIVED b93: starts the unreachable bumper kind (bumper_games.gd deleted in b93); see check_b88_bounce_bump (the contact game that replaced it)
var failures:=0
var main: Node
var party: Node
func _initialize(): call_deferred("run")
func check(value: bool,label: String):
 print("B79_BUMPER ","PASS " if value else "FAIL ",label)
 if not value: failures+=1
func frames(count:=2):
 for i in count: await physics_frame
func build(count: int,items:=true):
 var fx=load("res://../tools/party_bots_fixture.gd")
 main=fx.World.new(); main.name="Main"; root.add_child(main); current_scene=main
 var crew: Array=[]
 for i in count:
  var rider=fx.Human.new(); rider.name=str(i+1); main.players.add_child(rider); rider.set_multiplayer_authority(1); crew.append({"type":"human","id":str(i+1)})
 while crew.size()<6: crew.append({"type":"open"})
 party=load("res://party/competition.gd").new(); party.main=main; main.party=party; main.add_child(party); party.set_physics_process(false)
 check(party.start_round("bumper","falls",{"participants":crew,"items":items}),"starts with %d humans" % count)
 await frames()
func clear():
 party.stop_round(); main.free(); await process_frame
func run():
 for node in root.get_children(): node.process_mode=Node.PROCESS_MODE_DISABLED
 for count in range(1,7):
  await build(count)
  var helper: RefCounted=party._bumper_game()
  var exclude: Array[RID]=[]
  for rider in party._riders().values(): exclude.append(rider.get_rid())
  var all_safe:=true
  for index in count:
   var at: Vector3=helper.spawn(index)
   var capsule:=CapsuleShape3D.new(); capsule.radius=.4; capsule.height=1.8
   var query:=PhysicsShapeQueryParameters3D.new(); query.shape=capsule; query.transform=Transform3D(Basis.IDENTITY,at+Vector3.UP*.9); query.exclude=exclude
   var hits: Array=party.get_world_3d().direct_space_state.intersect_shape(query,8)
   var ray:=PhysicsRayQueryParameters3D.create(at+Vector3.UP,at-Vector3.UP*2,1,exclude)
   var support: Dictionary=party.get_world_3d().direct_space_state.intersect_ray(ray)
   all_safe=all_safe and hits.is_empty() and not support.is_empty()
   if not hits.is_empty(): print("SPAWN_HITS count=",count," index=",index," at=",at," hits=",hits)
  check(all_safe,"all %d starts have clearance and physical support" % count)
  for hole: Vector2 in helper.HOLES:
   var at:=Vector3(party.TOWER.x+hole.x,helper.floor_y(),party.TOWER.z+hole.y)
   var ray:=PhysicsRayQueryParameters3D.create(at+Vector3.UP*2,at-Vector3.UP*3,1,exclude)
   check(party.get_world_3d().direct_space_state.intersect_ray(ray).is_empty(),"real open hole at "+str(hole)+" with "+str(count)+" riders")
  for post: Vector2 in helper.POSTS:
   var at:=Vector3(party.TOWER.x+post.x,helper.floor_y()+.8,party.TOWER.z+post.y)
   var ray:=PhysicsRayQueryParameters3D.create(at-Vector3.RIGHT*2,at+Vector3.RIGHT*2,1,exclude)
   check(not party.get_world_3d().direct_space_state.intersect_ray(ray).is_empty(),"solid bumper post "+str(post))
  check(not helper.finished(),"fresh %d-rider round is still playable" % count)
  party.state.phase="playing"
  var ids: Array=party.state.roster.keys()
  for id in ids:
   party._riders()[id].position.y=party.TOWER.y-2
   party._physics_process(.016)
   if party.state.phase=="results": break
  check(party.state.phase=="results","%d-rider elimination ends at the last rider, including solo" % count)
  await clear()
 await build(2)
 var helper: RefCounted=party._bumper_game(); var riders: Dictionary=party._riders()
 var a: Node3D=riders["1"]; var b: Node3D=riders["2"]
 party.state.phase="playing"
 for row in party.state.roster.values(): row.shield=0; row.ready=0
 # Capsule follows actual CharacterBody collision, then Party eliminates it before any underlying roof can catch it.
 var lower:=StaticBody3D.new(); var lower_col:=CollisionShape3D.new(); var lower_box:=BoxShape3D.new(); lower_box.size=Vector3(80,.4,80); lower_col.shape=lower_box; lower.add_child(lower_col); lower.position=Vector3(party.TOWER.x,party.TOWER_ROOF_Y,party.TOWER.z); main.add_child(lower)
 var probe:=CharacterBody3D.new(); var probe_col:=CollisionShape3D.new(); var probe_shape:=CapsuleShape3D.new(); probe_shape.radius=.35; probe_shape.height=1.8; probe_col.shape=probe_shape; probe_col.position.y=.9; probe.add_child(probe_col); main.add_child(probe)
 for rider in riders.values(): probe.add_collision_exception_with(rider)
 probe.position=Vector3(party.TOWER.x+8,helper.floor_y()+.5,party.TOWER.z)
 await frames()
 var eliminated_above_roof:=false
 for step in 90:
  probe.velocity.y-=9.8/60; probe.move_and_slide(); a.position=probe.position
  party._physics_process(1.0/60)
  if party.state.roster["1"].eliminated:
   eliminated_above_roof=probe.position.y>party.TOWER_ROOF_Y+1; break
  if step%8==0: await physics_frame
 print("PROBE_FALL position=",probe.position," velocity=",probe.velocity," elapsed=",party.state.elapsed," phase=",party.state.phase," eliminated=",party.state.roster["1"].eliminated)
 check(eliminated_above_roof,"fall through hole causes elimination before the real roof below")
 await clear()
 await build(2)
 helper=party._bumper_game(); riders=party._riders(); a=riders["1"]; b=riders["2"]
 party.state.phase="playing"; party.state.elapsed=4
 a.position=Vector3(party.TOWER.x+7,helper.floor_y(),party.TOWER.z+7)
 b.position=a.position+Vector3.RIGHT*3
 for row in party.state.roster.values(): row.shield=0; row.ready=0
 party.state.roster["1"].item="bumper_pulse"
 helper.action("1","use")
 print("PULSE_RESULT knock=",b.knock_t," push=",b._knock_vel," shield=",party.state.roster["2"].shield," clear=",helper._clear_between(a,b)," held=",party.state.roster["1"].item," phase=",party.state.phase)
 check(b.knock_t>0 and b._knock_vel.length()>20,"shockwave produces real recoil")
 party.state.roster["1"].item="bumper_ram"; party.state.roster["1"].ready=0
 helper.action("1","use")
 check(party.state.roster["1"].ram_until>party.state.elapsed,"ram power activates a timed boost to bump strength")
 party.state.roster["1"].item="bumper_shield"; party.state.roster["1"].ready=0
 helper.action("1","use")
 check(party.state.roster["1"].shield>=5,"bubble shield activates")
 await clear()
 print("B79_BUMPER_RESULT failures=",failures)
 quit(failures)
