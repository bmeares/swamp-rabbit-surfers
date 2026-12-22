extends SceneTree
const GUARD = preload("res://camera/canopy.gd")
class Trees extends Node3D:
 var tree_spots:=PackedVector2Array([Vector2(-924.0999755859375,-451.6000061035156)])
 var tree_species:=PackedStringArray(["willow_oak_mature"])
 var _tt_h: Dictionary={"willow_oak_mature":20.0}
 var nature: Dictionary={}
 var calls:=0
 func trees_near(at: Vector2,radius: float) -> PackedInt32Array:
  calls+=1
  var result:=PackedInt32Array()
  for i in tree_spots.size():
   if tree_spots[i].distance_to(at)<radius: result.append(i)
  return result
var failures:=0
func _initialize(): call_deferred("run")
func check(ok: bool,label: String):
 print("TREE_CAMERA ","PASS " if ok else "FAIL ",label)
 if not ok: failures+=1
func run():
 for child in root.get_children(): child.process_mode=Node.PROCESS_MODE_DISABLED
 var fixture=load("res://../tools/party_bots_fixture.gd")
 var main=fixture.World.new(); main.name="Main"; root.add_child(main)
 var trees:=Trees.new(); trees.name="World"; main.add_child(trees)
 var spot: Vector2=trees.tree_spots[0]; var foot:=7.355469
 trees.nature={"willow_oak_mature":[Transform3D(Basis().scaled(Vector3.ONE*1.3),Vector3(spot.x,foot,spot.y))]}
 var human=fixture.Human.new(); human.name="1"; main.players.add_child(human)
 human.global_position=Vector3(spot.x-.5,foot,spot.y-3); human.rotation.y=0; human.mode="walk"
 var trunk:=StaticBody3D.new(); var collision:=CollisionShape3D.new(); var cylinder:=CylinderShape3D.new(); cylinder.radius=.3; cylinder.height=4
 collision.shape=cylinder; trunk.add_child(collision); trunk.position=Vector3(spot.x,foot+2,spot.y); trees.add_child(trunk)
 await physics_frame
 var pivot: Vector3=human.global_position+Vector3.UP*(human.CAM_HIP+human.CAM_LIFT)
 var direction:=Vector3(0,sin(deg_to_rad(12)),cos(deg_to_rad(12)))
 var ray:=PhysicsRayQueryParameters3D.create(pivot,pivot+direction*4.5,1,[human.get_rid()])
 check(main.get_world_3d().direct_space_state.intersect_ray(ray).is_empty(),"actual recorded mature tree bark protrudes beyond movement collider ray")
 var arm: float=GUARD.trunk_arm(pivot,direction,4.5,trees)
 check(arm>.5 and arm<3,"analytical guard stops arm before scaled mature bark")
 human._cam_fresh=true; human._follow_cam(1.0/60)
 var lens: Vector3=human.cam_xf.origin-human.cam_pivot
 check(lens.length()<3 or GUARD.trunk_arm(human.cam_pivot,lens.normalized(),lens.length(),trees)>=lens.length()-.05,"real follow camera stays in front of the trunk or steps aside and looks past it")
 check(is_equal_approx(GUARD.trunk_arm(pivot+Vector3.RIGHT*4,direction,4.5,trees),4.5),"clear path keeps walking follow distance")
 check(is_equal_approx(GUARD.trunk_arm(pivot+Vector3.UP*40,direction,4.5,trees),4.5),"flight camera above tree keeps normal arm")
 var inside: float=GUARD.trunk_arm(Vector3(spot.x,foot+2,spot.y),Vector3.BACK,4.5,trees)
 check(is_finite(inside) and inside==.5,"origin inside trunk gives finite bounded arm")
 check(GUARD.trunk_arm(pivot,direction,.25,trees)<=.25,"guard never extends a previously shortened wall arm")
 var before:=trees.calls; var started:=Time.get_ticks_usec()
 for i in 1000: GUARD.trunk_arm(pivot,direction,4.5,trees)
 print("TREE_CAMERA query_us=",(Time.get_ticks_usec()-started)/1000.0)
 check(trees.calls-before==1000,"one spatial neighborhood query per arm evaluation")
 var limbed:=Trees.new(); root.add_child(limbed)
 limbed.tree_species=PackedStringArray(["dogwood_limbed_young"]); limbed._tt_h={"dogwood_limbed_young":7.183}
 limbed.nature={"dogwood_limbed_young":[Transform3D(Basis(),Vector3(spot.x,foot,spot.y))]}
 var dimensions: Array=GUARD._trunk(limbed,0)
 check(float(dimensions[4])>.17 and float(dimensions[3])>4,"limbed trunk thickness and raised height use planted model dimensions")
 check(GUARD.trunk_arm(Vector3(spot.x-.3,foot+2,spot.y-3),Vector3.BACK,4.5,limbed)<3,"young limbed tree without physical trunk still protects lens")
 main.free(); limbed.free()
 print("TREE_CAMERA DONE failures=",failures); quit(1 if failures else 0)
