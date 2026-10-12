extends RefCounted
# Conservative route holds, shared by buses and trolleys. No hidden travel through closures.
const GAP := 5.0 # Covers sampling error in addition to the vehicle clearance used for spans.
static func contains(spans: Array, s: float) -> bool:
 for span in spans:
  if s>=float(span[0]) and s<=float(span[1]): return true
 return false
static func advance(s: float, distance: float, length: float, spans: Array, already_held := false) -> Dictionary:
 if spans.is_empty(): return {"s":fposmod(s+distance,length),"held":false,"off_route":false}
 if contains(spans,s):
  var best:=INF
  var safe:=s
  for span in spans:
   for candidate in [float(span[0])-GAP,float(span[1])+GAP]:
    if candidate<0 or candidate>=length or contains(spans,candidate): continue
    if absf(candidate-s)<best: best=absf(candidate-s); safe=candidate
  return {"s":safe,"held":true,"off_route":best==INF}
 if already_held: return {"s":s,"held":true,"off_route":false}
 var entry:=INF
 for span in spans:
  var start: float=span[0]
  if start<s: start+=length
  entry=minf(entry,start)
 if s+distance>=entry-GAP:
  return {"s":clampf(entry-GAP,s,length-0.001),"held":true,"off_route":false}
 return {"s":fposmod(s+distance,length),"held":false,"off_route":false}
static func safe_point(events: Node, origin: Vector2, clearance: float, valid := Callable(), preferred := []) -> Vector2:
 var best:=Vector2.INF
 var best_distance:=INF
 for point: Vector2 in preferred:
  if events!=null and events.is_road_closed(point,clearance): continue
  if valid.is_valid() and not valid.call(point): continue
  if point.distance_squared_to(origin)<best_distance:
   best=point
   best_distance=point.distance_squared_to(origin)
 if best.is_finite(): return best
 if (events==null or not events.is_road_closed(origin,clearance)) and (not valid.is_valid() or valid.call(origin)): return origin
 # Bounded search outside a finite festival footprint, used if the whole route closes.
 for radius in [10.0,20.0,40.0,80.0,160.0,320.0,640.0,1280.0,2560.0]:
  for direction in 16:
   var point: Vector2=origin+Vector2.from_angle(TAU*direction/16.0)*radius
   if (events==null or not events.is_road_closed(point,clearance)) and (not valid.is_valid() or valid.call(point)): return point
 return Vector2.INF

static func next_stop(stops: Array, s: float) -> int:
 for index in stops.size():
  if float(stops[index][0])>s+0.001: return index
 return stops.size()
