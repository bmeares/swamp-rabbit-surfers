extends SceneTree
var failures:=0
func check(value: bool,label: String):
 print(("PASS " if value else "FAIL ")+label)
 if not value: failures+=1
func _initialize(): call_deferred("run")
func run():
 for child in root.get_children(): child.process_mode=Node.PROCESS_MODE_DISABLED
 var world:=Node3D.new(); root.add_child(world); current_scene=world
 var bridge:=Node3D.new(); world.add_child(bridge)
 var builder: Node=load("res://world/world_builder.gd").new()
 var L: GDScript=builder.LIBERTY; bridge.add_child(L.guards()); builder.free()
 var body:=CharacterBody3D.new(); world.add_child(body)
 var capsule:=CapsuleShape3D.new(); capsule.radius=.3; capsule.height=1.7
 var shape:=CollisionShape3D.new(); shape.shape=capsule; body.add_child(shape)
 await physics_frame; await physics_frame
 for segment in [4,25,50,75,96]:
  var angle: float=lerpf(L.EAST,L.WEST,(segment+.5)/100)
  var deck: float=L.deck_y(angle);var at: Vector3=L.at(angle,0,-3)
  body.position=at; body.reset_physics_interpolation()
  for i in 40:
   body.velocity=Vector3.UP*20
   body.move_and_slide()
   await physics_frame
  check(body.position.y<deck-.8,"closed bridge underside blocks upward flight at segment %d" % segment)
  body.position=L.at(angle,0,3)
  for i in 40:
   body.velocity=Vector3.DOWN*20
   body.move_and_slide()
   await physics_frame
  check(body.position.y>deck+.80 and body.position.y<deck+.95,"deck still supports riders from above at segment %d" % segment)
 world.free()
 var fx=load("res://../tools/party_bots_fixture.gd")
 var main=fx.World.new(); main.name="Main"; root.add_child(main); current_scene=main
 var rider=fx.Human.new(); rider.name="1"; main.players.add_child(rider)
 var collision:=CollisionShape3D.new(); collision.shape=capsule; rider.add_child(collision)
 var visual: Node3D=load("res://player/player.gd").wardrobe_rider(load("res://player/player.gd").normalize({}))
 rider.add_child(visual); rider.visual=visual
 var floor:=StaticBody3D.new(); var fc:=CollisionShape3D.new(); var fs:=BoxShape3D.new(); fs.size=Vector3(100,1,100); fc.shape=fs; floor.position.y=-1.35; floor.add_child(fc); main.add_child(floor)
 rider.position=Vector3(0,1,0)
 await physics_frame; await physics_frame
 rider.dive(Vector2(0,-10))
 var pose: Node=rider.get_node_or_null("PartyDivePose")
 check(pose!=null and not visual.visible,"dive captures a visible floppy rig")
 var from: Vector3=rider.position
 var apex: float=rider.position.y
 for i in 64:
  if rider._dive_t>0: rider._dive_drive(1.0/60)
  apex=maxf(apex,rider.position.y)
  await physics_frame
 check(rider.position.z<from.z-5 and apex>from.y+.3,"dive has ballistic launch and momentum")
 if is_instance_valid(pose): pose.finish()
 check(visual.visible and rider._dive_t<=0,"dive recovers to one visible rider")
 main.free(); await process_frame
 print("B78_PHYSICS_RESULT failures=",failures)
 quit(failures)
