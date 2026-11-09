extends Control
# Each separate camera gets a dashboard; Shared view gets one map and clock
# with a compact card for each local seat. Course geometry stays cached.
const FEEL=preload("res://player/feel_prefs.gd")
const PROMPTS=preload("res://ui/input_prompts.gd")
const INK=Color("132b2c")
const PAPER=Color("f6efdc")
const MINT=Color("79ddc4")
const GOLD=Color("f4ce76")
const RACE_ITEMS=preload("res://party/racing_items.gd")
const ITEM_NAMES={"tailwind":"TAILWIND","bubble":"BUBBLE","confetti":"TRAIL POPPER","snack":"PICNIC SNACK","jetpack":"JETPACK"}
var party: Node
var _round:=-1
var _phase:=""
var _phase_age:=0.0
var _ages: Dictionary={}
var _previous: Dictionary={}
var _route_cache: Dictionary={}
var _styles: Dictionary={}
var _calm:=false
var _finish_window_age:=20.0
var _finish_window:=false
var _prompt_key: Array=[]
var _prompts: Dictionary={}

func _ready():
 mouse_filter=Control.MOUSE_FILTER_IGNORE
 set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

func _active() -> bool:
 return is_instance_valid(party) and party.main!=null and party.state.get("kind","")=="greenville_race"

func _process(dt: float):
 if not _active():
  if visible: hide()
  return
 show()
 _calm=FEEL.reduce_motion()
 var bindings: Array=party._hud_bindings_key([["jump",""],["gear",""],["use",""]])
 if bindings!=_prompt_key:
  _prompt_key=bindings
  for action: String in ["jump","gear","use"]:_prompts[action]=PROMPTS.key(action)
 var state: Dictionary=party.state
 if _round!=int(state.get("round",-1)):
  _round=int(state.round);_ages.clear();_previous.clear();_route_cache.clear();_phase="";_finish_window=false
 if _phase!=str(state.phase):_phase=str(state.phase);_phase_age=0
 _phase_age+=dt
 var grace: bool=float(state.get("racing",{}).get("finished_at",-1))>=0
 if grace and not _finish_window:_finish_window_age=0
 _finish_window=grace;_finish_window_age+=dt
 for id: String in state.roster:
  var row: Dictionary=state.roster[id]
  var values: Array=[str(row.get("item","")),row.get("race",{}).get("lap_times",[]).size(),float(row.get("finish",-1)),int(row.get("race",{}).get("item_seq",0))]
  var before: Array=_previous.get(id,values)
  var ages: Dictionary=_ages.get(id,{"item":10.0,"lap":10.0,"finish":10.0,"use":10.0})
  for key: String in ages: ages[key]=minf(20,float(ages[key])+dt)
  if values[0]!=before[0] and values[0]!="":ages.item=0.0
  if values[0]=="" and before[0]!="":ages.use=0.0
  if int(values[1])>int(before[1]) and int(values[1])==1:ages.lap=0.0
  if float(values[2])>=0 and float(before[2])<0:ages.finish=0.0
  _ages[id]=ages;_previous[id]=values
 queue_redraw()

func views() -> Array:
 var result: Array=[]
 if not _active():return result
 var local: Array=party.main.local_riders()
 var coop: Node=party.main.get("coop")
 for i in local.size():
  var rider: Node3D=local[i]
  var id: String=party._id(rider)
  if not party.state.roster.has(id):continue
  var area:=Rect2(Vector2.ZERO,get_viewport_rect().size)
  if coop and not coop.effective_shared():
   if i==0 and not coop._p1.is_empty():area=coop._p1.box.get_global_rect()
   else:
    for member: Dictionary in coop.members:
     if member.rider==rider and member.has("view"):area=member.view.box.get_global_rect()
  result.append({"id":id,"rider":rider,"area":area,"number":i+1,"hops":hop_state(rider)})
 return result

static func hop_state(rider: Node) -> Dictionary:
 var maximum:=clampi(int(rider.air_hops_max),0,3)
 return {"maximum":maximum,"remaining":clampi(maximum-int(rider.air_hops_used),0,maximum)}

func shared_view(local: Array) -> bool:
 var coop: Node=party.main.get("coop") if _active() else null
 return local.size()>1 and is_instance_valid(coop) and coop.effective_shared()

static func shared_layout(area: Rect2,count: int) -> Dictionary:
 # Each seat owns one compact card. A single clock and map belong to the
 # shared scene; a viewport-sized _view is never drawn once per local rider.
 var margin:=10.0;var gap:=8.0;var available:=maxf(1,area.size.x-margin*2)
 var max_columns:=maxi(1,floori((available+gap)/176.0))
 var rows:=ceili(float(clampi(count,1,6))/max_columns)
 var columns:=ceili(float(clampi(count,1,6))/rows)
 var width:=minf(244,(available-gap*(columns-1))/columns)
 var cards: Array[Rect2]=[]
 for i in count:
  var row:=i/columns;var in_row:=mini(columns,count-row*columns)
  var row_width:=width*in_row+gap*(in_row-1)
  var x:=area.get_center().x-row_width*.5+(i%columns)*(width+gap)
  cards.append(Rect2(Vector2(x,area.position.y+44+row*100),Vector2(width,92)))
 var map_size:=Vector2(clampf(area.size.x*.19,126,194),clampf(area.size.y*.22,90,144))
 var map_area:=Rect2(area.end-map_size-Vector2.ONE*margin,map_size)
 return {"cards":cards,"map":map_area,"timer":Rect2(Vector2(area.end.x-142,area.position.y+9),Vector2(132,28)),"title":Rect2(area.position+Vector2(10,8),Vector2(maxf(1,area.size.x-168),28)),"center":Vector2(area.get_center().x,lerpf(area.position.y+44+rows*100,area.end.y,.5))}

