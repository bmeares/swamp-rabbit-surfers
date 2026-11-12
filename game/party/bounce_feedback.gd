extends Control
# Open crosshairs stay visible even when nothing is selected. Corner brackets
# separately show assisted targets. Shared-view cues follow the rider's facing;
# individual crosshairs follow the actual rendered camera, including its pitch.
var game: RefCounted
var _entries: Array=[]
func _ready():
 mouse_filter=Control.MOUSE_FILTER_IGNORE;set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
 process_priority=125 # after local split cameras mirror the rider cameras
func _process(_dt: float):
 var party: Node=game.party
 visible=is_instance_valid(party) and party.state.get("kind","")=="shootout" and party.state.get("phase","")=="playing" and not party.state.get("circuit_paused",false) and not get_tree().paused
 if not visible:_entries.clear();return
 _entries=entries();queue_redraw()
static func project(camera: Camera3D,at: Vector3,area: Rect2) -> Vector2:
 if not is_instance_valid(camera) or camera.is_position_behind(at):return Vector2.INF
 var pixels: Vector2=camera.get_viewport().get_visible_rect().size
 if pixels.x<=0 or pixels.y<=0:return Vector2.INF
 return area.position+camera.unproject_position(at)/pixels*area.size
static func shared_reticle(camera: Camera3D,origin: Vector3,forward: Vector3,area: Rect2) -> Vector2:
 var at:=project(camera,origin+forward*7.0,area)
 if not at.is_finite():
  # The arena usually keeps everyone in frame. At an edge, retain a readable
  # facing cue instead of losing the crosshair behind the camera or the HUD.
  var anchor:=project(camera,origin,area)
  if not anchor.is_finite():anchor=area.get_center()
  var direction:=Vector2(camera.global_basis.x.dot(forward),-camera.global_basis.y.dot(forward))
  if direction.length_squared()<.001:direction=Vector2.UP
  at=anchor+direction.normalized()*32.0
 var safe:=area.grow(-30.0)
 return at.clamp(safe.position,safe.end).round()
func entries() -> Array:
 var out: Array=[];var party: Node=game.party
 if not is_instance_valid(party.main) or not party.main.has_method("local_riders"):return out
 var locals: Array=party.main.local_riders();var coop: Node=party.main.get("coop")
 for i in locals.size():
  var rider: Node3D=locals[i];var id: String=party._id(rider)
  if not party.state.get("roster",{}).has(id):continue
  var solution: Dictionary=game.local_aim_solution(rider);var camera: Camera3D=game.local_aim_camera(rider)
  if not is_instance_valid(camera):continue
  var area:=Rect2(Vector2.ZERO,get_viewport_rect().size)
  if coop and not coop.effective_shared():
   if i==0 and not coop._p1.is_empty():area=coop._p1.box.get_global_rect()
   else:
    for member: Dictionary in coop.members:
     if member.rider==rider and member.has("view"):area=member.view.box.get_global_rect()
  var reticle: Vector2=shared_reticle(camera,rider.global_position+Vector3.UP,solution.raw,area) if solution.shared else area.get_center().round()
  var reticle_scale:=clampf(minf(area.size.x,area.size.y)/400.0,.9,1.25)
  var at: Vector2=project(camera,solution.at,area) if solution.target!="" else Vector2.INF
  var bracket:=Vector2.INF;var radius:=10.0
  if at.is_finite() and area.grow(-12).has_point(at):
   bracket=at
   var edge: Vector2=project(camera,solution.at+camera.global_basis.x*(1.55 if str(solution.target).begins_with("balloon:") else 1.1),area)
   if edge.is_finite():radius=clampf(edge.distance_to(at),10,24)
  var facing:=PackedVector2Array()
  if solution.shared:
   var origin:=rider.global_position+Vector3.UP*.25;var forward: Vector3=solution.raw
   var base: Vector2=project(camera,origin+forward*.55,area);var tip: Vector2=project(camera,origin+forward*1.9,area)
   if base.is_finite() and tip.is_finite() and area.grow(-10).has_point(tip) and tip.distance_to(base)>.25:
    var direction: Vector2=(tip-base).normalized();var side:=Vector2(-direction.y,direction.x)
    facing=PackedVector2Array([tip-direction*7+side*4,tip,tip-direction*7-side*4])
  var notice: Dictionary=party.state.roster[id].get("shootout_notice",{})
  var confirmed: bool=str(notice.get("text","")).begins_with("+") and float(notice.get("until",0))>float(party.state.get("elapsed",0))
  var tagged: bool=float(party.state.roster[id].get("shootout_tagged_until",0))>float(party.state.get("elapsed",0))
  out.append({"id":id,"number":i+1,"area":area,"solution":solution,"reticle":reticle,"reticle_scale":reticle_scale,"confirmed":confirmed,"double":confirmed and str(notice.get("text","")).begins_with("+2"),"tagged":tagged,"bracket":bracket,"radius":radius,"facing":facing,"color":Color("70baf0") if party.team_of(id)==0 else Color("e8c547")})
 return out
func _draw():
 for entry: Dictionary in _entries:
  var color: Color=entry.color;var facing: PackedVector2Array=entry.facing
  if facing.size()==3:
   draw_polyline(facing,Color(.02,.07,.07,.9),4,true);draw_polyline(facing,color,2,true)
  var mark: Vector2=entry.reticle;var scale:=float(entry.reticle_scale)
  var ink: Color=color.lightened(.3) if entry.solution.shared else Color("fff7df")
  for direction: Vector2 in [Vector2.LEFT,Vector2.RIGHT,Vector2.UP,Vector2.DOWN]:
   var start:=mark+direction*3.5*scale;var end:=mark+direction*7*scale
   draw_line(start,end,Color(.02,.04,.05,.95),3.5,true);draw_line(start,end,ink,1.5,true)
  if entry.confirmed or entry.tagged:
   var text: String="TAGGED" if entry.tagged else "+2" if entry.get("double",false) else "+1"
   var notice_at:=mark+Vector2(-ThemeDB.fallback_font.get_string_size(text,HORIZONTAL_ALIGNMENT_LEFT,-1,12).x*.5,-14)
   draw_string_outline(ThemeDB.fallback_font,notice_at,text,HORIZONTAL_ALIGNMENT_LEFT,-1,12,3,Color(.02,.04,.05,.95))
   draw_string(ThemeDB.fallback_font,notice_at,text,HORIZONTAL_ALIGNMENT_LEFT,-1,12,Color("fff1c9"))
  if entry.solution.shared:
   var label:=mark+Vector2(9,4)
   draw_string_outline(ThemeDB.fallback_font,label,"P"+str(entry.number),HORIZONTAL_ALIGNMENT_LEFT,-1,11,3,Color(.02,.04,.05,.95))
   draw_string(ThemeDB.fallback_font,label,"P"+str(entry.number),HORIZONTAL_ALIGNMENT_LEFT,-1,11,color)
  var at: Vector2=entry.bracket
  if not at.is_finite():continue
  var radius:=float(entry.radius);var length:=minf(7.0,radius*.55)
  for x in [-1,1]:
   for y in [-1,1]:
    var corner:=at+Vector2(x,y)*radius
    var points:=PackedVector2Array([corner-Vector2(x*length,0),corner,corner-Vector2(0,y*length)])
    draw_polyline(points,Color(.02,.07,.07,.9),4,true);draw_polyline(points,Color("fff1c9"),1.5,true)
  if entry.solution.shared:
   draw_string(ThemeDB.fallback_font,at+Vector2(-8,-radius-4),"P"+str(entry.number),HORIZONTAL_ALIGNMENT_LEFT,-1,11,color)
