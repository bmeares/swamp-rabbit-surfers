extends Control
# Greenville Cup HUD. Each separate camera gets its own layout (full / tall /
# compact by its size); Shared view gets one clock, tower and map with a chip per
# local seat. Everything is derived from the replicated state snapshot plus each
# local rider's own visible properties, so guests and the host draw the same HUD.
# The canvas re-records only when a displayed value changes or an animation runs.
const FEEL=preload("res://player/feel_prefs.gd")
const PROMPTS=preload("res://ui/input_prompts.gd")
const PAINT=preload("res://party/racing_hud_paint.gd")
const MODEL=preload("res://party/racing_hud_model.gd")
const BOARD=preload("res://party/racing_results_board.gd")
const RACE_ITEMS=preload("res://party/racing_items.gd")
const INK=PAINT.INK
const PAPER=PAINT.PAPER
const MINT=PAINT.MINT
const GOLD=PAINT.GOLD
const ITEM_NAMES=RACE_ITEMS.NAMES
# Animation lengths (seconds).
const ROULETTE:=.7
const PLACE_POP:=.4
const POWER_POP:=.6
const CHIP_POWER_W:=68.0
const FINAL_LAP_BANNER:=2.4
const FINISH_SPLASH:=2.6
const GO_TIME:=1.0
const COUNTDOWN_POP:=.35
# Layout tiers: a view at least this big gets the full HUD.
const FULL_SIZE:=Vector2(880,480)
const TALL_SIZE:=Vector2(560,600)
const MIN_TEXT:=13
# Warning copy: [headline, glyph action or "", verb, colour key].
const WARN_COPY:={
 "incoming":["Popper incoming","jump","hop",&"coral"],"incoming_guarded":["Popper incoming · guarded","","",&"sky"],
 "wrongway":["Wrong way","","",&"coral"],"offtrack":["Off the road","use","reset",&"gold"],
 "hit":["Popper hit!","","",&"gold"],"tagged":["Tagged · slowed","","",&"coral"],"block":["Bubble blocked it","","",&"sky"],
 "blocked":["Rival's bubble blocked it","","",&"sky"],"ring":["Boost ring!","","",&"mint"],"sturdy":["Sturdy · kept your power","","",&"sky"],
 "landing":["Smooth landing","","",&"mint"],
 "jetpack_wait":["Land first, then launch","","",&"gold"],"jetpack_burst":["Short jetpack burst","","",&"gold"],"recovery":["Safe return","","",&"sky"],
 "rocket":["Rocket start!","","",&"mint"],"late":["Good start","","",&"mint"],"stall":["Too early · stalled","","",&"coral"],"turbo":["Turbo!","","",&"mint"]}
const URGENT:=["incoming","wrongway","offtrack","tagged"]
const TONES:={&"coral":PAINT.CORAL,&"sky":PAINT.SKY,&"gold":GOLD,&"mint":MINT}
const ALARMS:=["incoming","incoming_guarded","wrongway"]
const AGE_KEYS:=["item","lap","finish","use","place"]
const PROMPT_REFRESH:=.5
const MAP_REFRESH:=.25
var party: Node
var model: RefCounted
var minimap: Control
var _round:=-1
var _phase:=""
var _phase_age:=0.0
var _ages: Dictionary={}
var _previous: Dictionary={}
var _calm:=false
var _finish_window_age:=20.0
var _finish_window:=false
var _prompt_key: Array=[]
var _prompts: Dictionary={}
var _pad:=false
var _names: Dictionary={}
var _names_age:=10.0
var _strings: Dictionary={}
var _signature:=PackedInt64Array()
var _last_signature:=PackedInt64Array()
var _map_key:=""
var _prompt_wait:=0.0
var _map_wait:=0.0
var _frame_views: Array=[]
var _frame_ids: Array=[]
var _frame_models: Array=[]
var _frame_shared:=false
var _frame_stamp:=-1
var _layouts: Dictionary={}
var _shared_cache: Dictionary={}
var live: Control
var _power_prev: Dictionary={}
var _power_ages: Dictionary={}
var _rocket:=-1.0
var draw_count:=0
var recap_count:=0
var draw_usec:=0

func _ready():
 mouse_filter=Control.MOUSE_FILTER_IGNORE
 set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
 model=MODEL.new(party)
 minimap=load("res://party/racing_minimap.gd").new();minimap.name="RaceMinimaps";minimap.dashboard=self;add_child(minimap)
 live=load("res://party/racing_hud_live.gd").new();live.name="RaceLive";live.dashboard=self;add_child(live)

func _active() -> bool:
 return is_instance_valid(party) and party.main!=null and party.state.get("kind","")=="greenville_race"

func _process(dt: float):
 if not _active():
  if visible:hide()
  return
 show()
 if model==null:model=MODEL.new(party)
 _calm=FEEL.reduce_motion()
 _prompt_wait-=dt
 if _prompt_wait<=0:_prompt_wait=PROMPT_REFRESH;_refresh_prompts()
 var state: Dictionary=party.state
 if _round!=int(state.get("round",-1)):
  _round=int(state.round);_ages.clear();_previous.clear();_names.clear();_phase="";_finish_window=false
  if is_instance_valid(minimap):minimap.reset()
 if _phase!=str(state.phase):_phase=str(state.phase);_phase_age=0
 _phase_age+=dt
 var grace: bool=float(state.get("racing",{}).get("finished_at",-1))>=0
 if grace and not _finish_window:_finish_window_age=0
 _finish_window=grace;_finish_window_age+=dt
 _names_age+=dt
 if _names_age>1.0:_names_age=0;_names.clear()
 _begin_frame()
 _track_ages(dt)
 _map_wait-=dt
 if _map_wait<=0:_map_wait=MAP_REFRESH;_update_maps()
 if _needs_redraw():queue_redraw()
 if is_instance_valid(live):live.observe()

# One pass per frame: local views, their models and layouts are shared by the
# main canvas, the live layer and the minimap instead of being rebuilt by each.
func _begin_frame():
 _frame_stamp=Engine.get_process_frames()
 model.begin_frame()
 _refresh_views();_frame_ids.clear();_frame_models.clear()
 for view: Dictionary in _frame_views:
  _frame_ids.append(view.id);_frame_models.append(model.view(view.id,view.rider))
 _frame_shared=shared_view(_frame_views)
 _track_power()

# Power stacks are the rider's own replicated property: a rise ticks the new
# pip up, a fall (knocked loose) flashes the lost pip out.
func _track_power():
 for i in _frame_ids.size():
  var id: String=_frame_ids[i];var power: Dictionary=_frame_models[i].power
  var before: Dictionary=_power_prev.get(id,{});var ages: Dictionary=_power_ages.get(id,{})
  if ages.is_empty():_power_ages[id]=ages
  for kind: String in MODEL.POWER_KINDS:
   var now:=int(power.get(kind,0));var was:=int(before.get(kind,now))
   if now!=was:ages[kind]=0.0;ages[kind+"_delta"]=now-was
  _power_prev[id]=power.duplicate()

func layout_for(area: Rect2) -> Dictionary:
 if not _layouts.has(area):
  if _layouts.size()>24:_layouts.clear()
  _layouts[area]=view_layout(area)
 return _layouts[area]

func _refresh_prompts():
 var bindings: Array=party._hud_bindings_key([["jump",""],["gear",""],["use",""],["sprint",""],["move_forward",""]])
 if bindings==_prompt_key:return
 _prompt_key=bindings;_pad=PROMPTS.device()=="pad"
 for action: String in ["jump","gear","use","sprint"]:_prompts[action]=PROMPTS.key(action)
 _prompts.move_forward="RT" if _pad else "W"