func _shared_notice(id: String,row: Dictionary) -> Dictionary:
 var race: Dictionary=row.get("race",{});var elapsed:=float(party.state.get("elapsed",0))
 if float(row.get("finish",-1))>=0:return {"text":"FINISHED · "+_ordinal(_place(id)),"color":GOLD,"urgent":false}
 if RACE_ITEMS.active(row,elapsed):return {"text":"JETPACK · GUIDED %.1fs"%maxf(0,float(race.jetpack_until)-elapsed),"color":GOLD,"urgent":false}
 if not party._game_module().incoming(id).is_empty():
  return {"text":"POPPER · GUARD ON" if float(row.get("shield",0))>0 else "POPPER · HOP / GUARD","color":Color("92d7ff") if float(row.get("shield",0))>0 else Color("f2b47f"),"urgent":true}
 if float(race.get("wrongway",0))>.7:return {"text":"WRONG WAY","color":Color("f2b47f"),"urgent":true}
 if float(race.get("offtrack",0))>1:return {"text":str(_prompts.get("use",""))+" · RETURN TO ROAD","color":GOLD,"urgent":true}
 if float(race.get("feedback",{}).get("until",-1))>elapsed:
  var feedback:=str(race.feedback.get("kind",""))
  return {"text":{"hit":"POPPER HIT!","tagged":"TAGGED · BRIEF SLOW","block":"BUBBLE BLOCK!","blocked":"RIVAL BLOCKED","draft":"SLIPSTREAM BOOST","carve":"CLEAN CORNER!","landing":"SMOOTH LANDING!","snack":"SNACK · SLOW CLEARED","jetpack_wait":"JETPACK · LAND TO USE","jetpack_burst":"JETPACK · SHORT BURST"}.get(feedback,""),"color":Color("92d7ff") if feedback in ["block","blocked"] else GOLD,"urgent":feedback=="tagged"}
 if float(row.get("shield",0))>0:return {"text":"GUARD · %.1fs"%float(row.shield),"color":Color("92d7ff"),"urgent":false}
 if float(race.get("recovery_until",0))>elapsed:return {"text":"SAFE RETURN","color":Color("92d7ff"),"urgent":false}
 if float(party.state.get("racing",{}).get("finished_at",-1))>=0:return {"text":"FINISH BEFORE 0:00","color":GOLD,"urgent":true}
 if float(_ages.get(id,{}).get("lap",10))<2.2:return {"text":"FINAL LAP","color":GOLD,"urgent":false}
 return {"text":"","color":MINT,"urgent":false}

# The renderer consumes this exact seat model. Keeping layout and ownership
# explicit also lets the focused check inspect real two-to-six-player state.
func shared_model(local: Array=[],area:=Rect2()) -> Dictionary:
 if local.is_empty():local=views()
 if not shared_view(local):return {}
 if area.size==Vector2.ZERO:area=get_viewport_rect()
 var layout:=shared_layout(area,local.size());var cards: Array=[]
 var ids: Array=party.state.roster.keys();var local_ids: Array=[];var local_numbers: Dictionary={}
 for i in local.size():
  var view: Dictionary=local[i];var id:=str(view.id);local_ids.append(id);local_numbers[id]=int(view.number)
  var row: Dictionary=party.state.roster[id];var notice:=_shared_notice(id,row)
  var mph:=roundi(absf(float(view.rider.speed))*2.236936)
  if str(notice.text)=="":
   var skill:=str(row.get("race",{}).get("skill",{}).get("label",""))
   notice.text="TAILWIND · %d mph"%mph if float(row.get("boost",0))>0 else "%d mph"%mph+(" · "+skill if skill!="" else "")
  cards.append({"id":id,"number":view.number,"name":party.participant_name(id),"rect":layout.cards[i],"place":_place(id),"field":ids.size(),"lap":mini(2,1+row.get("race",{}).get("lap_times",[]).size()),"item":str(row.get("item","")),"hops":hop_state(view.rider),"notice":notice,"color":party.COLORS[posmod(ids.find(id),party.COLORS.size())]})
 var map_view: Dictionary=local[0].duplicate();map_view.map=layout.map
 var map_data:=snapshot(map_view)
 for racer: Dictionary in map_data.racers:
  racer.own=str(racer.id) in local_ids
  if racer.own:racer.number=local_numbers[str(racer.id)]
 # Supplies recharge per rider. Show a diamond while at least one local seat
 # can collect it, rather than borrowing only P1's cooldown for the whole couch.
 map_data.items=[]
 if party.state.config.get("items",true) and not map_data.get("route",{}).is_empty():
  var game: RefCounted=party._game_module()
  for index in game.supplies.size():
   if local_ids.any(func(id):return float(party.state.roster[id].get("race",{}).get("pickup_ready",{}).get(str(index),0))<=float(party._clock)):
    map_data.items.append(map_point(game.supply_position(index),map_data.route.bounds,map_data.route.inset))
 var remaining:=maxi(0,ceili(float(party.state.get("remaining",0))))
 return {"layout":layout,"cards":cards,"map":map_data,"clock":"%d:%02d"%[remaining/60,remaining%60],"grace":float(party.state.get("racing",{}).get("finished_at",-1))>=0,"title":str(party.state.get("racing",{}).get("name","Greenville Cup"))}

