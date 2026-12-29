extends SceneTree
func _initialize(): call_deferred("run")
func run():
 var source := ""
 var output := ""
 var limit := 16
 for arg in OS.get_cmdline_user_args():
  if arg.begins_with("--source="): source = arg.trim_prefix("--source=")
  elif arg.begins_with("--report="): output = arg.trim_prefix("--report=")
  elif arg.begins_with("--limit="): limit = maxi(1, int(arg.trim_prefix("--limit=")))
 if source == "" or output == "" or not FileAccess.file_exists(source):
  push_error("Use --source=<retest.json> --report=<contacts.json> [--limit=16]")
  quit(2)
  return
 var doc = JSON.parse_string(FileAccess.get_file_as_string(source))
 if not doc is Dictionary or not doc.get("complete", false) or not doc.get("points") is Array:
  push_error("Contact checks require a complete retest report")
  quit(2)
  return
 var bad: Array = doc.points.filter(func(p): return p.retest_result in ["fall_through","missing_collider","high_collider"])
 bad.sort_custom(func(a,b): return absf(float(a.delta_y if a.delta_y != null else 4)) > absf(float(b.delta_y if b.delta_y != null else 4)))
 var selected: Array = []
 for p in bad:
  if selected.any(func(q): return Vector2(q.x,q.z).distance_to(Vector2(p.x,p.z)) < 20): continue
  selected.append(p)
  if selected.size() == limit: break
 var w: Node3D = load("res://world/world_builder.gd").new()
 root.add_child(w)
 await process_frame
 w.set_process(false)
 w.set_physics_process(false)
 w.pump_budget_ms = 10000
 # Use the same synchronous tile and trail loading as retest_jank.
 w.tier = w.tier.duplicate()
 w.tier.stream = 180.0
 var records := []
 for point in selected:
  var at := Vector2(point.x,point.z)
  w.terrain.cam.global_position = Vector3(at.x,point.expected_y+2,at.y)
  w.terrain.stream(at)
  w.stream([at],-1)
  w._walk_step(10000)
  w.update_colliders([w.terrain.cam.global_position])
  for i in 4: await physics_frame
  var p := CharacterBody3D.new()
  var cs := CollisionShape3D.new()
  var shape := CapsuleShape3D.new()
  shape.radius=.35
  shape.height=1.8
  cs.shape=shape
  p.add_child(cs)
  root.add_child(p)
  p.position=Vector3(at.x,point.expected_y+2.9,at.y)
  for i in 100:
   p.velocity=Vector3(0,maxf(-20,p.velocity.y-9.8/60),0)
   p.move_and_slide()
   await physics_frame
  var rec := {"id":point.id,"x":at.x,"z":at.y,"expected_y":point.expected_y,"foot_y":p.position.y-.9,"gap":p.position.y-.9-point.expected_y,"on_floor":p.is_on_floor(),"type":point.type}
  rec.collider = str(p.get_slide_collision(0).get_collider().get_path()) if p.get_slide_collision_count() > 0 else "none"
  rec.classification = "needs_visible_surface_review" if absf(rec.gap) > 0.2 else "capsule_contact_matches_expected_surface"
  records.append(rec)
  print("CITY_CONTACT ",JSON.stringify(rec))
  p.queue_free()
 FileAccess.open(output,FileAccess.WRITE).store_string(JSON.stringify(records))
 quit()
