extends SceneTree
var world: Node3D
func _initialize():call_deferred("run")
func run():
 world=load("res://world/world_builder.gd").new();world.force_quality="Basic";root.add_child(world);await process_frame
 var area:=Rect2(-505,380,45,95);var keys: Array=[]
 for point in [area.position,area.end,Vector2(area.position.x,area.end.y),Vector2(area.end.x,area.position.y)]:
  var key: Vector2i=world._tkey(point)
  if not keys.has(key):keys.append(key)
 for key: Vector2i in keys:
  var at: Vector2=(Vector2(key)+Vector2.ONE*.5)*world.TILE
  world.terrain.cam.global_position=Vector3(at.x,world.terrain.height(at.x,at.y),at.y);world.terrain.stream(at)
  if not world._built.has(key):world._build_tile(key)
 var audit=load("res://../tools/geometry_audit.gd").new();audit.setup(world);audit.ground(keys,func(p: Vector2):return area.has_point(p))
 var bad: Array=[]
 for record: Dictionary in audit.ranked():
  if record.kind in ["ground_zfight","ground_duplicate"] and record.ids==["roads_secondary","roads_secondary"]:bad.append(record)
 var parked:=0;var full_pickup:=false;var invalid_scale:=0
 for entries: Array in world._parked_col.values():
  for i in range(0,entries.size(),2):
   var size: Vector3=entries[i];var transform: Transform3D=entries[i+1]
   parked+=1;full_pickup=full_pickup or size.z>5.26
   if not transform.basis.get_scale().is_equal_approx(Vector3.ONE):invalid_scale+=1
 var output:="res://../build/b92/augusta-audit.json"
 FileAccess.open(output,FileAccess.WRITE).store_string(JSON.stringify({"scope":str(area),"coplanar_carriageways":bad,"findings":audit.ranked(),"stats":audit.stats,"parked":parked,"full_pickup":full_pickup,"scaled_physics":invalid_scale},"  "))
 print("B92_AUGUSTA ","PASS" if bad.is_empty() else "FAIL"," coplanar carriageway findings=",bad.size())
 print("B92_PARKED ","PASS" if parked>0 and full_pickup and invalid_scale==0 else "FAIL"," parked=",parked," full_pickup=",full_pickup," scaled_physics=",invalid_scale)
 quit(int(not bad.is_empty() or parked==0 or not full_pickup or invalid_scale>0))
