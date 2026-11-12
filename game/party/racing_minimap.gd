extends Control
# All Cup minimaps for this screen in one canvas item. The track outline is
# projected once per map rectangle; the canvas re-records only when a racer dot
# moves at least MOVE_PX (and never faster than MAX_HZ), not on every frame.
const PAINT=preload("res://party/racing_hud_paint.gd")
const ROUTES=preload("res://party/racing_routes.gd")
const MOVE_PX:=.75
const MAX_HZ:=20.0
const PAD:=Vector2(12,12)
var dashboard: Control
var maps: Array=[] # [{"rect":Rect2,"own":Array[String] local ids,"emphasis":String id or ""}]
var _routes: Dictionary={}
var _dots:=PackedVector2Array()
var _high:=PackedByteArray()
var _wait:=0.0
var draw_count:=0

func _ready():
 mouse_filter=Control.MOUSE_FILTER_IGNORE
 set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

func reset():
 _routes.clear();_dots.clear();queue_redraw()

static func project(at: Vector3,bounds: Rect2,area: Rect2) -> Vector2:
 var scale_value:=minf(area.size.x/maxf(1,bounds.size.x),area.size.y/maxf(1,bounds.size.y))
 return (area.get_center()+(Vector2(at.x,at.z)-bounds.get_center())*scale_value).clamp(area.position,area.end)

func route(rect: Rect2) -> Dictionary:
 var key:=rect
 if _routes.has(key):return _routes[key]
 var racing: Dictionary=dashboard.party.state.get("racing",{})
 var center: Array=racing.get("track",{}).get("center",racing.get("gates",[]))
 if center.size()<3:return {}
 var bounds:=Rect2(Vector2(center[0].x,center[0].z),Vector2.ONE)
 for at: Vector3 in center:bounds=bounds.expand(Vector2(at.x,at.z))
 var inset:=Rect2(rect.position+PAD,rect.size-PAD*2)
 var step:=maxi(1,center.size()/220)
 var path:=PackedVector2Array()
 for i in range(0,center.size(),step):path.append(project(center[i],bounds,inset))
 path.append(path[0])
 # Rooftop runs (the high line) from racing_routes, drawn beside the road on
 # their side so players can see where to go up.
 var roofs: Array=[]
 var game: RefCounted=dashboard.party._game_module()
 if game and game.has_method("at_distance") and float(game.get("length"))>0:
  var total: float=game.length
  for element: Dictionary in ROUTES.roof_elements(str(racing.get("course","unity")),total):
   var line:=PackedVector2Array()
   for k in 5:
    var station:=float(element.start)+float(element.span)*k/4.0
    var at: Vector3=game.at_distance(station)+game.forward_at(station).cross(Vector3.UP)*-float(element.side)*3.0
    line.append(project(at,bounds,inset))
   roofs.append(line)
 var start: Vector2=path[0];var ahead: Vector2=path[mini(2,path.size()-1)]
 var data: Dictionary={"path":path,"bounds":bounds,"inset":inset,"roofs":roofs,"start":start,"start_dir":(ahead-start).normalized()}
 _routes[key]=data
 return data

func _process(dt: float):
 _wait-=dt
 if maps.is_empty() or not visible or not dashboard._active():return
 if _wait>0:return
 var riders: Dictionary=dashboard.party._riders()
 var index:=0;var moved:=false
 for entry: Dictionary in maps:
  var data:=route(entry.rect)
  if data.is_empty():continue
  for id: String in dashboard.party.state.roster:
   var rider: Node3D=riders.get(id)
   var p:=project(rider.global_position,data.bounds,data.inset) if is_instance_valid(rider) and rider.global_position.is_finite() else Vector2.INF
   var high:=int(dashboard.model.elevated(rider,dashboard.party.state.roster[id])) if dashboard.model and is_instance_valid(rider) else 0
   if index>=_dots.size():_dots.append(p);_high.append(high);moved=true
   elif not p.is_finite() or not _dots[index].is_finite() or _dots[index].distance_squared_to(p)>=MOVE_PX*MOVE_PX or _high[index]!=high:_dots[index]=p;_high[index]=high;moved=true
   index+=1
 if index!=_dots.size():_dots.resize(index);_high.resize(index);moved=true
 if moved:queue_redraw();_wait=1.0/MAX_HZ

func _draw():
 draw_count+=1
 if not dashboard._active():return
 var index:=0;var party: Node=dashboard.party;var ids: Array=party.state.roster.keys()
 for entry: Dictionary in maps:
  var rect: Rect2=entry.rect;var data:=route(rect)
  PAINT.plate(self,rect,Color(PAINT.TRACK,.8),14,.72)
  if data.is_empty():continue
  draw_polyline(data.path,Color(PAINT.INK,.95),9,true)
  draw_polyline(data.path,PAINT.TRACK,6,true)
  draw_polyline(data.path,Color("d7e3d6"),2.5,true)
  for line: PackedVector2Array in data.roofs:draw_polyline(line,PAINT.SKY,4,true)
  var side: Vector2=data.start_dir.orthogonal()
  draw_line(data.start-side*6,data.start+side*6,PAINT.PAPER,3,true)
  # Loose power orbs knocked off riders (state.racing.drops), by kind colour.
  for drop: Dictionary in entry.get("drops",[]):PAINT.item_icon(self,drop.point,"pickup",4.0,PAINT.POWER_COLORS.get(drop.kind,PAINT.PAPER))
  for pickup: Vector2 in entry.get("items",[]):PAINT.item_icon(self,pickup,"pickup",3.5,PAINT.GOLD)
  var base:=index
  # Rivals first, finished riders dimmed, own/local riders on top and larger.
  for pass_index in 2:
   for i in ids.size():
    var p: Vector2=_dots[base+i] if base+i<_dots.size() else Vector2.INF
    if not p.is_finite():continue
    var id: String=ids[i];var local: bool=id in entry.own
    if local!=(pass_index==1):continue
    var color: Color=party.COLORS[posmod(i,party.COLORS.size())]
    var done: bool=float(party.state.roster[id].get("finish",-1))>=0
    if done:color=Color(color.lerp(PAINT.MUTED,.55),.7)
    var emphasis: bool=id==str(entry.get("emphasis",""))
    var radius:=7.5 if emphasis else 6.0 if local else 4.2
    if emphasis:draw_arc(p,radius+3.5,0,TAU,24,PAINT.PAPER,2,true)
    if base+i<_high.size() and _high[base+i]==1:
     # On the rooftop high line: sky ring and a small up-chevron.
     draw_arc(p,radius+2.5,0,TAU,20,PAINT.SKY,2,true);PAINT.chevron(self,p-Vector2(0,radius+6),Vector2.UP,6,PAINT.SKY,2)
    draw_circle(p,radius+1.5,PAINT.INK);draw_circle(p,radius,color)
    if local:PAINT.text(self,p+Vector2(0,radius*.5),PAINT.number(i+1),roundi(radius*1.35),PAINT.INK,"bold",0,HORIZONTAL_ALIGNMENT_CENTER)
  index+=ids.size()