# Per-rider change detection for one-shot animations (item roulette, place
# pop, final lap, finish). Local seats also get the final-lap sound cue.
func _track_ages(dt: float):
 var laps: int=model.laps()
 for id: String in party.state.roster:
  var row: Dictionary=party.state.roster[id];var race: Dictionary=row.get("race",{})
  var item:=str(row.get("item",""));var done: int=race.get("lap_times",[]).size();var finish:=float(row.get("finish",-1));var place:=_place(id)
  var ages: Dictionary=_ages.get(id,{})
  if ages.is_empty():ages={"item":10.0,"lap":10.0,"finish":10.0,"use":10.0,"place":10.0,"gain":0};_ages[id]=ages
  var before: Dictionary=_previous.get(id,{})
  if before.is_empty():before={"item":item,"laps":done,"finish":finish,"place":place};_previous[id]=before
  for key: String in AGE_KEYS:ages[key]=minf(20,float(ages[key])+dt)
  if item!=before.item and item!="":ages.item=0.0
  if item=="" and before.item!="":ages.use=0.0
  if done>int(before.laps) and done==laps-1 and finish<0:
   ages.lap=0.0
   if id in _frame_ids:_cue("party_final_lap")
  if finish>=0 and float(before.finish)<0:ages.finish=0.0
  if place!=int(before.place):ages.place=0.0;ages.gain=signi(int(before.place)-place)
  before.item=item;before.laps=done;before.finish=finish;before.place=place
 for ages: Dictionary in _power_ages.values():
  for kind: String in MODEL.POWER_KINDS:ages[kind]=minf(20,float(ages.get(kind,10.0))+dt)

func _cue(cue: String):
 var audio: Node=get_node_or_null("/root/Audio")
 if audio and cue in audio.get("EVENTS"):audio.play_event(cue,null,0.0,1.0,90)

func _local_ids() -> Array:
 if not _frame_ids.is_empty() or not _active():return _frame_ids
 var ids: Array=[]
 for rider in party.main.local_riders():
  var id: String=party._id(rider)
  if party.state.roster.has(id):ids.append(id)
 return ids

func _animating() -> bool:
 var phase:=str(party.state.get("phase",""))
 if phase=="countdown" or phase=="results" and _phase_age<1.6:return true
 if phase=="playing" and float(party.state.get("elapsed",10))<GO_TIME+.1:return true
 for i in _frame_ids.size():
  var ages: Dictionary=_ages.get(_frame_ids[i],{})
  if float(ages.get("item",10))<ROULETTE+.3 or float(ages.get("place",10))<PLACE_POP or float(ages.get("lap",10))<FINAL_LAP_BANNER or float(ages.get("finish",10))<FINISH_SPLASH+.4 or float(ages.get("use",10))<.5:return true
  if str(_frame_models[i].warning) in ALARMS:return true
  var power_ages: Dictionary=_power_ages.get(_frame_ids[i],{})
  for kind: String in MODEL.POWER_KINDS:
   if float(power_ages.get(kind,10))<POWER_POP:return true
 return false

# Bounded integer signature of everything on the main canvas; it re-records
# only when that changes or a timed animation runs. Speed, sprint and clocks are
# on the live layer, so they never force this larger redraw.
func _needs_redraw() -> bool:
 if _animating():return true
 _signature.resize(0)
 var state: Dictionary=party.state;var size_value:=get_viewport_rect().size
 _signature.append(hash(state.get("phase","")));_signature.append(int(_frame_shared));_signature.append(int(size_value.x)*10000+int(size_value.y));_signature.append(_prompt_key.hash())
 _signature.append(int(_finish_window and _finish_window_age<2.2))
 for i in _frame_views.size():
  var view: Dictionary=_frame_views[i];var m: Dictionary=_frame_models[i]
  _signature.append(m.place*1000+m.lap*10+int(m.finished));_signature.append(hash(m.item));_signature.append(hash(m.warning));_signature.append(m.power.hash())
  _signature.append(int(view.area.position.x)*100000+int(view.area.size.x));_signature.append(int(view.area.position.y)*100000+int(view.area.size.y))
 # Standings tower: order and half-second gaps.
 for id: String in model.standings(_frame_ids,3):_signature.append(hash(id));_signature.append(floori(model.gap(id)*2))
 # Finish board rows cover every rider: finished count and summed laps.
 var finished:=0;var laps:=0
 for row: Dictionary in state.roster.values():
  finished+=int(float(row.get("finish",-1))>=0);laps+=row.get("race",{}).get("lap_times",[]).size()
 _signature.append(finished*10000+laps)
 # Results: the recap must paint once a moment replay ends, and its
 # "Next ... in Ns" footer must tick even when nothing animates.
 _signature.append(int(_replay_active()))
 if str(state.get("phase",""))=="results":_signature.append(ceili(float(state.get("next_in",0))));_signature.append(state.get("ranking",[]).hash())
 if _signature==_last_signature:return false
 _last_signature=_signature.duplicate()
 return true

func _replay_active() -> bool:
 return is_instance_valid(party.get("_replay")) and party._replay.active()

func views() -> Array:
 var result: Array=[]
 _fill_views(result)
 return result

# The per-frame copy reuses its view dictionaries in place (no allocation once
# the seat count is stable); views() returns fresh ones for other callers.
func _refresh_views():_fill_views(_frame_views)

func _fill_views(out: Array):
 var count:=0
 if _active():
  var local: Array=party.main.local_riders();var coop: Node=party.main.get("coop")
  var split: bool=coop!=null and not coop.effective_shared();var full:=Rect2(Vector2.ZERO,get_viewport_rect().size)
  for i in local.size():
   var rider: Node3D=local[i];var id: String=party._id(rider)
   if not party.state.roster.has(id):continue
   var area:=full
   if split:
    if i==0 and not coop._p1.is_empty():area=coop._p1.box.get_global_rect()
    else:
     for member: Dictionary in coop.members:
      if member.rider==rider and member.has("view"):area=member.view.box.get_global_rect()
   if count>=out.size():out.append({"hops":{}})
   var view: Dictionary=out[count];count+=1
   view.id=id;view.rider=rider;view.area=area;view.number=i+1
   var maximum:=clampi(int(rider.air_hops_max),0,3)
   view.hops.maximum=maximum;view.hops.remaining=clampi(maximum-int(rider.air_hops_used),0,maximum)
 out.resize(count)

static func hop_state(rider: Node) -> Dictionary:
 var maximum:=clampi(int(rider.air_hops_max),0,3)
 return {"maximum":maximum,"remaining":clampi(maximum-int(rider.air_hops_used),0,maximum)}

func shared_view(local: Array) -> bool:
 var coop: Node=party.main.get("coop") if _active() else null
 return local.size()>1 and is_instance_valid(coop) and coop.effective_shared()

static func tier(area: Rect2) -> String:
 if area.size.x>=FULL_SIZE.x and area.size.y>=FULL_SIZE.y:return "full"
 if area.size.x>=TALL_SIZE.x and area.size.y>=TALL_SIZE.y:return "tall"
 return "compact"

