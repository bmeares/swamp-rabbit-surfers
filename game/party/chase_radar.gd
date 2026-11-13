extends Control
# Read-only, north-up radar. Every local split view gets its own focus; shared
# screens get one group radar. Nearby roles are visible to both sides.
const RANGE_M:=100.0*.3048
const CELL:=32.0
const UPDATE_SECONDS:=.1
const SEARCHER:=Color("f08a6c")
const HIDER:=Color("5fc9b8")
const PAPER:=Color("f6efdc")
var party: Node
var _wait:=0.0
var _roads: Array=[]
var _grid: Dictionary={}
var _frame: Array=[]

func _ready():
 name="ChaseRadar";mouse_filter=Control.MOUSE_FILTER_IGNORE
 set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
 var raw: Variant=JSON.parse_string(FileAccess.get_file_as_string("res://data/party_downtown.json"))
 if raw is Dictionary:
  var points: Array=raw.get("points",[])
  for edge in raw.get("edges",[]):
   var a:=Vector2(points[int(edge[0])][0],points[int(edge[0])][1]);var b:=Vector2(points[int(edge[1])][0],points[int(edge[1])][1])
   var index:=_roads.size();_roads.append([a,b])
   var first:=Vector2i((a.min(b)/CELL).floor());var last:=Vector2i((a.max(b)/CELL).floor())
   for x in range(first.x,last.x+1):
    for y in range(first.y,last.y+1):
     var key:=Vector2i(x,y)
     if not _grid.has(key):_grid[key]=[]
     _grid[key].append(index)

static func layout(area: Rect2) -> Rect2:
 var diameter:=clampf(minf(area.size.x*.23,area.size.y*.36),60,148)
 var extent:=Vector2(diameter+16,diameter+42)
 var top:=52.0 if area.size.x<800 or area.size.y<600 else 10.0
 return Rect2(Vector2(area.end.x-extent.x-10,area.position.y+top),extent)

func active() -> bool:
 return is_instance_valid(party) and party.main!=null and party.state.get("kind","")=="manhunt" and party.state.get("phase","") in ["countdown","playing"]

func views() -> Array:
 var out: Array=[]
 if not active():return out
 var people: Array=party.main.local_riders();var coop: Node=party.main.get("coop")
 var full:=Rect2(Vector2.ZERO,get_viewport_rect().size)
 var shared: bool=people.size()>1 and coop!=null and coop.has_method("effective_shared") and coop.effective_shared()
 if shared:
  var middle:=Vector2.ZERO;var count:=0
  for rider: Node3D in people:
   if party.state.roster.has(party._id(rider)) and rider.global_position.is_finite():middle+=Vector2(rider.global_position.x,rider.global_position.z);count+=1
  if count>0:
   middle/=count;var reach:=RANGE_M
   for rider: Node3D in people:reach=maxf(reach,middle.distance_to(Vector2(rider.global_position.x,rider.global_position.z))*1.08)
   out.append({"id":"","area":full,"origin":middle,"range":reach,"yaw":0.0,"shared":true})
  return out
 var rects: Array=coop._rects(people.size(),full.size) if people.size()>1 and coop!=null and coop.has_method("_rects") else []
 for index in people.size():
  var rider: Node3D=people[index];var id: String=party._id(rider)
  if not party.state.roster.has(id) or not rider.global_position.is_finite():continue
  out.append({"id":id,"area":rects[index] if index<rects.size() else full,"origin":Vector2(rider.global_position.x,rider.global_position.z),"range":RANGE_M,"yaw":rider.rotation.y,"shared":false})
 return out

func snapshot(view: Dictionary) -> Dictionary:
 var out: Dictionary={"view":view,"rect":layout(view.area),"blips":[],"pings":[],"lanterns":[]}
 var people: Dictionary=party._riders();var ids: Array=party.state.roster.keys()
 for id in ids:
  var rider: Node3D=people.get(id)
  if not is_instance_valid(rider) or not rider.global_position.is_finite():continue
  var offset:=Vector2(rider.global_position.x,rider.global_position.z)-Vector2(view.origin)
  if offset.length()>float(view.range):continue
  var searcher: bool=party.state.roster[id].get("searcher",false)
  out.blips.append({"id":str(id),"number":ids.find(id)+1,"offset":offset,"color":SEARCHER if searcher else HIDER,"self":str(id)==str(view.id),"searcher":searcher})
 var state: Dictionary=party.state.get("playground",{})
 if state.get("solo",false):
  var seeker: Array=state.get("seeker",[])
  if seeker.size()==2:
   var offset:=Vector2(seeker[0],seeker[1])-Vector2(view.origin)
   if offset.length()<=float(view.range):out.blips.append({"id":"solo","number":0,"offset":offset,"color":SEARCHER,"self":false,"searcher":true})
 if float(state.get("ping_until",-1))>=float(party.state.get("elapsed",0)):
  for point in state.get("pings",[]):
   if point is Array and point.size()>=3:
    var offset:=Vector2(point[0],point[2])-Vector2(view.origin)
    out.pings.append(offset.limit_length(float(view.range)*.94))
 if state.get("pursuit_mode",false):
  for point in state.get("pursuit",{}).get("lanterns",[]):
   var offset:=Vector2(point[0],point[1])-Vector2(view.origin)
   if offset.length()<=float(view.range):out.lanterns.append(offset)
 return out

