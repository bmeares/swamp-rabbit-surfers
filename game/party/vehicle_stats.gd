extends Control
# The same fixed scales on every card/editor; no invented ratings or build buffs.
const RULES=preload("res://party/vehicle_rules.gd")
const HANDLING=preload("res://party/racing_handling.gd")
var selected:="bike"
var dp:=1.0
var compact:=true
const LABELS:=["Speed","Pickup","Grip"]
const COLORS:=[Color("f0c978"),Color("82ddc1"),Color("8ccbea")]

func setup(vehicle: String,density:=1.0,small:=true):
 name="VehicleStats";dp=density;compact=small
 mouse_filter=Control.MOUSE_FILTER_IGNORE
 custom_minimum_size=Vector2(124,42 if compact else 70)*dp
 size_flags_horizontal=Control.SIZE_EXPAND_FILL
 set_vehicle(vehicle)

func set_vehicle(vehicle: String):
 selected=str(RULES.race_profile(vehicle).vehicle)
 var profile: Dictionary=RULES.race_profile(selected)
 tooltip_text="%d mph cruise · %.1f m/s² pickup · %.1f m/s² corner grip · %d air hops" % [roundi(profile.speed*2.23694),profile.accel,HANDLING.grip(profile.turn),profile.hops]
 queue_redraw()

static func measures(vehicle: String) -> Array[float]:
 var profile: Dictionary=RULES.race_profile(vehicle)
 return [float(profile.speed),float(profile.accel),HANDLING.grip(float(profile.turn))]

static func ratios(vehicle: String) -> Array[float]:
 var values:=measures(vehicle);var maximum: Array[float]=[0.0,0.0,0.0]
 for key in RULES.RACE_CHOICES:
  var other:=measures(key)
  for i in 3:maximum[i]=maxf(maximum[i],other[i])
 for i in 3:values[i]=clampf(values[i]/maximum[i],0,1)
 return values

func _draw():
 var font:=get_theme_font("font","Label");var fs:=roundi((12 if compact else 15)*dp)
 var pitch: float=(14 if compact else 23)*dp;var start: float=(45 if compact else 62)*dp
 var end:=maxf(start+20*dp,size.x-3*dp);var values:=ratios(selected)
 for i in 3:
  var y:=pitch*i
  draw_string(font,Vector2(0,y+fs),LABELS[i],HORIZONTAL_ALIGNMENT_LEFT,start-4*dp,fs,Color("e2ede7"))
  var track:=Rect2(start,y+pitch*.38,end-start,6*dp)
  draw_style_box(_bar(Color("29483f")),track)
  track.size.x*=values[i];draw_style_box(_bar(COLORS[i]),track)

func _bar(color: Color) -> StyleBoxFlat:
 var box:=StyleBoxFlat.new();box.bg_color=color;box.set_corner_radius_all(roundi(3*dp));return box