# One rectangle per HUD element of a single camera view. Static so layout
# checks can prove "no overlap, nothing off-screen" for every split size.
static func view_layout(area: Rect2,kind:="") -> Dictionary:
 if kind=="":kind=tier(area)
 var s:=clampf(minf(area.size.x/1280.0,area.size.y/800.0),.8,1.35) if kind=="full" else clampf(minf(area.size.x/640.0,area.size.y/400.0),.72,1.0)
 var m:=roundf(clampf(minf(area.size.x,area.size.y)*.025,10,26))
 var o:=area.position;var e:=area.end
 var out: Dictionary={"kind":kind,"scale":s,"margin":m}
 var slot:=(92.0 if kind=="full" else 62.0)*s
 out.item=Rect2(o+Vector2(m,m),Vector2(slot,slot))
 var position_size:=Vector2(250 if kind=="full" else 170,118 if kind=="full" else 80)*s
 out.position=Rect2(Vector2(o.x+m,e.y-m-position_size.y),position_size)
 var gauge:=Vector2(210 if kind=="full" else 150,104 if kind=="full" else 76)*s
 out.gauge=Rect2(Vector2(area.get_center().x-gauge.x*.5,e.y-m-gauge.y),gauge)
 out.banner_y=o.y+area.size.y*(.25 if kind=="full" else .3)
 var power_size:=Vector2(3*(92 if kind=="full" else 62),30 if kind=="full" else 22)*s
 out.power=Rect2(Vector2(area.get_center().x-power_size.x*.5,out.gauge.position.y-power_size.y-4*s),power_size)
 if kind=="compact" and area.size.x<480:
  # 7–12 split views still keep the ordinal and speed gauge side by side.
  out.gauge.position.x=e.x-m-gauge.x
  out.power.position=Vector2(e.x-m-power_size.x,minf(out.gauge.position.y,out.position.position.y)-power_size.y-4*s)
 if kind!="compact":
  var tower_size:=Vector2(240 if kind=="full" else 200,30*6+8)*s
  out.tower=Rect2(Vector2(e.x-m-tower_size.x,o.y+m),tower_size)
  var map_size:=Vector2(clampf(area.size.x*.2,170,270),clampf(area.size.y*.24,130,210))*(s if kind=="full" else 1.0)
  out.map=Rect2(e-Vector2(m,m)-map_size,map_size)
  # Ensure the speed gauge never meets the map on narrower tall views.
  if out.gauge.end.x>out.map.position.x-8:
   out.gauge.position.x=maxf(out.position.end.x+8,out.map.position.x-8-gauge.x)
   out.power.position.x=out.gauge.get_center().x-out.power.size.x*.5
 if kind=="full":out.clock=Rect2(Vector2(area.get_center().x-100*s,o.y+m),Vector2(200,58)*s)
 return out

static func shared_layout(area: Rect2,count: int) -> Dictionary:
 # Each seat owns one chip along the bottom; a single clock, standings tower and
 # map belong to the shared scene and are never drawn once per local rider.
 var s:=clampf(minf(area.size.x/1280.0,area.size.y/800.0),.72,1.3)
 var m:=roundf(clampf(minf(area.size.x,area.size.y)*.02,10,24));var gap:=8.0*s
 var map_size:=Vector2(clampf(area.size.x*.18,120,260),clampf(area.size.y*.22,96,200))
 var map_area:=Rect2(area.end-map_size-Vector2.ONE*m,map_size)
 # Landscape: chips share the bottom row(s) left of the map. Portrait: chips
 # use the full width two per row and the map sits above them on the right.
 var portrait:=area.size.y>area.size.x
 var chip_room:=area.size.x-m*2 if portrait else map_area.position.x-area.position.x-m*2
 var chip:=Vector2(minf(214*s,(chip_room-gap*(1 if portrait else 2))/(2.0 if portrait else 3.0)),88*s)
 var columns:=clampi(floori((chip_room+gap)/(chip.x+gap)),1,6)
 var rows:=ceili(float(clampi(count,1,preload("res://coop/seat_limits.gd").MAX_PLAYERS))/columns)
 var cards: Array[Rect2]=[]
 for i in count:
  var row:=i/columns;var column:=i%columns
  cards.append(Rect2(Vector2(area.position.x+m+column*(chip.x+gap),area.end.y-m-(rows-row)*(chip.y+gap)+gap),chip))
 if portrait and not cards.is_empty():map_area.position.y=cards[0].position.y-gap-map_size.y
 var timer:=Rect2(area.position+Vector2(m,m),Vector2(220,62)*s)
 var tower:=Rect2(Vector2(area.end.x-m-236*s,area.position.y+m),Vector2(236,30*6+8)*s)
 var title:=Rect2(Vector2(timer.end.x+gap,area.position.y+m),Vector2(maxf(1,tower.position.x-timer.end.x-gap*2),28*s))
 return {"cards":cards,"map":map_area,"timer":timer,"title":title,"tower":tower,"scale":s,"center":Vector2(area.get_center().x,lerpf(area.position.y+m,cards[0].position.y if count>0 else area.end.y,.45))}

func _name(id: String) -> String:
 if not _names.has(id):_names[id]=party.participant_name(id)
 return _names[id]

func _color(id: String) -> Color:
 return party.COLORS[posmod(party.state.roster.keys().find(id),party.COLORS.size())]

func _place(id: String) -> int:
 return model.place(id) if model else clampi(int(party.state.roster.get(id,{}).get("race",{}).get("place",1)),1,maxi(1,party.state.roster.size()))

func _ordinal(place: int) -> String:
 return str(place)+PAINT.suffix(place)

# Cached formatted strings: key -> String, bounded by clearing when large.
func _fmt(kind: String,value: int) -> String:
 var key:=Vector2i(hash(kind),value)
 if _strings.size()>4000:_strings.clear()
 if not _strings.has(key):
  match kind:
   "clock":_strings[key]="%d:%04.1f"%[value/600,fposmod(value/10.0,60.0)]
   "gap":_strings[key]="+%.1f"%(value/10.0)
   "delta":_strings[key]=("−%.1f" if value<0 else "+%.1f")%(absi(value)/10.0)
   "lap":_strings[key]="Lap %d/%d"%[value/100,value%100]
   "seconds":_strings[key]="%d:%02d"%[value/60,value%60]
   "mph":_strings[key]=str(value)
   _:_strings[key]=str(value)
 return _strings[key]

# Map entries for the minimap child: one per view that shows a map, or one
# shared map. Rebuilt only when the views/supplies change.
func _update_maps():
 if not is_instance_valid(minimap):return
 var entries: Array=[];var phase:=str(party.state.get("phase",""))
 if phase in ["countdown","playing"] and not (is_instance_valid(party.get("_replay")) and party._replay.active()):
  var ids: Array=_frame_ids.duplicate()
  if _frame_shared:entries.append({"rect":shared_layout(get_viewport_rect(),_frame_views.size()).map,"own":ids,"emphasis":"","items":[]})
  else:
   for view: Dictionary in _frame_views:
    var layout:=layout_for(view.area)
    if layout.has("map"):entries.append({"rect":layout.map,"own":ids,"emphasis":view.id,"items":[]})
  var drops: Array=_map_drops()
  for entry: Dictionary in entries:
   entry.items=_map_items(entry)
   var data: Dictionary=minimap.route(entry.rect)
   if not data.is_empty():entry.drops=drops.map(func(drop):return {"kind":drop.kind,"point":minimap.project(drop.at,data.bounds,data.inset)})
 var key:=str(entries)
 if key!=_map_key:_map_key=key;minimap.maps=entries;minimap.queue_redraw()

# Live loose orbs: state.racing.drops = [{id, kind, at, until}].
func _map_drops() -> Array:
 var now:=float(party.state.get("elapsed",0))
 return party.state.get("racing",{}).get("drops",[]).filter(func(drop):return drop is Dictionary and drop.get("at") is Vector3 and float(drop.get("until",0))>now)

# Supply cooldowns are stamped with the host's own clock, which guests do not
# share, so a guest shows every supply rather than guessing from its clock.
func _pickup_ready(id: String,index: int) -> bool:
 if not party._authority():return true
 return float(party.state.roster.get(id,{}).get("race",{}).get("pickup_ready",{}).get(str(index),0))<=float(party._clock)

func _map_items(entry: Dictionary) -> Array:
 var out: Array=[]
 var game: RefCounted=party._game_module()
 if not party.state.config.get("items",true) or game==null or game.get("supplies")==null:return out
 var data: Dictionary=minimap.route(entry.rect)
 if data.is_empty():return out
 var watchers: Array=entry.own if str(entry.emphasis)=="" else [entry.emphasis]
 for index in game.supplies.size():
  if watchers.any(func(id):return _pickup_ready(id,index)):
   out.append(minimap.project(game.supply_position(index),data.bounds,data.inset))
 return out

