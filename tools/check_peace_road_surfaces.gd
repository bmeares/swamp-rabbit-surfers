extends SceneTree
# Read-only built triangle audit at the streets immediately beside Peace Center.
# tools/run_check.sh --timeout=180 check_peace_road_surfaces -- --baseline
var host: Node3D
func _initialize(): call_deferred("run")
func run():
 var baseline:=OS.get_cmdline_user_args().has("--baseline")
 host=load("res://world/world_builder.gd").new()
 host.force_quality="Basic"
 root.add_child(host)
 await process_frame
 var area:=Rect2(Vector2(-110,-310),Vector2(200,155))
 var keys: Array=[]
 for point in [area.position,area.end,Vector2(area.position.x,area.end.y),Vector2(area.end.x,area.position.y)]:
  var key: Vector2i=host._tkey(point)
  if not keys.has(key): keys.append(key)
 for key: Vector2i in keys:
  var at: Vector2=(Vector2(key)+Vector2.ONE*.5)*host.TILE
  host.terrain.cam.global_position=Vector3(at.x,host.terrain.height(at.x,at.y),at.y)
  host.terrain.stream(at)
  if not host._built.has(key): host._build_tile(key)
 var audit=load("res://../tools/geometry_audit.gd").new()
 audit.setup(host)
 audit.ground(keys,func(p: Vector2): return area.has_point(p))
 var bad:=0
 var intersection_bad:=0
 for record: Dictionary in audit.ranked():
  print("PEACE_ROAD ",JSON.stringify(record))
  if record.kind in ["ground_zfight","ground_duplicate"] and "roads_cycleway" in record.ids:
   bad+=int(record.sev)
  if record.kind in ["ground_zfight","ground_duplicate"] and "bulbout" in record.ids and ("main_walk" in record.ids or record.ids==["bulbout","bulbout"]):
   intersection_bad+=int(record.sev)
 var report: String=ProjectSettings.globalize_path("res://../build/peace-road-audit-%s.json" % ("before" if baseline else "after"))
 FileAccess.open(report,FileAccess.WRITE).store_string(JSON.stringify({"scope":str(area),"cycleway_coplanar_m2":bad,"intersection_overlap_severity":intersection_bad,"findings":audit.ranked(),"stats":audit.stats},"  "))
 print("PEACE_ROAD ","BASELINE" if baseline else "PASS" if bad==0 and intersection_bad==0 else "FAIL"," cycleway_coplanar_m2=",bad," intersection_overlap_severity=",intersection_bad)
 quit(0 if baseline or (bad==0 and intersection_bad==0) else 1)