func _process(delta: float):
 visible=active() and not get_tree().paused and not is_instance_valid(party.panel)
 if not visible:return
 _wait-=delta
 if _wait>0:return
 _wait=UPDATE_SECONDS;_frame.clear()
 for view in views():_frame.append(snapshot(view))
 queue_redraw()

func _draw():
 for frame in _frame:_paint(frame)

func _paint(frame: Dictionary):
 var view: Dictionary=frame.view;var rect: Rect2=frame.rect
 var diameter:=rect.size.x-16;var radius:=diameter*.5
 var center:=rect.position+Vector2(rect.size.x*.5,18+radius)
 var zoom:=radius/float(view.range)
 var style:=StyleBoxFlat.new();style.bg_color=Color(.025,.065,.06,.9);style.border_color=Color("5b8074");style.set_border_width_all(1);style.set_corner_radius_all(10)
 draw_style_box(style,rect)
 draw_circle(center,radius,Color("122c28"))
 var seen: Dictionary={};var origin: Vector2=view.origin
 var first:=Vector2i(((origin-Vector2.ONE*float(view.range))/CELL).floor());var last:=Vector2i(((origin+Vector2.ONE*float(view.range))/CELL).floor())
 for x in range(first.x,last.x+1):
  for y in range(first.y,last.y+1):
   for index in _grid.get(Vector2i(x,y),[]):
    if seen.has(index):continue
    seen[index]=true
    var edge: Array=_roads[index]
    _road((Vector2(edge[0])-origin)*zoom,(Vector2(edge[1])-origin)*zoom,center,radius)
 for distance in [20.0*.3048,40.0*.3048,float(view.range)]:
  draw_arc(center,minf(radius,distance*zoom),0,TAU,48,Color(.7,.83,.76,.25),1,true)
 var font:=get_theme_default_font();var text_size:=11 if diameter<100 else 13
 var title:="GROUP RADAR" if view.shared else "P%d · %s" % [party.state.roster.keys().find(view.id)+1,"SEARCHER" if party.state.roster.get(view.id,{}).get("searcher",false) else "HIDER"]
 draw_string(font,rect.position+Vector2(6,12),title,HORIZONTAL_ALIGNMENT_LEFT,rect.size.x-10,text_size,PAPER)
 draw_string(font,center+Vector2(-3,-radius+11),"N",HORIZONTAL_ALIGNMENT_LEFT,-1,10,PAPER)
 for offset: Vector2 in frame.lanterns:draw_circle(center+offset*zoom,2,Color("ffd56a"))
 for offset: Vector2 in frame.pings:
  var at:=center+offset*zoom
  draw_arc(at,4,0,TAU,12,Color("ffd56a"),1.5,true)
 for blip: Dictionary in frame.blips:
  var at:=center+Vector2(blip.offset)*zoom
  draw_circle(at,4 if blip.self else 3,Color("071a16"))
  draw_circle(at,3 if blip.self else 2.4,PAPER if blip.self else blip.color)
  if int(blip.number)>0 and not blip.self and diameter>=90:draw_string(font,at+Vector2(4,-3),str(blip.number),HORIZONTAL_ALIGNMENT_LEFT,-1,10,blip.color)
 if not view.shared:
  var forward:=Vector2(-sin(float(view.yaw)),-cos(float(view.yaw)));var side:=Vector2(-forward.y,forward.x)
  var shape:=PackedVector2Array([center+forward*7,center-forward*4+side*4,center-forward*4-side*4])
  draw_colored_polygon(shape,PAPER)
 draw_string(font,Vector2(rect.position.x+6,rect.end.y-7),"RADAR · %d ft" % roundi(float(view.range)/.3048),HORIZONTAL_ALIGNMENT_LEFT,rect.size.x-10,text_size,Color("aec8bb"))

# Clip each street segment to the circle, including segments with both ends outside.
func _road(a: Vector2,b: Vector2,center: Vector2,radius: float):
 var delta:=b-a;var aa:=delta.length_squared()
 if aa<.001:return
 var bb:=2*a.dot(delta);var cc:=a.length_squared()-radius*radius
 var discriminant:=bb*bb-4*aa*cc
 if discriminant<0:return
 var root:=sqrt(discriminant);var low:=maxf(0,(-bb-root)/(2*aa));var high:=minf(1,(-bb+root)/(2*aa))
 if low<=high:draw_line(center+a+delta*low,center+a+delta*high,Color("54736a"),1,true)