static func map_rect(area: Rect2,touch:=false) -> Rect2:
 var width:=clampf(area.size.x*.27,94,194)
 var height:=clampf(area.size.y*.29,66,144)
 return Rect2(Vector2(area.end.x-width-10,area.position.y+48) if touch else area.end-Vector2(width+10,height+10),Vector2(width,height))

static func map_point(at: Vector3,bounds: Rect2,area: Rect2) -> Vector2:
 var scale_value:=minf(area.size.x/maxf(1,bounds.size.x),area.size.y/maxf(1,bounds.size.y))
 return (area.get_center()+(Vector2(at.x,at.z)-bounds.get_center())*scale_value).clamp(area.position,area.end)

func _route(area: Rect2) -> Dictionary:
 var key:=str(area)
 if _route_cache.has(key):return _route_cache[key]
 var center: Array=party.state.get("racing",{}).get("track",{}).get("center",party.state.get("racing",{}).get("gates",[]))
 if center.size()<3:return {}
 var bounds:=Rect2(Vector2(center[0].x,center[0].z),Vector2.ONE)
 for at: Vector3 in center:bounds=bounds.expand(Vector2(at.x,at.z))
 var inset:=Rect2(area.position+Vector2(12,20),area.size-Vector2(24,30))
 var path:=PackedVector2Array()
 for at: Vector3 in center:path.append(map_point(at,bounds,inset))
 path.append(path[0])
 var data: Dictionary={"path":path,"bounds":bounds,"inset":inset,"center":center}
 _route_cache[key]=data
 return data

# Useful to renderer-independent checks as well as to the canvas renderer.
func snapshot(view: Dictionary) -> Dictionary:
 var touch: bool=PROMPTS.device()=="touch" and party.main.local_riders().size()==1
 var rect: Rect2=view.get("map",map_rect(view.area,touch))
 var route:=_route(rect)
 var racers: Array=[]
 if route.is_empty():return {"racers":racers,"items":[],"map":rect}
 var actors: Dictionary=party._riders()
 var ids: Array=party.state.roster.keys()
 for id: String in ids:
  var rider: Node3D=actors.get(id)
  if not is_instance_valid(rider) or not rider.global_position.is_finite():continue
  racers.append({"id":id,"point":map_point(rider.global_position,route.bounds,route.inset),"color":party.COLORS[posmod(ids.find(id),party.COLORS.size())],"own":id==view.id,"number":ids.find(id)+1,"yaw":rider.rotation.y,"finished":float(party.state.roster[id].get("finish",-1))>=0})
 var items: Array=[]
 var module=party._game_module()
 if party.state.config.get("items",true) and module:
  var row: Dictionary=party.state.roster.get(view.id,{})
  for i in module.supplies.size():
   if float(row.get("race",{}).get("pickup_ready",{}).get(str(i),0))>float(party._clock):continue
   var at: Vector3=module.supply_position(i)
   items.append(map_point(at,route.bounds,route.inset))
 return {"racers":racers,"items":items,"map":rect,"route":route}

func _card(area: Rect2,color:=INK,edge:=Color("4f7470"),radius:=10):
 var key:=str(color)+str(edge)+str(radius)
 if not _styles.has(key):
  var style:=StyleBoxFlat.new();style.bg_color=Color(color,.94);style.border_color=Color(edge,.7)
  style.set_border_width_all(1);style.set_corner_radius_all(radius);_styles[key]=style
 draw_style_box(_styles[key],area)

func _text(at: Vector2,value: String,pixels: int,color:=PAPER,width:=-1.0):
 draw_string(ThemeDB.fallback_font,at,value,HORIZONTAL_ALIGNMENT_LEFT,width,pixels,color)

func _center(at: Vector2,value: String,pixels: int,color:=PAPER):
 var width:=ThemeDB.fallback_font.get_string_size(value,HORIZONTAL_ALIGNMENT_LEFT,-1,pixels).x
 _text(at-Vector2(width*.5,0),value,pixels,color)

func _right(at: Vector2,value: String,pixels: int,color:=PAPER):
 var width:=ThemeDB.fallback_font.get_string_size(value,HORIZONTAL_ALIGNMENT_LEFT,-1,pixels).x
 _text(at-Vector2(width,0),value,pixels,color)

