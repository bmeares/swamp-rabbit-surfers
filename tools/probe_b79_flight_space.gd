extends SceneTree
const CANOPY=preload("res://camera/canopy.gd")
const OFFSETS=[Vector2(0,0),Vector2(-75,-45),Vector2(-110,-125),Vector2(0,-190),Vector2(105,-130),Vector2(115,-35),Vector2(50,55)]
func _initialize(): call_deferred("run")
func run():
 load("res://world/env.gd").save_quality("High")
 var main: Node=load("res://main.tscn").instantiate(); root.add_child(main); current_scene=main
 await process_frame; main._offline(); await process_frame
 if main.menus.title_ui: main.menus.hide_title()
 main.set_physics_process(false); main.me().set_physics_process(false)
 var world: Node=main.get_node("World")
 for course in ["unity","falls","downtown"]:
  var c: Vector2={"unity":Vector2(-950,-455),"falls":Vector2(-40,50),"downtown":Vector2(75,-280)}[course]
  var start:=Time.get_ticks_msec()
  while Time.get_ticks_msec()-start<15000:
   world.terrain.stream(c); world.stream([c],4.0); await physics_frame
   if world.ring_progress(c,240,true)>=.999: break
  for i in OFFSETS.size():
   var xz: Vector2=c+OFFSETS[i]; var floor: Vector3=main.ground(xz)
   world.update_colliders([floor]); await physics_frame; await physics_frame
   var physical:=floor.y
   var maxhit: String=""
   for dx in [-7.5,0,7.5]:
    for dz in [-7.5,0,7.5]:
     var q:=PhysicsRayQueryParameters3D.create(Vector3(xz.x+dx,200,xz.y+dz),Vector3(xz.x+dx,-40,xz.y+dz),1,[main.me().get_rid()])
     var hit: Dictionary=main.get_world_3d().direct_space_state.intersect_ray(q)
     if not hit.is_empty() and hit.position.y>physical: physical=hit.position.y; maxhit=str(hit.collider.get_path())
   var leaves:=floor.y
   for id in world.trees_near(xz,24):
    var e: Array=CANOPY.entry(world,id)
    if xz.distance_to(Vector2(e[0],e[1]))<float(e[4])+8:
     var high: PackedFloat32Array=e[6]
     for value in high: leaves=maxf(leaves,float(e[2])+value)
   print("B79_SPACE ",course," ring=",i," xz=",xz," ground=",floor.y," physical_top=",physical," leaves_top=",leaves," collider=",maxhit)
 main.queue_free(); await process_frame; quit()