# Shared (couch) seats for painting: layout and card dictionaries are built
# once per screen size / seat list and refreshed in place each frame from the
# models _begin_frame already made (no snapshot, map or string work here).
func shared_frame() -> Dictionary:
 if _frame_stamp!=Engine.get_process_frames():_begin_frame()
 var area:=get_viewport_rect()
 if _shared_cache.get("size",Vector2.ZERO)!=area.size or _shared_cache.get("ids",[])!=_frame_ids:
  var layout:=shared_layout(area,_frame_views.size());var cards: Array=[]
  for i in _frame_views.size():
   var id: String=_frame_ids[i]
   cards.append({"id":id,"number":_frame_views[i].number,"name":_name(id),"rect":layout.cards[i],"color":_color(id),"notice":{"text":"","color":MINT,"urgent":false}})
  _shared_cache={"size":area.size,"ids":_frame_ids.duplicate(),"layout":layout,"cards":cards}
 var cards: Array=_shared_cache.cards
 for i in cards.size():
  var card: Dictionary=cards[i];var m: Dictionary=_frame_models[i]
  card.model=m;card.hops=_frame_views[i].hops;card.place=m.place;card.field=m.field;card.lap=m.lap;card.laps=m.laps;card.item=m.item;card.warning=m.warning
  _fill_notice(card.notice,m)
 _shared_cache.grace=float(party.state.get("racing",{}).get("finished_at",-1))>=0
 _shared_cache.title=str(party.state.get("racing",{}).get("name","Greenville Cup"))
 return _shared_cache

# Shared seat model for checks/tools: the painted frame plus a map snapshot.
func shared_model(local: Array=[],area:=Rect2()) -> Dictionary:
 if local.is_empty():local=views()
 if not shared_view(local):return {}
 if area.size==Vector2.ZERO:area=get_viewport_rect()
 _begin_frame()
 var frame: Dictionary=shared_frame().duplicate()
 if area!=get_viewport_rect():frame.layout=shared_layout(area,local.size())
 var local_ids: Array=_frame_ids.duplicate()
 var map_data:=snapshot({"id":"","area":area,"map":frame.layout.map})
 for racer: Dictionary in map_data.racers:
  racer.own=str(racer.id) in local_ids
  if racer.own:racer.number=_frame_views[local_ids.find(racer.id)].number
 map_data.items=_map_items({"rect":frame.layout.map,"own":local_ids,"emphasis":"","items":[]}) if is_instance_valid(minimap) else []
 frame.map=map_data
 var remaining:=maxi(0,ceili(float(party.state.get("remaining",0))))
 frame.clock="%d:%02d"%[remaining/60,remaining%60]
 return frame

func _fill_notice(notice: Dictionary,m: Dictionary):
 if m.finished:notice.text="Finished "+_ordinal(m.place);notice.color=GOLD;notice.urgent=false
 elif m.warning!="":notice.text=str(WARN_COPY[m.warning][0]);notice.color=_tone(WARN_COPY[m.warning][3]);notice.urgent=m.warning in URGENT
 else:notice.text="";notice.color=MINT;notice.urgent=false

func _tone(key: StringName) -> Color:
 return TONES.get(key,PAPER)

static func map_rect(area: Rect2,_touch:=false) -> Rect2:
 var layout:=view_layout(area)
 if layout.has("map"):return layout.map
 var size_value:=Vector2(clampf(area.size.x*.27,94,170),clampf(area.size.y*.29,66,120))
 return Rect2(area.end-size_value-Vector2(10,10),size_value)

static func map_point(at: Vector3,bounds: Rect2,area: Rect2) -> Vector2:
 return load("res://party/racing_minimap.gd").project(at,bounds,area)

# Renderer-independent map snapshot (checks and Shared model).
func snapshot(view: Dictionary) -> Dictionary:
 var rect: Rect2=view.get("map",map_rect(view.area))
 var route: Dictionary=minimap.route(rect) if is_instance_valid(minimap) else {}
 var racers: Array=[]
 if route.is_empty():return {"racers":racers,"items":[],"map":rect}
 var actors: Dictionary=party._riders();var ids: Array=party.state.roster.keys()
 for id: String in ids:
  var rider: Node3D=actors.get(id)
  if not is_instance_valid(rider) or not rider.global_position.is_finite():continue
  racers.append({"id":id,"point":map_point(rider.global_position,route.bounds,route.inset),"color":_color(id),"own":id==view.id,"number":ids.find(id)+1,"yaw":rider.rotation.y,"finished":float(party.state.roster[id].get("finish",-1))>=0})
 var items: Array=[]
 var game=party._game_module()
 if party.state.config.get("items",true) and game:
  var row: Dictionary=party.state.roster.get(view.id,{})
  for i in game.supplies.size():
   if not _pickup_ready(str(view.id),i):continue
   items.append(map_point(game.supply_position(i),route.bounds,route.inset))
 return {"racers":racers,"items":items,"map":rect,"route":route}

func _draw():
 if not _active():return
 var began:=Time.get_ticks_usec();draw_count+=1
 if _replay_active():return
 var phase:=str(party.state.get("phase",""))
 if phase=="results":
  _recap()
 elif phase in ["countdown","playing"]:
  if _frame_stamp!=Engine.get_process_frames():_begin_frame()
  if _frame_shared:_shared(shared_frame())
  else:
   for i in _frame_views.size():_view(_frame_views[i],_frame_models[i])
 draw_usec=Time.get_ticks_usec()-began

func _recap():
 recap_count+=1
 BOARD.recap(self,get_viewport_rect(),recap_model(),_phase_age,_calm)

# ---------------------------------------------------------------- per view
func _view(view: Dictionary,m: Dictionary):
 var area: Rect2=view.area
 if area.size.x<160 or area.size.y<120:return
 var layout:=layout_for(area)
 var ages: Dictionary=_ages.get(view.id,{});var s: float=layout.scale
 if party.state.phase=="countdown":_countdown(area,s*(1.0 if layout.kind=="full" else .8));return
 var finish_age:=float(ages.get("finish",10))
 if m.finished and finish_age<FINISH_SPLASH:_finish_splash(area,m,finish_age,s);return
 _draw_item(layout.item,m,ages,s)
 _draw_position(layout.position,m,ages,s,layout.kind)
 if not m.power.is_empty():_draw_power(layout.power,m.power,_power_ages.get(view.id,{}),s,layout.kind)
 if m.finished:_live_board(area,layout,view.id,s)
 elif layout.has("tower"):_draw_tower(layout.tower,[view.id],s,layout.kind=="full")
 _draw_banners(area,layout,m,ages,s)
 if float(party.state.get("elapsed",10))<GO_TIME:_go(area,s)

func _draw_item(rect: Rect2,m: Dictionary,ages: Dictionary,s: float):
 var item: String=m.item;var age:=float(ages.get("item",10))
 var edge: Color=GOLD if item!="" else Color(PAINT.MUTED,.35)
 PAINT.plate(self,rect,edge,roundi(rect.size.x*.22),.82)
 var shown:=item;var pulse:=1.0
 if item!="" and age<ROULETTE and not _calm:
  shown=PAINT.ITEM_ORDER[floori(age*16)%PAINT.ITEM_ORDER.size()]
 elif item!="" and age<ROULETTE+.3 and not _calm:pulse=1.0+sin((age-ROULETTE)/.3*PI)*.22
 PAINT.item_icon(self,rect.get_center(),shown,rect.size.x*.3*pulse,PAINT.ITEM_COLORS.get(shown,PAPER))
 if item!="":
  var glyph_size:=maxi(MIN_TEXT,roundi(15*s))
  PAINT.glyph(self,Vector2(rect.end.x-glyph_size*.4,rect.end.y-glyph_size*.4),str(_prompts.get("gear","")),glyph_size,_pad)
  if age>=ROULETTE and rect.size.x>=80:PAINT.text(self,Vector2(rect.position.x,rect.end.y+16*s),str(ITEM_NAMES.get(item,item)),maxi(MIN_TEXT,roundi(14*s)),PAPER,"bold",4)
 # Use pulse stays inside the view's margin (the slot sits in its corner).
 if not _calm and float(ages.get("use",10))<.5:draw_arc(rect.get_center(),rect.size.x*(.5+float(ages.use)*.2),0,TAU,32,Color(MINT,1-float(ages.use)*2),3,true)

