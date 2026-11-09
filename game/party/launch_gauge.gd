extends Control
# A readable aim/ball state strip; scoring never depends on a hidden timing meter.
var info: Dictionary={}
func _ready(): mouse_filter=Control.MOUSE_FILTER_IGNORE
func configure(value: Dictionary,width: float,density: float):
 info=value;size=Vector2(width,22*density);queue_redraw()
func _draw():
 var width:=size.x;var height:=size.y
 var style:=StyleBoxFlat.new();style.bg_color=Color("263b35");style.set_corner_radius_all(5)
 draw_style_box(style,Rect2(Vector2.ZERO,size))
 var ready: bool=info.get("ball_phase","")=="ready"
 var color: Color=[Color("70baf0"),Color("e8c547")][clampi(int(info.get("team",0)),0,1)]
 var fill:=clampf((float(info.get("angle",25))-10)/34,0,1)
 draw_line(Vector2(2,height-2),Vector2(2+maxf(1,(width-4)*fill),height-2),color,2)
 var text: String="BALL READY · %s %d°"%[str(info.get("launch_style","LOW")),roundi(float(info.get("angle",25)))] if ready else "BALL AWAY · KEEP MOVING" if info.get("ball_phase","")=="flight" else "BALL RETURNING · %.1fs"%float(info.get("seconds",0))
 var font:=ThemeDB.fallback_font;var font_size:=maxi(9,roundi(height*.55));var extent:=font.get_string_size(text,HORIZONTAL_ALIGNMENT_LEFT,-1,font_size)
 while extent.x>width-8 and font_size>8:
  font_size-=1;extent=font.get_string_size(text,HORIZONTAL_ALIGNMENT_LEFT,-1,font_size)
 draw_string(font,Vector2((width-extent.x)*.5,height*.72),text,HORIZONTAL_ALIGNMENT_LEFT,-1,font_size,Color("fff4d1"))
