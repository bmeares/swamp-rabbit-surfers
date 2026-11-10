extends RefCounted
# Shared placement/clearance contract. Coordinates fit the cached OSM park,
# building, road and trail footprints; runtime scenery uses these same frames.
const SITES := {
 "mayberry_field": {"name":"Mayberry Field", "xz":Vector2(-1270,-670), "yaw":-PI/2},
 "pkl_park": {"name":"PKL Park", "xz":Vector2(-1274,-726), "yaw":-.52},
 "southernside": {"name":"Southernside Brewing", "xz":Vector2(-1236,-778), "yaw":.75},
 "trail_board": {"name":"Trail network board", "xz":Vector2(-1224.5,-805), "yaw":PI/2}
}
const COURT_SPACING := Vector2(9.8,16)
const COURT_PAD := Vector2(8,15)
static func world_point(key: String, p: Vector2) -> Vector2:
 var frame: Dictionary=SITES[key];var c:=cos(float(frame.yaw));var s:=sin(float(frame.yaw))
 return frame.xz+Vector2(c*p.x+s*p.y,-s*p.x+c*p.y)
static func clearings() -> Array:
 var rings:=[]
 var field:=PackedVector2Array([world_point("mayberry_field",Vector2(-5,7)),world_point("mayberry_field",Vector2(5,7)),world_point("mayberry_field",Vector2(5,0))])
 for i in 37:
  var angle:=lerpf(PI*.25,-PI*.25,float(i)/36)
  field.append(world_point("mayberry_field",Vector2(sin(angle)*68,-cos(angle)*68)))
 field.append(world_point("mayberry_field",Vector2(-5,0)));rings.append(field)
 for entry in [["pkl_park",Rect2(-11,-38,27,73)],["southernside",Rect2(-13,-13,26,24)],["trail_board",Rect2(-5,-5,10,10)]]:
  var r: Rect2=entry[1]
  rings.append(PackedVector2Array([world_point(entry[0],r.position),world_point(entry[0],Vector2(r.end.x,r.position.y)),world_point(entry[0],r.end),world_point(entry[0],Vector2(r.position.x,r.end.y))]))
 return rings