func _draw_position(rect: Rect2,m: Dictionary,ages: Dictionary,s: float,kind: String):
 var big:=roundi((96 if kind=="full" else 64)*s)
 var age:=float(ages.get("place",10));var pop:=1.0;var color: Color=GOLD if m.place==1 else PAPER
 if age<PLACE_POP and not _calm:
  pop=1.0+.28*(1.0-age/PLACE_POP)
  color=color.lerp(MINT if int(ages.get("gain",0))>0 else PAINT.CORAL,1.0-age/PLACE_POP)
 var baseline:=Vector2(rect.position.x,rect.position.y+big*.82)
 PAINT.ordinal(self,baseline,m.place,big,color,pop)
 var field_text:="of "+PAINT.number(m.field)
 if kind=="full":
  # Field size tucked under the raised suffix: "2nd" over "of 6".
  var under:=Vector2(baseline.x+PAINT.width(PAINT.number(m.place),big,"display")+big*.1,baseline.y-big*.04)
  PAINT.text(self,under,field_text,maxi(MIN_TEXT,roundi(big*.2)),Color(PAPER,.85),"bold",4)
 var lap_size:=maxi(MIN_TEXT,roundi((22 if kind=="full" else 17)*s))
 var lap_color: Color=GOLD if m.final and not m.finished else PAPER
 var lap_text:=_fmt("lap",m.lap*100+m.laps) if not m.finished else "Finished"
 PAINT.text(self,Vector2(rect.position.x+4*s,rect.end.y),lap_text,lap_size,lap_color,"bold",5)
 # Small views: the field size follows the lap line instead of crowding the numeral.
 if kind!="full":PAINT.text(self,Vector2(rect.position.x+4*s+PAINT.width(lap_text,lap_size,"bold")+10*s,rect.end.y),field_text,maxi(MIN_TEXT,roundi(14*s)),Color(PAPER,.75),"bold",4)

func _draw_gauge(c: CanvasItem,rect: Rect2,m: Dictionary,hops: Dictionary,s: float,kind: String):
 var center:=Vector2(rect.get_center().x,rect.end.y-rect.size.y*.18);var radius:=minf(rect.size.x*.42,rect.size.y*.74)
 var from:=PI*1.12;var to:=PI*1.88
 c.draw_arc(center,radius,from,to,40,Color(INK,.78),12*s,true)
 # Sprint meter: the main arc (gold when full, bright while held). Item boost
 # and the catch-up jetpack fill it in their own colours.
 var sprinting: bool=m.motion==MODEL.KART.HINT_SPRINT;var turbo: bool=m.motion==MODEL.KART.HINT_TURBO
 if m.guided or m.boost>0 or turbo:c.draw_arc(center,radius,from,to,40,Color(PAINT.SKY if m.guided else MINT,.9),8*s,true)
 elif m.sprint>0.005:c.draw_arc(center,radius,from,lerpf(from,to,m.sprint),40,GOLD if m.sprint>=.999 else PAPER if sprinting else MINT,(10.0 if sprinting else 8.0)*s,true)
 var speed_size:=roundi((40 if kind=="full" else 28)*s)
 PAINT.text(c,center+Vector2(0,-speed_size*.12),_fmt("mph",m.speed),speed_size,MINT if m.boost>0 else PAPER,"display",maxi(3,roundi(speed_size*.1)),HORIZONTAL_ALIGNMENT_CENTER)
 var label_size:=maxi(MIN_TEXT,roundi(13*s));var label_at:=center+Vector2(0,maxf(MIN_TEXT,13*s)+2)
 if m.sprint>=.999 and not (m.guided or m.boost>0 or sprinting or turbo):
  # Full tank: show the held sprint button itself.
  var w:=PAINT.width("hold to sprint",label_size,"bold")+label_size*1.6
  PAINT.glyph(c,Vector2(label_at.x-w*.5+label_size*.6,label_at.y-label_size*.35),str(_prompts.get("sprint","")),label_size,_pad)
  PAINT.text(c,Vector2(label_at.x-w*.5+label_size*1.5,label_at.y),"hold to sprint",label_size,GOLD,"bold",4)
 else:
  var label:="jetpack" if m.guided else "turbo" if turbo else "boost" if m.boost>0 else "sprinting" if sprinting else "mph"
  PAINT.text(c,label_at,label,label_size,MINT if m.boost>0 or turbo or sprinting else Color(PAPER,.8),"bold",4,HORIZONTAL_ALIGNMENT_CENTER)
 # Air hops: pips beside the gauge so the jump budget stays visible.
 var count: int=hops.maximum
 for i in count:
  var p:=center+Vector2(radius+16*s,-4*s-i*12*s)
  c.draw_circle(p,4.5*s,Color(INK,.8));c.draw_circle(p,3.4*s,MINT if i<int(hops.remaining) else Color("3c5653"))

func _draw_clock(c: CanvasItem,rect: Rect2,m: Dictionary,s: float):
 var elapsed:=float(party.state.get("elapsed",0))
 var grace: bool=float(party.state.get("racing",{}).get("finished_at",-1))>=0 and not m.finished
 var size_value:=roundi(26*s)
 if grace:
  var remaining:=maxi(0,ceili(float(party.state.get("remaining",0))))
  PAINT.text(c,Vector2(rect.get_center().x,rect.position.y+size_value),_fmt("seconds",remaining),size_value,PAINT.CORAL,"display",5,HORIZONTAL_ALIGNMENT_CENTER)
  PAINT.text(c,Vector2(rect.get_center().x,rect.position.y+size_value+18*s),"Finish before the clock runs out",maxi(MIN_TEXT,roundi(13*s)),PAINT.CORAL,"bold",4,HORIZONTAL_ALIGNMENT_CENTER)
  return
 PAINT.text(c,Vector2(rect.get_center().x,rect.position.y+size_value),_fmt("clock",floori(elapsed*10)),size_value,PAPER,"display",5,HORIZONTAL_ALIGNMENT_CENTER)
 if m.last_lap>0:
  var line:=_fmt("clock",floori(m.last_lap*10))
  var y:=rect.position.y+size_value+20*s;var small:=maxi(MIN_TEXT,roundi(15*s))
  if is_nan(m.lap_delta):PAINT.text(c,Vector2(rect.get_center().x,y),"Last lap "+line,small,Color(PAPER,.9),"bold",4,HORIZONTAL_ALIGNMENT_CENTER)
  else:
   var delta:=_fmt("delta",roundi(m.lap_delta*10))
   PAINT.text(c,Vector2(rect.get_center().x-4,y),line,small,Color(PAPER,.9),"bold",4,HORIZONTAL_ALIGNMENT_RIGHT)
   PAINT.text(c,Vector2(rect.get_center().x+4,y),delta,small,MINT if m.lap_delta<0 else PAINT.CORAL,"bold",4)

