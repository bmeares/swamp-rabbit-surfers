extends SceneTree
# ARCHIVED b93: venues.gd has had no fantasy LOCATIONS / ROTATING venues since 2.56 (constants removed in b93); starts hot_potato; see check_b89_party_ambient, check_b83_party_preparation
# Real colliders at all seven venues, all rotating games, and camera-environment handoffs.
var failures:=0
var world: Node3D
var party: Node
var human: Node3D
class EnvironmentParty extends Node3D:
 var main: Node
 var _arena_camera: Node
 var state: Dictionary={"kind":"hot_potato","venue":{}}
 func _riders() -> Dictionary: return {}
 func venue_center() -> Vector2: return Vector2(state.venue.at[0],state.venue.at[2])
 func venue_floor() -> float: return float(state.venue.at[1])
 func venue_name() -> String: return str(state.venue.name)
 func _mesh(mesh: Mesh,at: Vector3,color: Color,parent: Node) -> MeshInstance3D:
  var instance:=MeshInstance3D.new(); instance.mesh=mesh; instance.position=at
  var material:=StandardMaterial3D.new(); material.albedo_color=color; instance.material_override=material; parent.add_child(instance); return instance
 func _sign(_at: Vector3,_text: String): pass
func _initialize(): call_deferred("run")
func check(value: bool,label: String):
 print("VENUES ","PASS " if value else "FAIL ",label)
 if not value: failures+=1
func environment_handoffs(venue_script: Script):
 var dummy:=EnvironmentParty.new(); dummy.main=world; world.add_child(dummy)
 var camera:=Camera3D.new(); world.add_child(camera); camera.make_current()
 var baseline:=Environment.new(); baseline.background_color=Color("bcdbcc"); camera.environment=baseline
 dummy.state.venue=venue_script.LOCATIONS[1]
 var old: Node3D=venue_script.new(); old.party=dummy; dummy.add_child(old); old.set_process(false); old.build(); old._process(0)
 check(camera.environment==old._environment,"Moon venue owns current camera environment")
 dummy.state.venue=venue_script.LOCATIONS[2]
 var next: Node3D=venue_script.new(); next.party=dummy; dummy.add_child(next); next.set_process(false); next.build(); next._process(0)
 old.queue_free(); await process_frame
 check(camera.environment==next._environment,"deferred old venue exit preserves new camera environment")
 next.queue_free(); await process_frame
 check(camera.environment==baseline,"successive fantasy venues restore original environment")
 for index in [4,5,1]:
  dummy.state.venue=venue_script.LOCATIONS[index]
  var venue: Node3D=venue_script.new(); venue.party=dummy; dummy.add_child(venue); venue.set_process(false); venue.build(); venue._process(0)
  check(camera.environment==venue._environment,"fantasy camera handoff applies "+str(dummy.state.venue.theme))
  venue.queue_free(); await process_frame
  check(camera.environment==baseline,"fantasy teardown restores baseline "+str(dummy.state.venue.theme))
 dummy.queue_free(); camera.queue_free(); await process_frame
func run():
 for node in root.get_children(): node.process_mode=Node.PROCESS_MODE_DISABLED
 var fx=load("res://../tools/party_bots_fixture.gd")
 var venues=load("res://party/venues.gd")
 world=fx.World.new(); world.name="Main"; root.add_child(world); current_scene=world
 await environment_handoffs(venues)
 human=fx.Human.new(); human.name="1"; world.players.add_child(human)
 party=load("res://party/competition.gd").new(); party.name="Party"; party.main=world; world.party=party; world.add_child(party); party.set_physics_process(false)
 var cards: Array=[{"type":"human","id":"1"}]
 for index in 5: cards.append({"type":"bot","difficulty":"normal"})
 for kind in venues.ROTATING:
  for stage in range(1,8):
   party.stop_round(); await process_frame
   party._stage_number=stage-1
   check(party.start_round(kind,"unity",{"participants":cards},true),"%s venue %d starts" % [kind,stage])
   party.set_physics_process(false); party._bots.set_physics_process(false)
   for bot in party._bots.actors.values(): bot.set_physics_process(false)
   await physics_frame; await physics_frame
   var riders: Dictionary=party._riders(); var excluded: Array[RID]=[]
   for rider in riders.values(): excluded.append(rider.get_rid())
   var supported:=true
   var finite:=true
   for id in party.state.roster:
    var at: Vector3=riders[id].global_position
    finite=finite and at.is_finite() and at.y>=party.venue_floor()-.1
    var ray:=PhysicsRayQueryParameters3D.create(at+Vector3.UP,at-Vector3.UP*5,1,excluded)
    var hit:=world.get_world_3d().direct_space_state.intersect_ray(ray)
    supported=supported and not hit.is_empty() and hit.collider is StaticBody3D
   check(finite and supported,"%s %s supports all six real launch seats" % [kind,party.venue_name()])
   party.state.phase="playing"; party._prepare()
   human.position=Vector3(party.venue_center().x,party.venue_floor()-40,party.venue_center().y)
   var points: int=party.state.roster["1"].points
   party._physics_process(.016)
   check(human.position.is_finite() and human.position.y>party.venue_floor()-5,"%s %s recovers a fallen player" % [kind,party.venue_name()])
   check(int(party.state.roster["1"].points)<=points,"fall rescue never creates progress "+kind)
   if party.state.venue.theme=="moon":
    check(is_equal_approx(party.venue_gravity(),.38) and is_equal_approx(human.gravity_acceleration(),9.8*.38),"Moon venue enables reduced rider gravity "+kind)
 party.stop_round(); await process_frame
 check(is_equal_approx(human.gravity_acceleration(),9.8),"stopping fantasy rounds restores normal rider gravity")
 check(party.get_children().filter(func(node): return node.name=="PartyCourse").is_empty(),"old venue worlds are fully released")
 world.queue_free(); await process_frame
 print("VENUES_RESULT failures=",failures); quit(failures)
