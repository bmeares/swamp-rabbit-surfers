extends SceneTree
func _initialize(): call_deferred("run")
func run():
 load("res://world/env.gd").save_quality("Basic")
 var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/world.json"))
 var w: Node = load("res://world/world_builder.gd").new()
 w.force_quality="Basic"
 w.world_json=data
 root.add_child(w)
 await process_frame
 var p: CharacterBody3D = load("res://player/player.gd").new()
 p.name="1"
 root.add_child(p)
 p.set_physics_process(false)
 p.collision_mask=1
 Engine.time_scale = 4.0
 var segments := []
 for road in data.roads:
  if road.get("name", "") not in ["North Main Street","South Main Street"]:continue
  for i in road.pts.size()-1:
   var a := Vector2(road.pts[i][0],road.pts[i][1]);var b := Vector2(road.pts[i+1][0],road.pts[i+1][1])
   if a.y > -900 and a.y < -100 and a.distance_to(b)>10: segments.append([a,b])
 var fails := [];var moves := 0
 for seg in segments:
  var a:Vector2=seg[0];var b:Vector2=seg[1];var dir:Vector2=(b-a).normalized()
  w.stream([(a+b)*.5],-1);w.terrain.stream((a+b)*.5)
  for frame in 3:await physics_frame
  for sign_dir in [-1.0,1.0]:
   for lane in [-1.5,1.5]:
    var start:Vector2=a.lerp(b,.15 if sign_dir>0 else .85)+dir.orthogonal()*lane
    p.global_position=Vector3(start.x,w.ground_y(start)+.2,start.y);p.velocity=Vector3.ZERO
    p.mode="bike"
    for frame in 15:
     await physics_frame
     p.velocity=Vector3(0,-4,0);p.move_and_slide()
    for frame in mini(50,maxi(2,int(a.distance_to(b)*.6/(8.0*4.0/Engine.physics_ticks_per_second)))):
     await physics_frame
     var before:=p.global_position
     p.velocity=Vector3(dir.x*sign_dir*8,-4,dir.y*sign_dir*8)
     p._move_with_curb_step(4.0/float(Engine.physics_ticks_per_second),p.is_on_floor())
     var moved:=Vector2(p.global_position.x-before.x,p.global_position.z-before.z).length()
     if moved < .025:
      var hits:=[]
      for k in p.get_slide_collision_count():
       var hit:=p.get_slide_collision(k);hits.append({"node":str(hit.get_collider().get_path()),"normal":str(hit.get_normal())})
      fails.append({"at":str(before),"hits":hits});break
     moves+=1
 print("B8_MAIN_ST moves=",moves," failures=",JSON.stringify(fails))
 var report := ProjectSettings.globalize_path("res://../build/b8-qa/main-st.json")
 DirAccess.make_dir_recursive_absolute(report.get_base_dir())
 var file := FileAccess.open(report,FileAccess.WRITE)
 if file == null:
  push_error("Could not write " + report)
  quit(1)
  return
 file.store_string(JSON.stringify(fails," "))
 quit(int(not fails.is_empty()))