func _icon(at: Vector2,kind: String,radius: float,color: Color):
 match kind:
  "tailwind":
   for i in 3:
    var x:=at.x-radius*.65+i*radius*.62
    draw_polyline(PackedVector2Array([Vector2(x-radius*.28,at.y-radius*.7),Vector2(x+radius*.28,at.y),Vector2(x-radius*.28,at.y+radius*.7)]),color,maxf(1.5,radius*.18),true)
  "bubble":
   draw_circle(at,radius*.82,Color(color,.16));draw_arc(at,radius*.82,0,TAU,32,color,maxf(1.5,radius*.13),true)
   draw_arc(at,radius*.57,PI*1.13,PI*1.6,12,PAPER,maxf(1,radius*.12),true)
  "confetti":
   var bell:=PackedVector2Array([at+Vector2(-radius*.9,radius*.5),at+Vector2(-radius*.65,0),at+Vector2(-radius*.55,-radius*.5),at+Vector2(-radius*.25,-radius*.8),at+Vector2(radius*.25,-radius*.8),at+Vector2(radius*.55,-radius*.5),at+Vector2(radius*.65,0),at+Vector2(radius*.9,radius*.5)])
   draw_colored_polygon(bell,color)
   draw_line(at+Vector2(-radius,radius*.57),at+Vector2(radius,radius*.57),PAPER,maxf(1.3,radius*.12),true)
   draw_circle(at+Vector2(0,radius*.85),radius*.18,color)
   draw_arc(at+Vector2(0,-radius*.92),radius*.2,PI,TAU,10,color,maxf(1.2,radius*.1),true)
  "snack":
   var bread:=PackedVector2Array([at+Vector2(-radius*.85,-radius*.6),at+Vector2(radius*.85,-radius*.6),at+Vector2(radius*.65,radius*.65),at+Vector2(-radius*.65,radius*.65)])
   draw_colored_polygon(bread,color);draw_line(at+Vector2(-radius*.7,0),at+Vector2(radius*.7,0),MINT,maxf(2,radius*.25),true)
  "jetpack":
   for side in [-1,1]:
    draw_style_box(_jet_icon_box(color),Rect2(at+Vector2(side*radius*.45-radius*.23,-radius*.75),Vector2(radius*.46,radius*1.2)))
    draw_colored_polygon(PackedVector2Array([at+Vector2(side*radius*.45-radius*.20,radius*.5),at+Vector2(side*radius*.45+radius*.20,radius*.5),at+Vector2(side*radius*.45,radius*1.1)]),Color("ff9e4b"))
   draw_line(at-Vector2(radius*.35,0),at+Vector2(radius*.35,0),PAPER,maxf(1.5,radius*.15),true)
  "pickup":
   var box:=PackedVector2Array([at+Vector2(0,-radius),at+Vector2(radius,0),at+Vector2(0,radius),at+Vector2(-radius,0)])
   draw_colored_polygon(box,color);_center(at+Vector2(0,radius*.5),"?",maxi(8,roundi(radius*1.5)),INK)
  _:
   draw_arc(at,radius*.68,0,TAU,20,Color(color,.45),1,true)
   draw_line(at-Vector2(radius*.22,0),at+Vector2(radius*.22,0),Color(color,.45),1.5,true)

func _jet_icon_box(color: Color) -> StyleBoxFlat:
 var key:="jet_"+str(color)
 if not _styles.has(key):
  var style:=StyleBoxFlat.new();style.bg_color=color;style.set_corner_radius_all(3);_styles[key]=style
 return _styles[key]

func _place(id: String) -> int:
 return clampi(int(party.state.roster.get(id,{}).get("race",{}).get("place",1)),1,maxi(1,party.state.roster.size()))

func _draw():
 if not _active():return
 if is_instance_valid(party.get("_replay")) and party._replay.active():return
 if party.state.get("phase","")=="results":_recap();return
 if party.state.get("phase","") not in ["countdown","playing"]:return
 var local:=views()
 if shared_view(local):_shared(shared_model(local));return
 for view: Dictionary in local:_view(view)

func _shared(model: Dictionary):
 var layout: Dictionary=model.layout
 _text(layout.title.position+Vector2(0,20),_fit(str(model.title).to_upper(),16,layout.title.size.x),16,PAPER)
 _card(layout.timer,INK,GOLD if model.grace else Color("4f7470"))
 _center(layout.timer.get_center()+Vector2(0,5),("FINISH " if model.grace else "TIME ")+str(model.clock),14,GOLD if model.grace else PAPER)
 for card: Dictionary in model.cards:
  var rect: Rect2=card.rect;var at:=rect.position
  _card(rect,INK,card.color,9)
  _text(at+Vector2(9,19),_fit("P%d · %s"%[card.number,card.name],14,rect.size.x-75),14,card.color)
  _right(Vector2(rect.end.x-9,at.y+21),"%d/%d"%[card.place,card.field],22,GOLD)
  _text(at+Vector2(10,39),"LAP %d/2"%card.lap,13)
  var hops: Dictionary=card.hops;var hop_at:=Vector2(rect.end.x-44,at.y+34)
  _right(hop_at-Vector2(6,-4),str(_prompts.get("jump",""))+" HOPS",11,MINT)
  for index in int(hops.maximum):
   var p:=hop_at+Vector2(index*11,0)
   draw_circle(p,3.5,MINT if index<int(hops.remaining) else Color("3c5653"));draw_arc(p,3.5,0,TAU,12,Color("a7d3c5"),1,true)
  _icon(at+Vector2(18,56),card.item,8,Color("92d7ff") if card.item=="bubble" else GOLD if card.item!="" else Color("99aea4"))
  var item_text:=str(_prompts.get("gear",""))+" · "+str(ITEM_NAMES.get(card.item,card.item)) if card.item!="" else "ITEM · EMPTY"
  _text(at+Vector2(32,61),_fit(item_text,13,rect.size.x-42),13,GOLD if card.item!="" else Color("99aea4"))
  var notice: Dictionary=card.notice
  if notice.urgent:draw_rect(Rect2(at+Vector2(1,69),Vector2(rect.size.x-2,22)),Color(notice.color,.12))
  _text(at+Vector2(10,84),_fit(str(notice.text),13,rect.size.x-20),13,notice.color)
 _map(model.map,false)
 var center: Vector2=layout.center
 if party.state.phase=="countdown":
  _center(center,str(ceili(float(party.state.get("countdown",0)))),54,GOLD)
  _center(center+Vector2(0,25),"TWO LAPS · "+("RACE %d/3"%int(party.state.get("stage_number",1)) if party.state.config.get("format","")=="racing" else "PRACTICE"),14,PAPER)
 elif float(party.state.get("elapsed",10))<1.2:_center(center,"GO!",54,MINT)

