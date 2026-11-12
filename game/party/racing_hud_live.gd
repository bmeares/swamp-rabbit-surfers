extends Control
# Fast-changing Cup HUD readouts on their own small canvas: speed/sprint gauges,
# race clocks and Shared chip speed lines. The dashboard's larger canvas stays
# untouched while these tick; this one re-records only when a shown value
# (whole mph, 1/50 sprint meter, clock tenth) actually changes.
var dashboard: Control
var _signature:=PackedInt64Array()
var _last:=PackedInt64Array()
var draw_count:=0
var draw_usec_total:=0

func _ready():
 mouse_filter=Control.MOUSE_FILTER_IGNORE
 set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

# Called by the dashboard after it has built this frame's views and models.
func observe():
 var party: Node=dashboard.party;var state: Dictionary=party.state
 _signature.resize(0)
 _signature.append(hash(state.get("phase","")));_signature.append(floori(float(state.get("elapsed",0))*10))
 _signature.append(ceili(float(state.get("remaining",0))));_signature.append(int(float(state.get("racing",{}).get("finished_at",-1))>=0))
 _signature.append(int(dashboard._frame_shared))
 for i in dashboard._frame_views.size():
  var view: Dictionary=dashboard._frame_views[i];var m: Dictionary=dashboard._frame_models[i]
  _signature.append(m.speed*100+m.motion);_signature.append(roundi(m.sprint*50));_signature.append(int(m.boost>0)+2*int(m.guided)+4*int(m.finished)+8*int(m.warning!=""))
  _signature.append(int(view.hops.remaining)*10+int(view.hops.maximum));_signature.append(int(view.area.position.x)*100000+int(view.area.size.x)+int(view.area.position.y)*7)
  _signature.append(hash(dashboard._ages.get(view.id,{}).get("finish",10.0)<dashboard.FINISH_SPLASH))
 if _signature!=_last:_last=_signature.duplicate();queue_redraw()

func _draw():
 draw_count+=1;var began:=Time.get_ticks_usec()
 _paint()
 draw_usec_total+=Time.get_ticks_usec()-began

func _paint():
 var d: Control=dashboard;var party: Node=d.party
 if not d._active() or str(party.state.get("phase",""))!="playing":return
 if is_instance_valid(party.get("_replay")) and party._replay.active():return
 if d._frame_shared:
  var shared: Dictionary=d.shared_frame()
  if shared.is_empty():return
  d._shared_clock(self,shared.layout.timer,shared,shared.layout.scale)
  for card: Dictionary in shared.cards:d._chip_live(self,card,shared.layout.scale)
  return
 for i in d._frame_views.size():
  var view: Dictionary=d._frame_views[i];var m: Dictionary=d._frame_models[i];var area: Rect2=view.area
  if area.size.x<160 or area.size.y<120:continue
  if m.finished and float(d._ages.get(view.id,{}).get("finish",10))<d.FINISH_SPLASH:continue
  var layout: Dictionary=d.layout_for(area)
  d._draw_gauge(self,layout.gauge,m,view.hops,layout.scale,layout.kind)
  if layout.has("clock"):d._draw_clock(self,layout.clock,m,layout.scale)
 if d._frame_views.size()>1:d._split_clock(self)
