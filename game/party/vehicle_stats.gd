extends Control
# The same fixed scales on every card/editor; no invented ratings or build buffs.
# Optional rows (air control, sprint tank) appear only when some race profile
# defines that key; rides without it use the neutral default for comparison.
const RULES=preload("res://party/vehicle_rules.gd")
const HANDLING=preload("res://party/racing_handling.gd")
const LABELS:=["Speed","Pickup","Grip"]
const COLORS:=[Color("f0c978"),Color("82ddc1"),Color("8ccbea")]
# [profile key, label, colour, value for rides that omit the key]
const OPTIONAL:=[["air","Air",Color("f29162"),1.0],["sprint_capacity","Sprint",Color("aacc79"),1.0]]
const MAX_OPTIONAL_COMPACT:=2
const TRACK_COLOR:=Color("321f16")
const TEXT_COLOR:=Color("fff1d6")
const HOP_OFF:=Color("906749")
const MAX_HOPS:=3
const FONT_SMALL:=13
const FONT_LARGE:=15
var selected:="bike"
var dp:=1.0
var compact:=true
var _bars: Dictionary={}

func setup(vehicle: String,density:=1.0,small:=true):
 name="VehicleStats";dp=density;compact=small
 mouse_filter=Control.MOUSE_FILTER_IGNORE
 size_flags_horizontal=Control.SIZE_EXPAND_FILL
 set_vehicle(vehicle)

# [key, label, colour] for each optional stat the race profiles define.
static func optional_rows() -> Array:
 return OPTIONAL.filter(func(entry):return RULES.RACE_CHOICES.any(func(key):return RULES.race_profile(key).has(entry[0])))

func _rows() -> Array:
 var rows: Array=[]
 for i in LABELS.size():rows.append([LABELS[i],COLORS[i]])
 var extra:=optional_rows()
 if compact:extra=extra.slice(0,MAX_OPTIONAL_COMPACT)
 for entry: Array in extra:rows.append([entry[1],entry[2]])
 return rows

# Compact cards name the hop count under the model instead (see hop_text).
func row_count() -> int:return _rows().size()+int(RULES.race_profile(selected).has("hops") and not compact)

static func hop_text(vehicle: String) -> String:
 var hops:=int(RULES.race_profile(vehicle).get("hops",0))
 return "%d air %s"%[hops,"hop" if hops==1 else "hops"]

func _pitch() -> float:return (14 if compact else 23)*dp

func set_vehicle(vehicle: String):
 selected=str(RULES.race_profile(vehicle).vehicle)
 var profile: Dictionary=RULES.race_profile(selected)
 custom_minimum_size=Vector2((92 if compact else 118)*dp,_pitch()*row_count())
 var hops:=int(profile.get("hops",0))
 tooltip_text="%d mph cruise · %.1f m/s² pickup · %.1f m/s² corner grip · %d air %s" % [roundi(profile.speed*2.23694),profile.accel,HANDLING.grip(profile.turn),hops,"hop" if hops==1 else "hops"]
 queue_redraw()

static func measures(vehicle: String) -> Array[float]:
 var profile: Dictionary=RULES.race_profile(vehicle)
 var out: Array[float]=[float(profile.speed),float(profile.accel),HANDLING.grip(float(profile.turn))]
 for entry: Array in optional_rows():out.append(float(profile.get(entry[0],entry[3])))
 return out

static func ratios(vehicle: String) -> Array[float]:
 var values:=measures(vehicle);var maximum: Array[float]=[]
 maximum.resize(values.size());maximum.fill(0.0)
 for key in RULES.RACE_CHOICES:
  var other:=measures(key)
  for i in mini(values.size(),other.size()):maximum[i]=maxf(maximum[i],other[i])
 for i in values.size():values[i]=clampf(values[i]/maxf(.0001,maximum[i]),0,1)
 return values

func _draw():
 var font:=get_theme_font("font","Label");var fs:=roundi((FONT_SMALL if compact else FONT_LARGE)*dp)
 var pitch:=_pitch();var start: float=(50 if compact else 62)*dp
 var end:=maxf(start+20*dp,size.x-3*dp);var values:=ratios(selected)
 var thickness:=(6 if compact else 8)*dp;var rows:=_rows()
 for i in rows.size():
  var y:=pitch*i
  draw_string(font,Vector2(0,y+fs),rows[i][0],HORIZONTAL_ALIGNMENT_LEFT,start-4*dp,fs,TEXT_COLOR)
  var track:=Rect2(start,y+(fs-thickness)*.5+2*dp,end-start,thickness)
  draw_style_box(_bar(TRACK_COLOR),track)
  track.size.x=maxf(thickness,track.size.x*values[i]);draw_style_box(_bar(rows[i][1]),track)
 # Air hops are a count, not a scale: draw them as pips.
 if compact or not RULES.race_profile(selected).has("hops"):return
 var y:=pitch*rows.size();var hops:=int(RULES.race_profile(selected).get("hops",0))
 draw_string(font,Vector2(0,y+fs),"Hops",HORIZONTAL_ALIGNMENT_LEFT,start-4*dp,fs,TEXT_COLOR)
 var radius:=thickness*.75
 for i in MAX_HOPS:
  var at:=Vector2(start+radius+i*radius*3.2,y+fs*.5+2*dp)
  draw_circle(at,radius,COLORS[1] if i<hops else HOP_OFF)

func _bar(color: Color) -> StyleBoxFlat:
 var key:=color.to_html()
 if not _bars.has(key):
  var box:=StyleBoxFlat.new();box.bg_color=color;box.set_corner_radius_all(roundi(3*dp));_bars[key]=box
 return _bars[key]