func _split_clock(c: CanvasItem):
 var size_value:=get_viewport_rect().size;var elapsed:=float(party.state.get("elapsed",0))
 var text:=_fmt("clock",floori(elapsed*10));var font_size:=18
 var grace: bool=float(party.state.get("racing",{}).get("finished_at",-1))>=0
 if grace:text=_fmt("seconds",maxi(0,ceili(float(party.state.get("remaining",0)))))
 var w:=PAINT.width(text,font_size,"display")+28
 var rect:=Rect2(Vector2(size_value.x*.5-w*.5,size_value.y*.5-17),Vector2(w,34))
 PAINT.plate(c,rect,PAINT.CORAL if grace else Color(MINT,.5),17,.9)
 PAINT.text(c,Vector2(rect.get_center().x,rect.position.y+24),text,font_size,PAINT.CORAL if grace else PAPER,"display",0,HORIZONTAL_ALIGNMENT_CENTER)

func _draw_tower(rect: Rect2,emphasis: Array,s: float,show_gaps: bool):
 var ids: Array=model.standings(_local_ids(),3)
 var row_height:=30*s;var font_size:=maxi(MIN_TEXT,roundi(16*s))
 var height:=row_height*mini(ids.size(),6)+8*s
 PAINT.plate(self,Rect2(rect.position,Vector2(rect.size.x,height)),Color(0,0,0,0),12,.72)
 for i in mini(ids.size(),6):
  var id: String=ids[i];var y:=rect.position.y+4*s+i*row_height;var local: bool=id in emphasis or id in _local_ids()
  if local:draw_style_box(PAINT.box(Color(_color(id),.24),Color(_color(id),.9),8,1),Rect2(Vector2(rect.position.x+3,y),Vector2(rect.size.x-6,row_height-2)))
  var place:=_place(id)
  if i>0 and place>_place(ids[i-1])+1:draw_line(Vector2(rect.position.x+12,y),Vector2(rect.end.x-12,y),Color(PAPER,.25),1)
  var baseline:=y+row_height*.68
  PAINT.text(self,Vector2(rect.position.x+10*s,baseline),PAINT.number(place),font_size,GOLD if place==1 else PAPER,"display")
  draw_circle(Vector2(rect.position.x+38*s,y+row_height*.5),5*s,_color(id))
  var gap_text:=""
  var row: Dictionary=party.state.roster[id]
  if float(row.get("finish",-1))>=0:gap_text="done"
  elif show_gaps and place>1 and model.gap(id)>=.1:gap_text=_fmt("gap",roundi(model.gap(id)*10))
  var gap_width:=PAINT.width(gap_text,font_size-2,"bold") if gap_text!="" else 0.0
  PAINT.text(self,Vector2(rect.position.x+50*s,baseline),PAINT.fit(_name(id),font_size,rect.size.x-62*s-gap_width,"bold"),font_size,PAPER if local else Color(PAPER,.85),"bold")
  if gap_text!="":PAINT.text(self,Vector2(rect.end.x-10*s,baseline),gap_text,font_size-2,MINT if gap_text=="done" else Color(PAPER,.75),"bold",0,HORIZONTAL_ALIGNMENT_RIGHT)

func _draw_banners(area: Rect2,layout: Dictionary,m: Dictionary,ages: Dictionary,s: float):
 var compact: bool=layout.kind=="compact";var y: float=layout.banner_y
 if m.finished:return
 if m.warning=="wrongway":_wrong_way(area,s,compact);return
 if m.warning!="":
  var copy: Array=WARN_COPY[m.warning]
  _banner(Vector2(area.get_center().x,y),str(copy[0]),_tone(copy[3]),s*(.8 if compact else 1.0),str(copy[1]),str(copy[2]),m.warning.begins_with("incoming"))
  return
 var lap_age:=float(ages.get("lap",10))
 if lap_age<FINAL_LAP_BANNER:_final_lap(area,y,lap_age,s*(.8 if compact else 1.0));return
 if _finish_window and _finish_window_age<2.2:_banner(Vector2(area.get_center().x,y),"A rider finished · beat the clock",GOLD,s*(.8 if compact else 1.0),"","",false)

func _banner(at: Vector2,value: String,color: Color,s: float,action: String,verb: String,alarm: bool):
 var size_value:=maxi(MIN_TEXT+3,roundi(26*s));var glyph_size:=maxi(MIN_TEXT,roundi(16*s))
 var tail:=0.0
 if action!="":tail=PAINT.width(verb,glyph_size,"bold")+glyph_size*2.4+10*s
 var w:=PAINT.width(value,size_value,"bold")+tail+40*s
 var rect:=Rect2(Vector2(at.x-w*.5,at.y-size_value*1.15),Vector2(w,size_value*1.75))
 PAINT.plate(self,rect,color,roundi(rect.size.y*.5),.9)
 if alarm and not _calm:
  var pulse:=.5+.5*sin(float(party.state.get("elapsed",0))*14.0)
  draw_style_box(PAINT.box(Color(0,0,0,0),Color(color,pulse),roundi(rect.size.y*.5)+4,3),rect.grow(5))
 var baseline:=rect.position.y+rect.size.y*.5+size_value*.34
 PAINT.text(self,Vector2(rect.position.x+20*s,baseline),value,size_value,color,"bold")
 if action!="":
  var gx:=rect.end.x-20*s-PAINT.width(verb,glyph_size,"bold")-glyph_size*1.2
  PAINT.glyph(self,Vector2(gx,rect.get_center().y),str(_prompts.get(action,"")),glyph_size,_pad)
  PAINT.text(self,Vector2(gx+glyph_size*1.0,baseline-2),verb,glyph_size,PAPER,"bold")

func _wrong_way(area: Rect2,s: float,compact: bool):
 var c:=area.get_center()-Vector2(0,area.size.y*.08);var r:=(70.0 if not compact else 46.0)*s
 var flash:=1.0 if _calm else .75+.25*sin(float(party.state.get("elapsed",0))*9.0)
 draw_circle(c,r,Color(INK,.85));draw_arc(c,r,0,TAU,48,Color(PAINT.CORAL,flash),6*s,true)
 # U-turn arrow.
 draw_arc(c+Vector2(0,r*.08),r*.42,PI,TAU,24,PAPER,7*s,true)
 draw_line(c+Vector2(-r*.42,r*.08),c+Vector2(-r*.42,r*.45),PAPER,7*s,true)
 PAINT.chevron(self,c+Vector2(r*.42,r*.4),Vector2.DOWN,r*.36,PAPER,7*s)
 PAINT.text(self,c+Vector2(0,r+34*s),"Wrong way",maxi(MIN_TEXT+3,roundi(30*s)),PAINT.CORAL,"display",6,HORIZONTAL_ALIGNMENT_CENTER)

func _final_lap(area: Rect2,y: float,age: float,s: float):
 var t:=1.0 if _calm else clampf(age/.3,0,1);var out:=1.0 if _calm else clampf((FINAL_LAP_BANNER-age)/.35,0,1)
 var size_value:=roundi(46*s);var w:=PAINT.width("Final lap",size_value,"display")+120*s
 var x:=lerpf(area.end.x+w*.5,area.get_center().x,1.0-pow(1.0-t,3))
 var rect:=Rect2(Vector2(x-w*.5,y-size_value),Vector2(w,size_value*1.5))
 draw_style_box(PAINT.box(Color(GOLD,.95*out),Color(INK,.8*out),roundi(rect.size.y*.5),3),rect)
 PAINT.checker(self,Rect2(rect.position+Vector2(22*s,rect.size.y*.28),Vector2(36,rect.size.y*.44)*Vector2(s,1)),Vector2i(4,3))
 PAINT.text(self,Vector2(rect.get_center().x+20*s,rect.position.y+rect.size.y*.5+size_value*.34),"Final lap",size_value,Color(INK,out),"display",0,HORIZONTAL_ALIGNMENT_CENTER)

