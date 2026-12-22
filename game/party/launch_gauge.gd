extends Control
# Fort Fight HUD strip (per local seat): your fort's health pips on the left and a
# role readout on the right: the tee ball's launch angle for a slugger, a heat bar
# for a mounted gunner, the charge cue otherwise. Scoring never depends on it.
const PIPS_WIDTH:=.42
var info: Dictionary={}:
 set(value):
  var changed: bool=_key(value)!=_key(info)
  info=value
  if changed:queue_redraw()
func _ready(): mouse_filter=Control.MOUSE_FILTER_IGNORE
func configure(value: Dictionary,width: float,density: float):
 info=value;size=Vector2(width,22*density);queue_redraw()
static func _key(value: Dictionary) -> Array:
 return [value.get("ball_phase",""),value.get("role",""),value.get("mounted",false),snappedf(float(value.get("heat",0)),.04),value.get("overheated",false),value.get("fort_left",0),value.get("rebuilding",false),value.get("near_turret",false),roundi(float(value.get("angle",0))),snappedf(float(value.get("seconds",0)),.1)]
func _text(label: String,rect: Rect2,color: Color):
 var font:=preload("res://ui/ui_fonts.gd").bold();var font_size:=maxi(9,roundi(rect.size.y*.55));var extent:=font.get_string_size(label,HORIZONTAL_ALIGNMENT_LEFT,-1,font_size)
 while extent.x>rect.size.x-6 and font_size>8:
  font_size-=1;extent=font.get_string_size(label,HORIZONTAL_ALIGNMENT_LEFT,-1,font_size)
 draw_string(font,Vector2(rect.position.x+(rect.size.x-extent.x)*.5,rect.position.y+rect.size.y*.72),label,HORIZONTAL_ALIGNMENT_LEFT,-1,font_size,color)
func _draw():
 var width:=size.x;var height:=size.y
 var style:=StyleBoxFlat.new();style.bg_color=Color("263b35");style.set_corner_radius_all(5)
 draw_style_box(style,Rect2(Vector2.ZERO,size))
 var color: Color=[Color("70baf0"),Color("e8c547")][clampi(int(info.get("team",0)),0,1)]
 # Fort health: one pip per standing block of your own fort.
 var total:=maxi(1,int(info.get("fort_total",10)));var left:=int(info.get("fort_left",total))
 var pips:=Rect2(4,height*.22,width*PIPS_WIDTH-8,height*.56);var gap:=2.0;var pip_w:=(pips.size.x-gap*(total-1))/total
 for index in total:
  var on: bool=index<left
  draw_rect(Rect2(pips.position.x+index*(pip_w+gap),pips.position.y,pip_w,pips.size.y),color if on else Color(color,.18))
 if bool(info.get("rebuilding",false)):_text("REBUILDING",pips,Color("fff4d1"))
 var right:=Rect2(width*PIPS_WIDTH,0,width*(1-PIPS_WIDTH),height)
 if bool(info.get("mounted",false)):
  var heat:=clampf(float(info.get("heat",0)),0,1);var hot:=bool(info.get("overheated",false))
  var bar:=Rect2(right.position.x+2,height-5,(right.size.x-6)*heat,3)
  draw_rect(bar,Color("7fe07a").lerp(Color("ff5a3c"),heat))
  _text("OVERHEATED · COOLING" if hot else "TURRET · HEAT %d%%"%roundi(heat*100),right,Color("ff9a8a") if hot else Color("fff4d1"))
  return
 var role:=str(info.get("role","slugger"))
 var label:="USE · MAN THE TURRET" if bool(info.get("near_turret",false)) else "CHARGE · SWING TO BONK"
 if role=="slugger":
  var phase:=str(info.get("ball_phase",""))
  label="%s %d° · SWING"%[str(info.get("launch_style","LOW")),roundi(float(info.get("angle",25)))] if phase=="ready" else "MORTAR AWAY" if phase=="flight" else "BALL BACK %.1fs"%float(info.get("seconds",0))
  var fill:=clampf((float(info.get("angle",25))-10)/34,0,1)
  draw_line(Vector2(right.position.x+2,height-2),Vector2(right.position.x+2+maxf(1,(right.size.x-6)*fill),height-2),color,2)
 _text(label,right,Color("fff4d1"))