func _map(data: Dictionary,compact: bool):
 var rect: Rect2=data.map
 _card(rect,INK,Color("608b82"));_text(rect.position+Vector2(8,13),"COURSE",9,MINT)
 if data.get("route",{}).is_empty():return
 var route: Dictionary=data.route
 draw_polyline(route.path,Color("64817c"),6 if compact else 8,true)
 draw_polyline(route.path,Color("baccc0"),2 if compact else 3,true)
 var start: Vector2=route.path[0];draw_line(start-Vector2(4,3),start+Vector2(4,3),PAPER,2,true)
 for pickup: Vector2 in data.items:_icon(pickup,"pickup",3.5,GOLD)
 for own: bool in [false,true]:
  for racer: Dictionary in data.racers:
   if bool(racer.own)!=own:continue
   var p: Vector2=racer.point
   draw_circle(p,7.5 if own else 4.5,INK);draw_circle(p,6 if own else 3.3,racer.color)
   _center(p+Vector2(0,3 if own else 2.5),str(racer.number),9 if own else 7,INK)
   if own:
    var direction:=Vector2(-sin(float(racer.yaw)),-cos(float(racer.yaw)));var side:=direction.orthogonal()
    draw_colored_polygon(PackedVector2Array([p+direction*9,p+direction*4+side*3,p+direction*4-side*3]),PAPER)

