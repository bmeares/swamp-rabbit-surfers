extends Control
# Controller face buttons use their physical circular shape; rebound keys stay accurate.
var entries: Array=[]
var dp:=1.0
var _rows: Array=[]
var _layout_key: Array=[]
func configure(next: Array, width: float, density: float):
 var prompts=load("res://ui/input_prompts.gd")
 var keys: Array=[]
 for entry in next: keys.append(prompts.key(entry[0]))
 var layout_key: Array=[next,width,density,keys,prompts.device()]
 if layout_key==_layout_key: return
 _layout_key=layout_key.duplicate(true)
 entries=next
 dp=density
 size.x=width
 _rows.clear()
 var font:=preload("res://ui/ui_fonts.gd").bold()
 var x:=0.0
 var y:=0.0
 for entry in entries:
  var key: String="Tap" if prompts.device()=="touch" else prompts.key(entry[0])
  var text: String=entry[1]
  var badge:=maxf(24*dp,font.get_string_size(key,HORIZONTAL_ALIGNMENT_LEFT,-1,roundi(13*dp)).x+10*dp)
  var width_needed:=badge+7*dp+font.get_string_size(text,HORIZONTAL_ALIGNMENT_LEFT,-1,roundi(14*dp)).x+16*dp
  if x>0 and x+width_needed>width: x=0; y+=30*dp
  _rows.append({"key":key,"text":text,"at":Vector2(x,y),"badge":badge})
  x+=width_needed
 size.y=y+26*dp if not entries.is_empty() else 0.0
 queue_redraw()
func _draw():
 var prompts=load("res://ui/input_prompts.gd")
 var font:=preload("res://ui/ui_fonts.gd").bold()
 for row in _rows:
  var at: Vector2=row.at
  var key: String=row.key
  var badge: float=row.badge
  var circle: bool=prompts.pad() and key in ["A","B","X","Y"]
  var tint: Color={"A":Color("83d4a2"),"B":Color("f08a6c"),"X":Color("70baf0"),"Y":Color("e8c547")}.get(key,Color("f4ead8"))
  if circle:
   draw_circle(at+Vector2(12,13)*dp,11*dp,Color("17251f"))
   draw_arc(at+Vector2(12,13)*dp,11*dp,0,TAU,32,tint,1.6*dp,true)
  else:
   var box:=StyleBoxFlat.new()
   box.bg_color=Color("233b31")
   box.border_color=tint
   box.set_border_width_all(1)
   box.set_corner_radius_all(roundi(5*dp))
   draw_style_box(box,Rect2(at+Vector2(0,2)*dp,Vector2(badge,23*dp)))
  var key_width:=font.get_string_size(key,HORIZONTAL_ALIGNMENT_LEFT,-1,roundi(13*dp)).x
  draw_string(font,at+Vector2((badge-key_width)*0.5,18*dp),key,HORIZONTAL_ALIGNMENT_LEFT,-1,roundi(13*dp),tint)
  draw_string(font,at+Vector2(badge+7*dp,18*dp),row.text,HORIZONTAL_ALIGNMENT_LEFT,-1,roundi(14*dp),Color("f4ead8"))
