extends Control
# One readable cause-and-effect meter; it never covers the target in world space.
var info: Dictionary={}
func _ready(): mouse_filter=Control.MOUSE_FILTER_IGNORE
func configure(value: Dictionary,width: float,density: float):
 info=value;size=Vector2(width,22*density);queue_redraw()
func _draw():
 var phase:=str(info.get("phase",""));var width:=size.x;var height:=size.y
 draw_style_box(_style(Color("263b35")),Rect2(Vector2.ZERO,size))
 var drive: float=maxf(0,float(info.get("power",0)))
 var fill: float=1-exp(-drive/90.0)
 if phase=="launch":
  var clean:=.78
  draw_style_box(_style(Color("718e47")),Rect2(Vector2(width*clean,2),Vector2(maxf(1,width*(1-clean)-2),height-4)))
  var x:=clampf(float(info.get("timing",0)),0,1)*maxf(0,width-4)+2
  draw_line(Vector2(x,3),Vector2(x,height-3),Color("fff4d1"),3,true)
  draw_line(Vector2(2,height-2),Vector2(maxf(2,width-2),height-2),Color("e8c547"),2)
 elif fill>0:
  # Drive keeps progressing beyond100; a separate strip remains visible
  # beneath the timing zone rather than appearing full at the green target.
  draw_line(Vector2(2,height-2),Vector2(2+maxf(1,(width-4)*fill),height-2),Color("e8c547"),2)
 var text: String=str(info.get("launch_style","DRIVE"))+" · SWING ON GREEN" if phase=="launch" else "DRIVE %d  ·  RALLY %d" % [roundi(drive),maxi(0,int(info.get("combo",0)))]
 var font:=ThemeDB.fallback_font;var font_size:=maxi(9,roundi(height*.55));var extent:=font.get_string_size(text,HORIZONTAL_ALIGNMENT_LEFT,-1,font_size)
 while extent.x>width-8 and font_size>8:
  font_size-=1;extent=font.get_string_size(text,HORIZONTAL_ALIGNMENT_LEFT,-1,font_size)
 draw_string(font,Vector2((width-extent.x)*.5,height*.72),text,HORIZONTAL_ALIGNMENT_LEFT,-1,font_size,Color("fff4d1"))
func _style(color: Color) -> StyleBoxFlat:
 var style:=StyleBoxFlat.new();style.bg_color=color;style.set_corner_radius_all(5);return style
