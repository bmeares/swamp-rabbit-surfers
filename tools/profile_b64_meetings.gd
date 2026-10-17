extends SceneTree
var host: Node
func _initialize(): call_deferred("run")
func frames(count := 12):
 for i in count: await process_frame
func shot(name: String):
 await frames(); await RenderingServer.frame_post_draw
 root.get_texture().get_image().save_png("/tmp/srs-b64-native/"+name+".png")
func run():
 load("res://ui/display_prefs.gd").write("fullscreen",false)
 load("res://world/env.gd").save_quality("Low")
 host=load("res://main.tscn").instantiate(); root.add_child(host); current_scene=host
 await host.begin(false)
 root.size=Vector2i(1280,800); DisplayServer.window_set_size(root.size)
 host.env.set_hour(14.5); host.env.frozen=true
 var tools: Node=host.get_node("GameTools")
 tools.jump_mission("q_knox_district")
 while host.travel_pending: await process_frame
 await frames()
 for layer in host.find_children("*","CanvasLayer",true,false): layer.hide()
 host.me().hide()
 var camera:=Camera3D.new(); host.add_child(camera); camera.make_current()
 for entry in [["main_st_mike",Vector2(139,-600)],["shannon_lavrine",Vector2(83,-326)],["tima_belge",Vector2(164,-716)]]:
  var person: Node3D=host.content.npcs[entry[0]]
  var point:=Vector2(person.global_position.x,person.global_position.z)
  assert(point.distance_to(entry[1])<8.0)
  host.teleport(person.global_position+Vector3(0,0,5))
  while host.travel_pending: await process_frame
  if entry[0]=="main_st_mike":
   var capsule:=CapsuleShape3D.new(); capsule.height=2.0; capsule.radius=.7
   var query:=PhysicsShapeQueryParameters3D.new(); query.shape=capsule; query.transform=Transform3D(Basis.IDENTITY,person.global_position+Vector3.UP*1.2)
   query.exclude=[host.me().get_rid()]
   assert(person.get_world_3d().direct_space_state.intersect_shape(query).is_empty())
  camera.global_position=person.global_position+(Vector3(-3,2.5,-6) if entry[0]=="main_st_mike" else Vector3(3,2.5,5))
  camera.look_at(person.global_position+Vector3.UP)
  await shot(entry[0]); print("B64_MEETING ",entry[0]," ",person.global_position)
 tools.jump_mission("q_knox_district")
 while host.travel_pending: await process_frame
 host.me().show()
 var cs: Node=host._ensure_cutscenes()
 for scene in ["pre:q_knox_district","district:groundbreaking"]:
  cs.play(scene,Callable(),true)
  await frames(24)
  assert(cs.actors.size()==(1 if scene.begins_with("pre:") else 6))
  print("B64_CAST ",scene," ",cs.actors.keys())
  await shot("knox-intro" if scene.begins_with("pre:") else "knox-crew")
  cs._skip=true
  while cs.active(): await process_frame
 var shortcuts: Node=get_first_node_in_group("shortcuts")
 assert(shortcuts!=null and not shortcuts.defs.has("gate_peace_center"))
 host.teleport(host.ground(Vector2(-130.8,-196.4)))
 while host.travel_pending: await process_frame
 camera.make_current(); camera.projection=Camera3D.PROJECTION_ORTHOGONAL; camera.size=54
 camera.global_position=Vector3(-154,28,-170); camera.look_at(Vector3(-119,3,-200))
 await frames(45)
 assert(not shortcuts.built.has("gate_peace_center"))
 await shot("riverplace-bcycle")
 print("B64_RIVERPLACE_PASS removed shortcut, geometry and marker")
 print("B64_MEETINGS_PASS")
 quit(0)