func _view(view: Dictionary):
 var area: Rect2=view.area
 if area.size.x<100 or area.size.y<80:return
 var compact:=area.size.x<600 or area.size.y<340
 var row: Dictionary=party.state.roster[view.id]
 var ages: Dictionary=_ages.get(view.id,{})
 var data:=snapshot(view)
 var rect: Rect2=data.map
 var color: Color=party.COLORS[posmod(party.state.roster.keys().find(view.id),party.COLORS.size())]
 var lap:=mini(2,1+row.get("race",{}).get("lap_times",[]).size())
 var place:=_place(view.id)
 var top:=area.position+Vector2(10,10)
 _card(Rect2(top,Vector2(122 if compact else 154,44 if compact else 54)),INK,color)
 _text(top+Vector2(9,29 if compact else 36),str(place),27 if compact else 36,GOLD)
 _text(top+Vector2(30 if compact else 39,23 if compact else 28),"/ %d"%party.state.roster.size(),12 if compact else 15)
 _text(top+Vector2(64 if compact else 79,19 if compact else 23),"P%d"%view.number,10 if compact else 12,color)
 _text(top+Vector2(64 if compact else 79,34 if compact else 43),"LAP %d/2"%lap,11 if compact else 14)
 if not compact:
  var section_name:=preload("res://party/racing_routes.gd").section(str(party.state.get("course","unity")),maxf(0,float(row.get("race",{}).get("cursor",0)))/maxf(1,float(party.state.get("racing",{}).get("length",1))))
  var upcoming: Dictionary=party._game_module().landmark_ahead(float(row.get("race",{}).get("cursor",0)))
  _text(top+Vector2(0,73),str(upcoming.name) if not upcoming.is_empty() else section_name,16)
 var remaining:=maxi(0,ceili(float(party.state.get("remaining",0))))
 var time_text:="%d:%02d"%[remaining/60,remaining%60]
 var grace: bool=float(party.state.get("racing",{}).get("finished_at",-1))>=0 and float(row.get("finish",-1))<0
 if grace:
  _card(Rect2(Vector2(area.end.x-118,top.y),Vector2(108,42)),INK,GOLD)
  _text(Vector2(area.end.x-111,top.y+12),"FINISH WINDOW",9,GOLD)
 else:_card(Rect2(Vector2(area.end.x-70,top.y),Vector2(60,28)))
 _text(Vector2(area.end.x-62,top.y+(33 if grace else 20)),time_text,16)
 _card(rect,INK,Color("608b82"))
 _text(rect.position+Vector2(8,13),"COURSE",9,MINT)
 if not data.get("route",{}).is_empty():
  var route: Dictionary=data.route
  draw_polyline(route.path,Color("64817c"),6 if compact else 8,true)
  draw_polyline(route.path,Color("baccc0"),2 if compact else 3,true)
  # The start stripe and pickup diamonds are fixed landmarks on the map.
  var start: Vector2=route.path[0]
  draw_line(start-Vector2(4,3),start+Vector2(4,3),PAPER,2,true)
  for pickup: Vector2 in data.items:_icon(pickup,"pickup",3.5,GOLD)
  for own: bool in [false,true]:
   for racer: Dictionary in data.racers:
    if bool(racer.own)!=own:continue
    var p: Vector2=racer.point
    draw_circle(p,6 if own else 4.5,INK)
    draw_circle(p,4.5 if own else 3.3,racer.color)
    if own:
     var direction:=Vector2(-sin(float(racer.yaw)),-cos(float(racer.yaw)))
     var side:=direction.orthogonal()
     draw_colored_polygon(PackedVector2Array([p+direction*9,p+direction*4+side*3,p+direction*4-side*3]),PAPER)
    else:_center(p+Vector2(0,2.5),str(racer.number),7,INK)
 var item: String=str(row.get("item",""))
 var size_value:=42.0 if compact else 58.0
 var slot:=Rect2(Vector2(rect.position.x-size_value-7,rect.end.y-size_value),Vector2.ONE*size_value)
 var pulse:=1.0+sin(minf(1,float(ages.get("item",10))/.45)*PI)*.16 if not _calm and float(ages.get("item",10))<.45 else 1.0
 _card(slot,INK,GOLD if item!="" else Color("4f7470"))
 _icon(slot.get_center()-Vector2(0,4),item,size_value*.25*pulse,{"tailwind":MINT,"bubble":Color("92d7ff"),"confetti":Color("f29cb3")}.get(item,PAPER))
 _center(Vector2(slot.get_center().x,slot.end.y-4),str(_prompts.get("gear","")) if item!="" else "ITEM",9 if compact else 11,GOLD if item!="" else Color("99aea4"))
 if item!="" and not compact:_right(Vector2(slot.end.x,slot.position.y-7),ITEM_NAMES.get(item,item),10,GOLD)
 if not _calm and float(ages.get("use",10))<.5:draw_arc(slot.get_center(),size_value*(.4+float(ages.use)),0,TAU,32,Color(MINT,1-float(ages.use)*2),2,true)
 var footer:=area.position+Vector2(0,205) if PROMPTS.device()=="touch" and party.main.local_riders().size()==1 else Vector2(area.position.x,area.end.y)
 var recovery:=maxf(0,float(row.get("race",{}).get("recovery_until",0))-float(party.state.get("elapsed",0)))
 var stack_height:=80.0 if float(row.get("shield",0))>0 or recovery>0 else 62.0
 _card(Rect2(footer+Vector2(7,-stack_height-5),Vector2(112 if compact else 172,stack_height)),INK,Color("41645b"),8)
 var speed:=roundi(absf(float(view.rider.speed))*2.236936)
 _text(footer+Vector2(12,-12),"%d mph"%speed,12 if compact else 17,PAPER)
 var guided:=RACE_ITEMS.active(row,float(party.state.get("elapsed",0)))
 if float(row.get("boost",0))>0:
  # Reduced motion keeps state feedback and suppresses only animated streaks.
  if not _calm:
   for i in 3:
    var y:=area.position.y+area.size.y*(.45+i*.13)
    draw_line(Vector2(area.position.x+4,y+12),Vector2(area.position.x+13,y-12),Color(MINT,.5),2,true)
    draw_line(Vector2(area.end.x-4,y+12),Vector2(area.end.x-13,y-12),Color(MINT,.5),2,true)
  _text(footer+Vector2(12,-32),"JETPACK" if guided else "TAILWIND",10,GOLD if guided else MINT)
  var boost_remaining:=float(row.race.jetpack_until)-float(party.state.elapsed) if guided else float(row.boost)
  draw_line(footer+Vector2(78,-35),footer+Vector2(78+25*clampf(boost_remaining/(RACE_ITEMS.JET_SECONDS if guided else 1.8),0,1),-35),GOLD if guided else MINT,3,true)
 else:
  var skill: Dictionary=row.get("race",{}).get("skill",{})
  var label:=str(skill.get("label",""))
  if label!="":
   var charge:=float(skill.get("draft" if label=="DRAFT" else "corner",0))
   _text(footer+Vector2(12,-32),label,10,GOLD)
   draw_line(footer+Vector2(60,-35),footer+Vector2(60+40*clampf(charge,0,1),-35),GOLD,3,true)

 var hops:=hop_state(view.rider)
 var maximum: int=hops.maximum
 var left: int=hops.remaining
 var hop_at:=footer+Vector2(12,-47)
 for i in maximum:
  var p:=hop_at+Vector2(i*12,0)
  draw_circle(p,3.5,MINT if i<left else Color("3c5653"))
  draw_arc(p,3.5,0,TAU,12,Color("a7d3c5"),1,true)
 _text(hop_at+Vector2(maximum*12+3,4),str(_prompts.get("jump","")) if compact else "AIR HOPS · "+str(_prompts.get("jump","")),9 if compact else 11,MINT)
 # Active protection is independent of a simultaneous speed burst.
 if float(row.get("shield",0))>0 or recovery>0:
  var shield_at:=footer+Vector2(12,-65)
  _icon(shield_at+Vector2(4,-3),"bubble",5,Color("92d7ff"))
  draw_line(shield_at+Vector2(15,0),shield_at+Vector2(15+30*clampf(float(row.shield)/3 if float(row.get("shield",0))>0 else recovery/2,0,1),0),Color("92d7ff"),3,true)
  _text(shield_at+Vector2(52,4),"GUARD" if float(row.get("shield",0))>0 else "RECOVERY",9,Color("92d7ff"))
 if party.state.phase=="countdown":
  var tick:=ceili(float(party.state.get("countdown",0)))
  var pop:=1.0-fposmod(float(party.state.countdown),1)
  _center(area.get_center()+Vector2(0,14),str(tick),roundi((46 if compact else 76)*(1.0+(.15*sin(pop*PI) if not _calm else 0.0))),GOLD)
  var series: bool=party.state.config.get("format","")=="racing"
  _center(area.get_center()+Vector2(0,42 if compact else 62),"TWO LAPS · "+("RACE %d/3"%int(party.state.get("stage_number",1)) if series else "PRACTICE"),11 if compact else 16)
  var vehicle: Dictionary=preload("res://party/vehicle_rules.gd").race_profile(str(row.get("tuning",{}).get("vehicle","bike")))
  _center(area.get_center()+Vector2(0,62 if compact else 88),str(vehicle.name).to_upper()+" · %d AIR HOPS"%maximum,10 if compact else 13,MINT)
 elif float(row.get("finish",-1))>=0:
  _banner(area,"FINISH · %s PLACE"%_ordinal(place),GOLD,compact)
  _center(Vector2(area.get_center().x,area.position.y+(116 if compact else 154)),"Waiting for racers",10 if compact else 14,Color("b8d4c9"))
 elif guided:_banner(area,"JETPACK · GUIDING %.1fs"%maxf(0,float(row.race.jetpack_until)-float(party.state.elapsed)),GOLD,compact)
 elif not party._game_module().incoming(str(view.id)).is_empty():
  _banner(area,"POPPER · HOP OR GUARD",Color("f2b47f"),compact)
 elif float(party.state.get("elapsed",10))<1.2:
  _center(area.get_center()+Vector2(0,10),"GO!",46 if compact else 76,MINT)
 elif float(row.get("race",{}).get("feedback",{}).get("until",-1))>float(party.state.get("elapsed",0)):
  var feedback: String=str(row.race.feedback.get("kind",""))
  _banner(area,{"hit":"POPPER HIT!","tagged":"TAGGED · BRIEF SLOW","block":"BUBBLE BLOCK!","blocked":"RIVAL BLOCKED","draft":"SLIPSTREAM BOOST","carve":"CLEAN CORNER!","landing":"SMOOTH LANDING!","snack":"SNACK · SLOW CLEARED","jetpack_wait":"JETPACK · LAND TO USE","jetpack_burst":"JETPACK · SHORT BURST"}.get(feedback,""),Color("92d7ff") if feedback in ["block","blocked"] else GOLD,compact)
 elif grace and _finish_window_age<2.2:_banner(area,"FINISH BEFORE 0:00",GOLD,compact)
 elif float(row.get("race",{}).get("wrongway",0))>.7:_banner(area,"WRONG WAY",Color("f2b47f"),compact)
 elif float(row.get("race",{}).get("offtrack",0))>1:_banner(area,str(_prompts.get("use",""))+" · RETURN",GOLD,compact)
 elif float(ages.get("lap",10))<2.2:_banner(area,"FINAL LAP",GOLD,compact)