func _countdown(area: Rect2,s: float):
 var value:=float(party.state.get("countdown",0));var tick:=ceili(value)
 var frac:=fposmod(value,1.0);var pop:=1.0 if _calm else 1.0+.35*clampf((frac-(1.0-COUNTDOWN_POP))/COUNTDOWN_POP,0,1)
 var c:=area.get_center()-Vector2(0,area.size.y*.14);var r:=minf(area.size.x,area.size.y)*.15
 var color: Color=[MINT,GOLD,GOLD,PAINT.CORAL][clampi(tick,0,3)]
 draw_circle(c,r,Color(INK,.82))
 draw_arc(c,r,-PI*.5,-PI*.5+TAU*frac,64,color,7*s,true)
 PAINT.text(self,c+Vector2(0,r*.42*pop),PAINT.number(maxi(1,tick)),roundi(r*1.25*pop),color,"display",0,HORIZONTAL_ALIGNMENT_CENTER)
 var racing: Dictionary=party.state.get("racing",{});var series: bool=party.state.config.get("format","")=="racing"
 var caption: String=(model.race_label() if series else "Practice")+"  ·  "+PAINT.number(model.laps())+" laps"
 var small:=maxi(MIN_TEXT,roundi(18*s))
 PAINT.text(self,c+Vector2(0,r+30*s),str(racing.get("name","Greenville Cup")),maxi(MIN_TEXT,roundi(24*s)),PAPER,"display",5,HORIZONTAL_ALIGNMENT_CENTER)
 PAINT.text(self,c+Vector2(0,r+30*s+small*1.4),caption,small,MINT,"bold",4,HORIZONTAL_ALIGNMENT_CENTER)
 var hint_y:=c.y+r+30*s+small*3.1
 # Rocket start: holding throttle through the last part of "1" (kart tuning).
 var window:=_rocket_window();var now: bool=tick==1 and value<=window
 var glyph_size:=maxi(MIN_TEXT,roundi(16*s));var label:="Hold now!" if now else "Hold just before GO for a rocket start"
 var w:=PAINT.width(label,glyph_size,"bold")+glyph_size*2.2
 PAINT.glyph(self,Vector2(c.x-w*.5+glyph_size*.7,hint_y-glyph_size*.35),str(_prompts.get("move_forward","")),glyph_size,_pad,MINT if now else GOLD)
 PAINT.text(self,Vector2(c.x-w*.5+glyph_size*1.9,hint_y),label,glyph_size,MINT if now else PAPER,"bold",4)

func _rocket_window() -> float:
 if _rocket<0:
  var path:="res://party/racing_kart.gd"
  _rocket=float(load(path).ROCKET_HOLD.y) if ResourceLoader.exists(path) else .6
 return _rocket

func _go(area: Rect2,s: float):
 var t:=clampf(float(party.state.get("elapsed",0))/GO_TIME,0,1)
 var size_value:=roundi(minf(area.size.x,area.size.y)*.22*(1.0 if _calm else 1.0+t*.35))
 PAINT.text(self,area.get_center()+Vector2(0,size_value*.3),"GO!",size_value,Color(MINT,1.0-t*t),"display",maxi(4,roundi(size_value*.07)),HORIZONTAL_ALIGNMENT_CENTER)

func _finish_splash(area: Rect2,m: Dictionary,age: float,s: float):
 var t:=1.0 if _calm else clampf(age/.4,0,1)
 var size_value:=roundi(minf(area.size.x,area.size.y)*.16*(1.6-.6*(1.0-pow(1.0-t,3))))
 var c:=area.get_center()-Vector2(0,area.size.y*.08)
 PAINT.text(self,c,"Finish!",size_value,GOLD,"display",maxi(4,roundi(size_value*.08)),HORIZONTAL_ALIGNMENT_CENTER)
 var big:=roundi(size_value*.8);var w:=PAINT.width(PAINT.number(m.place),big,"display")+PAINT.width(PAINT.suffix(m.place),maxi(10,roundi(big*.38)),"display")
 PAINT.ordinal(self,Vector2(c.x-w*.5,c.y+big*1.05),m.place,big,PAPER)
 var line:=_fmt("clock",floori(m.finish*10))
 PAINT.text(self,Vector2(c.x,c.y+big*1.05+34*s),line,maxi(MIN_TEXT,roundi(22*s)),MINT,"bold",4,HORIZONTAL_ALIGNMENT_CENTER)

# Non-blocking finish order while the victory lap continues behind it.
func _live_board(area: Rect2,layout: Dictionary,own: String,s: float):
 var series: bool=party.state.config.get("format","")=="racing"
 var rows: Array=[]
 for id: String in model.ranked():
  var row: Dictionary=party.state.roster[id];var done:=float(row.get("finish",-1))>=0;var place:=_place(id)
  rows.append({"place":place,"name":_name(id),"color":_color(id),"done":done,"own":id==own,"value":_fmt("clock",floori(float(row.finish)*10)) if done else _fmt("lap",model.lap_of(row)*100+model.laps()),"points":load("res://party/greenville_racing.gd").series_points(place-1,party.state.roster.size()) if series and done else -1})
 var kind: String=layout.kind
 var w:=(320.0 if kind=="full" else 260.0)*s;var h:=(36.0+rows.size()*30.0)*s
 var rect:=Rect2(Vector2(area.end.x-layout.margin-w,area.position.y+layout.margin),Vector2(w,h))
 if kind=="compact":rect=Rect2(Vector2(area.get_center().x-w*.5,area.position.y+layout.margin),Vector2(w,minf(h,area.size.y*.62)))
 BOARD.live(self,rect,rows,s,series)

# ---------------------------------------------------------------- Shared view
func _shared(shared: Dictionary):
 var layout: Dictionary=shared.layout;var s: float=layout.scale;var area:=get_viewport_rect()
 _draw_tower(layout.tower,_local_ids(),s,true)
 for card: Dictionary in shared.cards:_chip(card,s)
 if party.state.phase=="countdown":_countdown(Rect2(area.position,Vector2(area.size.x,layout.cards[0].position.y-area.position.y)) if not layout.cards.is_empty() else area,s)
 elif float(party.state.get("elapsed",10))<GO_TIME:_go(area,s)
 else:
  # One celebratory banner for the whole couch (the most recent final lap).
  for card: Dictionary in shared.cards:
   var age:=float(_ages.get(card.id,{}).get("lap",10))
   if age<FINAL_LAP_BANNER:_final_lap(area,area.position.y+area.size.y*.22,age,s);break

func _shared_clock(c: CanvasItem,rect: Rect2,shared: Dictionary,s: float):
 PAINT.plate(c,rect,PAINT.CORAL if shared.grace else Color(0,0,0,0),14,.8)
 var elapsed:=float(party.state.get("elapsed",0))
 var text:=_fmt("seconds",maxi(0,ceili(float(party.state.get("remaining",0))))) if shared.grace else _fmt("clock",floori(elapsed*10))
 PAINT.text(c,rect.position+Vector2(14*s,32*s),text,roundi(28*s),PAINT.CORAL if shared.grace else PAPER,"display")
 var label:="Finish before 0:00" if shared.grace else PAINT.fit(str(shared.title),maxi(MIN_TEXT,roundi(14*s)),rect.size.x-28*s,"bold")
 PAINT.text(c,rect.position+Vector2(14*s,52*s),label,maxi(MIN_TEXT,roundi(14*s)),PAINT.CORAL if shared.grace else MINT,"bold")

