extends Control
# Appears only while a local player is holding a kick. It lives at the edge
# of each actual view, never on the ball or over the player's head.
var game: RefCounted
func _ready():
 mouse_filter=Control.MOUSE_FILTER_IGNORE;set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
func _process(_dt: float):
 visible=is_instance_valid(game.party) and game.party.state.get("kind","")=="soccer" and game.party.state.get("phase","")=="playing" and not game.party.state.get("circuit_paused",false) and not get_tree().paused
 if visible:queue_redraw()
func entries() -> Array:
 var out: Array=[];var party: Node=game.party
 if not is_instance_valid(party.main) or not party.main.has_method("local_riders"):return out
 var locals: Array=party.main.local_riders();var coop: Node=party.main.get("coop")
 var shared: bool=not is_instance_valid(coop) or coop.effective_shared()
 for i in locals.size():
  var rider: Node3D=locals[i];var id:=str(party._id(rider));var charge: Dictionary=game.charge_info(id)
  if not charge.active:continue
  var area:=Rect2(Vector2.ZERO,get_viewport_rect().size)
  if not shared:
   if i==0 and not coop._p1.is_empty():area=coop._p1.box.get_global_rect()
   else:
    for member: Dictionary in coop.members:
     if member.rider==rider and member.has("view"):area=member.view.box.get_global_rect()
  var width:=minf(148.0,(area.size.x-24)/maxi(1,locals.size())-8) if shared else minf(148.0,area.size.x*.44)
  width=maxf(48,width)
  var left:=area.position.x+12+i*(width+8) if shared else area.position.x+12
  out.append({"rect":Rect2(Vector2(left,area.end.y-43),Vector2(width,31)),"number":i+1,"charge":float(charge.charge),"label":"SHOT" if charge.charge>=game.SHOT_THRESHOLD else "LOW PASS"})
 return out
func _draw():
 for entry: Dictionary in entries():
  var rect: Rect2=entry.rect
  draw_rect(rect,Color(.04,.10,.10,.91))
  draw_string(preload("res://ui/ui_fonts.gd").bold(),rect.position+Vector2(7,15),"P%d · %s"%[entry.number,entry.label],HORIZONTAL_ALIGNMENT_LEFT,rect.size.x-14,12,Color("f6efdc"))
  var start:=rect.position+Vector2(7,24)
  draw_line(start,start+Vector2(rect.size.x-14,0),Color("34584d"),3)
  draw_line(start,start+Vector2((rect.size.x-14)*maxf(.035,float(entry.charge)),0),Color("f1ca76") if entry.charge>=game.SHOT_THRESHOLD else Color("79ddc4"),3)
  var threshold:=start+Vector2((rect.size.x-14)*game.SHOT_THRESHOLD,0)
  draw_line(threshold-Vector2(0,4),threshold+Vector2(0,4),Color("f6efdc"),1)