func _banner(area: Rect2,value: String,color: Color,compact: bool):
 var size_value:=13 if compact else 21
 var width:=ThemeDB.fallback_font.get_string_size(value,HORIZONTAL_ALIGNMENT_LEFT,-1,size_value).x+30
 var rect:=Rect2(Vector2(area.get_center().x-width*.5,area.position.y+(64 if compact else 100)),Vector2(width,30 if compact else 40))
 _card(rect,INK,color);_center(rect.position+Vector2(rect.size.x*.5,21 if compact else 28),value,size_value,color)

func _ordinal(place: int) -> String:
 return str(place)+("ST" if place==1 else "ND" if place==2 else "RD" if place==3 else "TH")

func recap_model() -> Dictionary:
 var series: bool=party.state.config.get("format","")=="racing"
 var complete: bool=series and party.state.get("cup_complete",false)
 var ranking: Array=party._result_ranking()
 var events: Array=party.state.get("race_series",{}).get("events",[])
 var earned: Dictionary=events.back().get("points",{}) if not events.is_empty() else {}
 var columns: Array=[[.50,"R1"],[.61,"R2"],[.72,"R3"],[.86,"TOTAL"]] if complete else [[.50,"TIME"],[.70,"EARNED"],[.86,"TOTAL"]] if series else [[.75,"TIME"]]
 var rows: Array=[]
 for i in ranking.size():
  var id: String=ranking[i];var row: Dictionary=party.state.roster[id]
  var values: Array=[]
  if complete:
   for race in 3:values.append(str(events[race].get("points",{}).get(id,0)) if race<events.size() else "–")
   values.append(str(party.scores.get(id,0)))
  else:
   var finish:=float(row.get("finish",-1))
   values.append("%.1fs"%finish if finish>=0 else "DNF · %d%%"%roundi(clampf(float(row.get("race",{}).get("progress",0))/maxf(1,float(party.state.racing.get("length",1))*2),0,1)*100))
   if series:values.append("+%d"%int(earned.get(id,0)));values.append(str(party.scores.get(id,0)))
  rows.append({"id":id,"place":party._result_place(i),"values":values})
 return {"series":series,"complete":complete,"ranking":ranking,"columns":columns,"rows":rows}

