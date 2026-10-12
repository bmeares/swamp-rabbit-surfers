extends Control
# Screen-space signs stay crisp above depth-of-field, including each split view.
var party: Node
const INK=Color("273d47")
const GOLD=Color("e8c547")
func _ready():
 mouse_filter=Control.MOUSE_FILTER_IGNORE
 set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
func _process(_dt: float): queue_redraw()

static func marker(local: Vector3, projected: Vector2, area: Rect2) -> Dictionary:
 var center:=area.get_center()
 var inset:=minf(68,area.size.x*.22)
 var safe:=Rect2(area.position+Vector2(inset,minf(145,area.size.y*.31)),Vector2(maxf(1,area.size.x-2*inset),maxf(1,area.size.y-minf(145,area.size.y*.31)-90)))
 var visible_target: bool=local.z<-.05 and safe.has_point(projected)
 var delta:=projected-center
 if local.z>=-.05: delta=Vector2(local.x,-local.y)+Vector2(0,absf(local.z))
 if delta.length_squared()<.01: delta=Vector2.DOWN
 var point:=projected if visible_target else center+delta.normalized()*maxf(area.size.x,area.size.y)
 point=point.clamp(safe.position,safe.end)
 return {"point":point,"angle":delta.angle(),"onscreen":visible_target}

func _draw():
 if DisplayServer.get_name()=="headless": return
 if not is_instance_valid(party) or not party.main or party.state.get("phase","") not in ["countdown","playing"]: return
 var racing: bool=party.state.get("kind","") in ["race","jetpack_race"]
 var module=party._game_module()
 if not racing and (module==null or not module.has_method("guidance_target")): return
 var local: Array=party.main.local_riders()
 var coop: Node=party.main.get("coop")
 var shared: bool=coop==null or not coop.has_method("effective_shared") or coop.effective_shared()
 var full:=Rect2(Vector2.ZERO,get_viewport_rect().size)
 for i in local.size():
  var rider: Node3D=local[i]
  var row: Dictionary=party.state.roster.get(party._id(rider),{})
  var ring:=int(row.get("ring",0))
  if row.is_empty(): continue
  var objective: Dictionary={}
  if racing:
   if ring>=party.rings.size(): continue
   objective={"at":party.rings[ring]+(Vector3.UP*party.RACE_RING_LIFT if party.state.kind=="race" else Vector3.ZERO),"label":"Ring %d" % (ring+1)}
  else:
   objective=module.guidance_target(party._id(rider))
   if objective.is_empty(): continue
  var camera: Camera3D=party.main.get_viewport().get_camera_3d()
  var area:=full
  if not shared and coop:
   if i==0 and not coop._p1.is_empty():
    area=Rect2(coop._p1.box.position,coop._p1.box.size); camera=coop._p1.cam
   else:
    for member in coop.members:
     if member.rider==rider and member.has("view"):
      area=Rect2(member.view.box.position,member.view.box.size); camera=member.cam
  if not is_instance_valid(camera): continue
  var target: Vector3=objective.at
  var relative:=camera.global_transform.affine_inverse()*target
  var projected:=camera.unproject_position(target)
  var vp_size: Vector2=camera.get_viewport().get_visible_rect().size
  projected=area.position+projected*area.size/vp_size
  var hint:=marker(relative,projected,area)
  var point: Vector2=hint.point
  if is_instance_valid(party._play_card) and party._play_card.visible:
   var card: Rect2=party._play_card.get_global_rect().grow(23)
   if card.has_point(point):
    point.y=minf(area.end.y-90,card.end.y+4)
    hint.onscreen=false
    hint.angle=(projected-point).angle()
  var color: Color=objective.get("color",party.COLORS[i%party.COLORS.size()])
  draw_circle(point,19,INK)
  if hint.onscreen:
   draw_arc(point,14,0,TAU,24,color,3,true)
   draw_circle(point,3,GOLD)
  else:
   var direction:=Vector2.from_angle(hint.angle)
   var side:=direction.orthogonal()
   draw_colored_polygon(PackedVector2Array([point+direction*13,point-direction*9+side*9,point-direction*4,point-direction*9-side*9]),color)
  var label: String="P%d · %s · %d ft" % [i+1,objective.label,roundi(rider.global_position.distance_to(target)*3.28084)]
  if area.size.x<280: label="P%d · %s" % [i+1,objective.label]
  if area.size.x<110: label="P%d →" % (i+1)
  if float(row.get("rocket",0))>0: label=("P%d BOOST" if area.size.x<110 else "P%d · ROCKET!") % (i+1)
  var font:=ThemeDB.fallback_font
  while label.length()>5 and font.get_string_size(label,HORIZONTAL_ALIGNMENT_LEFT,-1,14).x+16>area.size.x-8:
   label=label.left(label.length()-2)+"…"
  var width:=font.get_string_size(label,HORIZONTAL_ALIGNMENT_LEFT,-1,14).x+16
  var origin:=Vector2(clampf(point.x-width/2,area.position.x+4,area.end.x-width-4),point.y+23)
  draw_style_box(_card(color),Rect2(origin,Vector2(width,25)))
  draw_string(font,origin+Vector2(8,18),label,HORIZONTAL_ALIGNMENT_LEFT,-1,14,Color("f5eacb"))
func _card(color: Color) -> StyleBoxFlat:
 var style:=StyleBoxFlat.new(); style.bg_color=INK; style.border_color=color
 style.set_border_width_all(1); style.set_corner_radius_all(8)
 return style