func _chip(card: Dictionary,s: float):
 var rect: Rect2=card.rect;var m: Dictionary=card.model;var color: Color=card.color;var ages: Dictionary=_ages.get(card.id,{})
 var urgent: bool=card.notice.urgent
 draw_style_box(PAINT.box(Color(INK,.86),Color(card.notice.color if urgent else color,.95),12,3 if urgent else 2),rect)
 draw_style_box(PAINT.box(color,Color(0,0,0,0),10),Rect2(rect.position+Vector2(3,3),Vector2(30*s,rect.size.y-6)))
 PAINT.text(self,Vector2(rect.position.x+3+15*s,rect.position.y+rect.size.y*.5+7*s),"P"+PAINT.number(card.number),maxi(MIN_TEXT,roundi(15*s)),INK,"bold",0,HORIZONTAL_ALIGNMENT_CENTER)
 var left:=rect.position.x+42*s;var big:=roundi(44*s)
 var pop:=1.0
 var age:=float(ages.get("place",10))
 if age<PLACE_POP and not _calm:pop=1.0+.25*(1.0-age/PLACE_POP)
 if m.finished:PAINT.ordinal(self,Vector2(left,rect.position.y+big*.95),m.place,big,GOLD,pop)
 else:PAINT.ordinal(self,Vector2(left,rect.position.y+big*.95),m.place,big,GOLD if m.place==1 else PAPER,pop)
 var small:=maxi(MIN_TEXT,roundi(14*s))
 var slot:=Rect2(Vector2(rect.end.x-50*s,rect.position.y+8*s),Vector2(42,42)*s)
 _draw_item_mini(slot,m,ages,s)
 var info_x:=left+PAINT.width(PAINT.number(m.place),big,"display")+PAINT.width(PAINT.suffix(m.place),maxi(10,roundi(big*.38)),"display")+10*s
 PAINT.text(self,Vector2(info_x,rect.position.y+24*s),PAINT.fit(str(card.name),small,slot.position.x-info_x-6*s,"bold"),small,color,"bold")
 PAINT.text(self,Vector2(info_x,rect.position.y+44*s),"Finished" if m.finished else _fmt("lap",m.lap*100+m.laps),small,GOLD if m.final or m.finished else PAPER,"bold")
 if str(card.notice.text)!="":PAINT.text(self,Vector2(left,rect.end.y-8*s),PAINT.fit(str(card.notice.text),small,rect.end.x-left-8*s,"bold"),small,card.notice.color,"bold")
 elif not m.power.is_empty():
  # Compact power counts lead the chip's bottom line: icon + tier number.
  for g in 3:
   var key: String=MODEL.POWER_KINDS[g];var at:=Vector2(left+g*22*s+6*s,rect.end.y-14*s);var count:=int(m.power.get(key,0))
   PAINT.power_icon(self,at,key,5*s,PAINT.POWER_COLORS[key] if count>0 else Color(PAINT.MUTED,.6))
   PAINT.text(self,at+Vector2(7*s,5*s),PAINT.number(count),MIN_TEXT,PAPER,"bold")

# Fast-changing chip line (sprint meter and speed) lives on the live layer.
func _chip_live(c: CanvasItem,card: Dictionary,s: float):
 if str(card.notice.text)!="":return
 var rect: Rect2=card.rect;var m: Dictionary=card.model;var left:=rect.position.x+42*s;var line_y:=rect.end.y-12*s;var small:=maxi(MIN_TEXT,roundi(14*s))
 if not m.power.is_empty():left+=CHIP_POWER_W*s
 var bar:=Rect2(Vector2(left,line_y-3*s),Vector2(maxf(10,rect.end.x-left-60*s),7*s))
 PAINT.bar(c,bar,1.0 if m.boost>0 else maxf(0,m.sprint),MINT if m.boost>0 else GOLD if m.sprint>=.999 else MINT)
 PAINT.text(c,Vector2(rect.end.x-10*s,line_y+4*s),_fmt("mph",m.speed),small,MINT if m.boost>0 else Color(PAPER,.85),"bold",0,HORIZONTAL_ALIGNMENT_RIGHT)

func _draw_item_mini(rect: Rect2,m: Dictionary,ages: Dictionary,s: float):
 var item: String=m.item;var age:=float(ages.get("item",10))
 draw_style_box(PAINT.box(Color(PAINT.INK_SOFT,.9),GOLD if item!="" else Color(PAINT.MUTED,.3),9,2),rect)
 var shown:=item
 if item!="" and age<ROULETTE and not _calm:shown=PAINT.ITEM_ORDER[floori(age*16)%PAINT.ITEM_ORDER.size()]
 PAINT.item_icon(self,rect.get_center(),shown,rect.size.x*.3,PAINT.ITEM_COLORS.get(shown,PAPER))
 if item!="":PAINT.glyph(self,rect.end-Vector2(4,4)*s,str(_prompts.get("gear","")),maxi(MIN_TEXT,roundi(13*s)),_pad)

# ---------------------------------------------------------------- results
func recap_model() -> Dictionary:
 var series: bool=party.state.config.get("format","")=="racing"
 var complete: bool=series and party.state.get("cup_complete",false)
 var ranking: Array=party._result_ranking()
 var events: Array=party.state.get("race_series",{}).get("events",[])
 var earned: Dictionary=events.back().get("points",{}) if not events.is_empty() else {}
 var columns: Array=[[.50,"R1"],[.60,"R2"],[.70,"R3"],[.80,"TOTAL"]] if complete else [[.46,"TIME"],[.64,"EARNED"],[.78,"TOTAL"]] if series else [[.70,"TIME"]]
 var laps: int=model.laps()
 var rows: Array=[]
 for i in ranking.size():
  var id: String=ranking[i];var row: Dictionary=party.state.roster[id]
  var values: Array=[]
  if complete:
   for race in 3:values.append(str(events[race].get("points",{}).get(id,0)) if race<events.size() else "–")
   values.append(str(party.scores.get(id,0)))
  else:
   var finish:=float(row.get("finish",-1))
   values.append("%.1fs"%finish if finish>=0 else "DNF · %d%%"%roundi(clampf(float(row.get("race",{}).get("progress",0))/maxf(1,float(party.state.racing.get("length",1))*laps),0,1)*100))
   if series:values.append("+%d"%int(earned.get(id,0)));values.append(str(party.scores.get(id,0)))
  rows.append({"id":id,"place":party._result_place(i),"values":values})
 return {"series":series,"complete":complete,"ranking":ranking,"columns":columns,"rows":rows}

# ---------------------------------------------------------------- power stacks
func _draw_power(rect: Rect2,power: Dictionary,ages: Dictionary,s: float,kind: String):
 var group:=rect.size.x/3.0;var r:=rect.size.y*.34
 PAINT.plate(self,rect.grow(3*s),Color(0,0,0,0),roundi(rect.size.y*.5),.78)
 for g in 3:
  var key: String=MODEL.POWER_KINDS[g];var color: Color=PAINT.POWER_COLORS[key]
  var count:=int(power.get(key,0));var top:=maxi(model.power_max(key),count)
  var x:=rect.position.x+g*group+6*s;var cy:=rect.get_center().y
  var age:=float(ages.get(key,10));var delta:=int(ages.get(key+"_delta",0));var fresh:=age<POWER_POP and not _calm
  var icon_pop:=1.0+(.4*(1.0-age/POWER_POP) if fresh and delta>0 else 0.0)
  PAINT.power_icon(self,Vector2(x+r,cy),key,r*icon_pop,color if count>0 else Color(PAINT.MUTED,.7))
  var px:=x+r*2+6*s;var room:=group-(px-x)-8*s;var step:=room/maxf(1,top)
  var pip:=Vector2(maxf(3,step-3*s),rect.size.y*.6)
  for i in top:
   var at:=Rect2(Vector2(px+i*step,cy-pip.y*.5),pip);var lit:=i<count
   if lit and i==count-1 and delta>0 and fresh:at=at.grow(2.5*(1.0-age/POWER_POP)*s)
   if lit:draw_style_box(PAINT.box(color,Color(0,0,0,0),2),at)
   else:draw_style_box(PAINT.box(Color(PAINT.INK_SOFT,.9),Color(PAPER,.28),2,1),at)
   if not lit and i==count and delta<0 and age<POWER_POP:
    var fall:=at;fall.position.y+=10*s*(age/POWER_POP)
    draw_style_box(PAINT.box(Color(PAINT.CORAL,1.0-age/POWER_POP),Color(0,0,0,0),2),fall)