func _recap():
 var full:=get_viewport_rect()
 draw_rect(full,Color(0.025,.065,.062,.91))
 var dp:=minf(1.3,minf(full.size.x/960.0,full.size.y/600.0))
 var margin:=24*dp
 var left:=Rect2(Vector2(margin,margin),Vector2(full.size.x-margin*3-maxf(190*dp,full.size.x*.24),full.size.y-margin*2))
 _card(left,INK,MINT,18)
 var model:=recap_model()
 var series: bool=model.series
 var complete: bool=model.complete
 _text(left.position+Vector2(22,30)*dp,"GREENVILLE CUP · FINAL STANDINGS" if complete else "GREENVILLE CUP · RACE RECAP" if series else "PRACTICE · RACE RECAP",roundi(16*dp),MINT)
 var heading: String=party.result_headline() if complete else str(party.state.get("racing",{}).get("name","Greenville")).to_upper()
 _text(left.position+Vector2(22,64)*dp,_fit(heading,roundi(27*dp),left.size.x-44*dp),roundi(27*dp),GOLD)
 var ranking: Array=model.ranking
 var podium_height:=120*dp
 var podium:=Rect2(left.position+Vector2(22,85)*dp,Vector2(left.size.x-44*dp,podium_height))
 var order: Array=[1,0,2]
 for i in mini(3,ranking.size()):
  var rank:=int(order[i])
  if rank>=ranking.size():continue
  var id: String=ranking[rank]
  var center:=podium.position+Vector2(podium.size.x*(.18+i*.32),0)
  var age:=1.0 if _calm else clampf((_phase_age-float(rank)*.13)/.65,0,1)
  var rise:=1-pow(1-age,3)
  var height: float=(75 if rank==0 else 53 if rank==1 else 37)*dp*rise
  var width:=podium.size.x*.27
  var color: Color=party.COLORS[posmod(party.state.roster.keys().find(id),party.COLORS.size())]
  var block:=Rect2(Vector2(center.x-width*.5,podium.end.y-height),Vector2(width,height))
  draw_rect(block,Color(color,.24));draw_line(block.position,block.position+Vector2(width,0),color,3,true)
  if rise>.1:
   _center(block.position+Vector2(width*.5,25*dp),_ordinal(party._result_place(rank)),roundi(19*dp),GOLD if rank==0 else PAPER)
   var name: String=party.participant_name(id)
   while name.length()>5 and ThemeDB.fallback_font.get_string_size(name,HORIZONTAL_ALIGNMENT_LEFT,-1,roundi(13*dp)).x>width: name=name.left(-2)+"…"
   _center(block.position+Vector2(width*.5,-8*dp),name,roundi(13*dp),color)
 var y:=podium.end.y+26*dp
 _text(Vector2(left.position.x+22*dp,y),"CUP PLACE / RACER" if complete else "RACE PLACE / RACER",roundi(11*dp),MINT)
 var columns: Array=model.columns
 for column: Array in columns:_text(Vector2(left.position.x+left.size.x*column[0],y),column[1],roundi(11*dp),MINT)
 y+=12*dp
 var row_height:=minf(40*dp,(left.end.y-y-105*dp)/maxi(1,ranking.size()))
 for i in ranking.size():
  var id: String=ranking[i]
  var row: Dictionary=party.state.roster[id]
  var t:=1.0 if _calm else clampf((_phase_age-.15-i*.06)/.35,0,1)
  var x:=left.position.x+12*dp+(1-t)*18*dp
  var rect:=Rect2(Vector2(x,y+i*row_height),Vector2(left.size.x-24*dp,row_height-3*dp))
  draw_rect(rect,Color(.25,.43,.38,.24*t))
  var color: Color=party.COLORS[posmod(party.state.roster.keys().find(id),party.COLORS.size())]
  draw_circle(rect.position+Vector2(14,rect.size.y*.5)*Vector2(dp,1),4*dp,color)
  var name: String=_fit(party.participant_name(id),roundi(14*dp),left.size.x*.43-30*dp)
  _text(rect.position+Vector2(26*dp,rect.size.y*.68),"%d  %s"%[party._result_place(i),name],roundi(14*dp))
  var values: Array=model.rows[i]["values"]
  for column in columns.size():_text(Vector2(left.position.x+left.size.x*columns[column][0],rect.position.y+rect.size.y*.68),values[column],roundi(14*dp),GOLD if column==columns.size()-1 or i==0 else PAPER)
 var best_id:="";var best:=INF
 for id: String in ranking:
  var lap:=float(party.state.roster[id].get("race",{}).get("best_lap",-1))
  if lap>0 and lap<best:best=lap;best_id=id
 var highlight:="TWO LAPS · BOOSTS, HOPS & TRAIL POPPERS"
 if best_id!="":highlight="BEST LAP HERE · "+party.participant_name(best_id)+" · %.1fs"%best
 _text(Vector2(left.position.x+22*dp,left.end.y-48*dp),highlight,roundi(11*dp),MINT)
 var route_titles: Dictionary=preload("res://party/racing_routes.gd").TITLES
 var next:=str(route_titles.get(party.state.get("scheduled_course","unity"),"Greenville"))
 var footer:="R1 TRAIL · R2 MAIN STREET · R3 BALLPARK" if complete else "12 · 9 · 7 · 5 · 3 · 1 POINTS BY PLACE" if series else "NEXT ROUND · %ds"%ceili(float(party.state.get("next_in",0)))
 _text(Vector2(left.position.x+22*dp,left.end.y-71*dp),footer,roundi(10*dp),MINT)
 _text(Vector2(left.position.x+22*dp,left.end.y-22*dp),"Restart for another Cup" if complete else "NEXT · "+next+"   ·   %ds"%ceili(float(party.state.get("next_in",0))) if series else "Jump, boost and find your racing line",roundi(12*dp),PAPER)

func _fit(value: String,pixels: int,width: float) -> String:
 var font:=ThemeDB.fallback_font
 if font.get_string_size(value,HORIZONTAL_ALIGNMENT_LEFT,-1,pixels).x<=width:return value
 while value.length()>2 and font.get_string_size(value+"…",HORIZONTAL_ALIGNMENT_LEFT,-1,pixels).x>width:value=value.left(-1)
 return value+"…"
