extends RefCounted
# Authored from the existing world.json street/trail centre lines. Coordinates
# remain in the game's real Greenville frame; there are no floating oval roads.
const LAPS := 2
const SPACING := 22.0
const MAX_GATES := 96
const COURSES := ["unity","downtown","falls"]
const TITLES := {"unity":"Swamp Rabbit Trail Circuit","downtown":"Main Street Circuit","falls":"West End Ballpark Circuit"}
const LANDMARKS := {"unity":["Unity Park bridges","Honor Tower","Reedy River"],"downtown":["Main Street","Peace Center","River Street","McBee Avenue"],"falls":["Fluor Field","District 356","Vardry Street","Augusta Street"]}
const WIDTHS := {"unity":12.0,"downtown":12.0,"falls":12.0}
# These are measured along the rounded Greenville street/trail line, not gates.
# Each closed-road sector sweeps to both sides and returns with zero lateral
# velocity AND curvature. The physical ribbon, fences and scoring all receive
# this same centre line; there is no suggested slalom over a straight collider.
const SEQUENCES := {
 "unity":[{"name":"Riverbank esses","start":270.0,"span":108.0,"sweep":9.0},{"name":"Reedy weave","start":410.0,"span":104.0,"sweep":-8.0},{"name":"Park return","start":695.0,"span":120.0,"sweep":9.5}],
 "downtown":[{"name":"Main Street chicane","start":17.0,"span":92.0,"sweep":5.4},{"name":"McBee esses","start":183.0,"span":114.0,"sweep":-6.2},{"name":"Peace Center sweep","start":651.0,"span":102.0,"sweep":6.4}],
 "falls":[{"name":"Ballpark weave","start":20.0,"span":88.0,"sweep":6.0},{"name":"District 356 esses","start":195.0,"span":112.0,"sweep":-6.8},{"name":"Augusta chicane","start":407.0,"span":68.0,"sweep":3.3}]
}
const TURN_ANCHORS := {
 "unity":[{"at":Vector2(-830.3,-499.3),"name":"Unity bridge turn"},{"at":Vector2(-1152.2,-798.8),"name":"Reedy return"}],
 "downtown":[{"at":Vector2(149.2,-461.6),"name":"McBee turn"},{"at":Vector2(-145.2,-350.8),"name":"River Street carve"}],
 "falls":[{"at":Vector2(-727.0,472.1),"name":"Vardry bend"},{"at":Vector2(-486.9,580.0),"name":"Augusta turn"}]
}
const RAW := {
 "unity":[Vector2(-947.5,-492.4), Vector2(-927.4,-484.7), Vector2(-906.8,-480.1), Vector2(-887.4,-478.3), Vector2(-866.5,-477.8), Vector2(-843.8,-475.0), Vector2(-830.3,-499.3), Vector2(-838.5,-504.0), Vector2(-845.2,-510.6), Vector2(-850.3,-518.7), Vector2(-854.4,-536.4), Vector2(-859.4,-543.2), Vector2(-866.2,-548.2), Vector2(-882.1,-553.3), Vector2(-893.9,-558.7), Vector2(-899.6,-562.3), Vector2(-909.9,-570.9), Vector2(-918.2,-581.5), Vector2(-938.9,-616.9), Vector2(-947.2,-627.6), Vector2(-961.3,-643.0), Vector2(-976.9,-656.8), Vector2(-983.4,-661.7), Vector2(-1040.0,-699.4), Vector2(-1067.4,-719.5), Vector2(-1093.5,-741.2), Vector2(-1108.1,-754.7), Vector2(-1141.9,-789.5), Vector2(-1152.2,-798.8), Vector2(-1177.7,-768.8), Vector2(-1174.5,-762.7), Vector2(-1166.7,-751.1), Vector2(-1155.9,-738.9), Vector2(-1142.1,-726.2), Vector2(-1117.2,-708.7), Vector2(-1102.0,-696.3), Vector2(-1058.1,-654.5), Vector2(-1053.1,-648.6), Vector2(-1044.5,-635.7), Vector2(-1038.2,-621.5), Vector2(-1035.9,-614.1), Vector2(-1030.6,-589.5), Vector2(-1023.2,-568.7), Vector2(-1016.4,-555.9), Vector2(-1008.2,-543.1), Vector2(-994.6,-526.1), Vector2(-984.5,-516.5), Vector2(-972.8,-507.3), Vector2(-953.9,-495.5)],
 "downtown":[Vector2(96.3,-320.3), Vector2(149.2,-461.6), Vector2(-34.7,-532.5), Vector2(-41.6,-526.2), Vector2(-46.7,-519.1), Vector2(-85.3,-425.1), Vector2(-101.9,-391.3), Vector2(-106.6,-386.0), Vector2(-145.2,-350.8), Vector2(-123.4,-323.9), Vector2(-105.7,-304.8), Vector2(-91.9,-296.2), Vector2(-77.8,-289.4), Vector2(-57.4,-281.4), Vector2(-56.0,-285.3), Vector2(-26.2,-273.8), Vector2(21.8,-258.1), Vector2(66.9,-241.8)],
 "falls":[Vector2(-556.3,420.8),Vector2(-609.7,432.1),Vector2(-680.6,450.7),Vector2(-689.1,454.9),Vector2(-727.0,472.1),Vector2(-680.7,487.0),Vector2(-641.7,502.1),Vector2(-627.4,508.3),Vector2(-576.8,532.9),Vector2(-548.2,547.9),Vector2(-499.4,573.9),Vector2(-486.9,580.0),Vector2(-487.9,505.0),Vector2(-489.4,464.1),Vector2(-492.4,447.7),Vector2(-492.1,430.8),Vector2(-489.3,413.6),Vector2(-511.3,415.6),Vector2(-531.4,416.7)],
}
static func clean_course(course: String) -> String: return course if course in COURSES else "unity"
static func start_xz(course: String) -> Vector2: return RAW[clean_course(course)][0]
static func description(course: String) -> Dictionary:
 var id:=clean_course(course)
 return {"id":id,"name":TITLES[id],"landmarks":LANDMARKS[id].duplicate(),"width":WIDTHS[id],"laps":LAPS,"start":start_xz(id),"length":length(RAW[id])}
static func length(points: Array) -> float:
 var total:=0.0
 for i in points.size(): total+=(points[(i+1)%points.size()] as Vector2).distance_to(points[i])
 return total
static func _uniform(raw: Array,spacing: float) -> Array[Vector2]:
 var out: Array[Vector2]=[]
 if raw.size()<3:return out
 var total:=length(raw);var count:=maxi(16,ceili(total/maxf(.5,spacing)))
 var segment:=0;var walked:=0.0
 for j in count:
  var station:=total*float(j)/count
  while segment<raw.size()-1 and walked+(raw[(segment+1)%raw.size()] as Vector2).distance_to(raw[segment])<station:
   walked+=(raw[(segment+1)%raw.size()] as Vector2).distance_to(raw[segment]);segment+=1
  var a: Vector2=raw[segment];var b: Vector2=raw[(segment+1)%raw.size()]
  out.append(a.lerp(b,clampf((station-walked)/maxf(.001,a.distance_to(b)),0,1)))
 return out
static func _street_line(course: String,spacing:=2.0) -> Array[Vector2]:
 var source: Array=RAW[clean_course(course)]
 var raw: Array=[]
 for i in source.size():
  var at: Vector2=source[i]
  if not raw.is_empty() and at.distance_to(raw.back())<7.0:continue
  raw.append(at)
 # OSM's short zigzags are driveway details, not useful racing corners.
 for _pass in 3:
  var kept: Array=[]
  for i in raw.size():
   var before: Vector2=raw[posmod(i-1,raw.size())];var at: Vector2=raw[i];var after: Vector2=raw[(i+1)%raw.size()]
   if i!=0 and Geometry2D.get_closest_point_to_segment(at,before,after).distance_to(at)<1.7:continue
   kept.append(at)
  raw=kept
 var rounded: Array=[]
 for i in raw.size():
  var before: Vector2=raw[posmod(i-1,raw.size())];var at: Vector2=raw[i];var after: Vector2=raw[(i+1)%raw.size()]
  var incoming: Vector2=(at-before).normalized();var outgoing: Vector2=(after-at).normalized()
  var angle:=acos(clampf(incoming.dot(outgoing),-1,1))
  var half:=angle*.5
  # Quadratic corners have tighter midpoint curvature than circular arcs.
  # Budget the approach length for their actual curvature, including the
  # acute Field/Vardry junction, so the inside driving lane stays open.
  var cut:=minf(80.0,20.0*sin(half)/maxf(.025,cos(half)*cos(half)))
  cut=minf(cut,minf(before.distance_to(at),at.distance_to(after))*.43)
  if angle<.035 or cut<.3:rounded.append(at);continue
  var entry:=at-incoming*cut;var exit:=at+outgoing*cut
  var steps:=maxi(3,ceili((entry.distance_to(at)+exit.distance_to(at))/1.5))
  for j in range(steps+1):
   var t:=float(j)/steps
   rounded.append(entry*(1-t)*(1-t)+at*2*(1-t)*t+exit*t*t)
 var dense:=_uniform(rounded,spacing)
 var best:=0;var distance:=INF
 for i in dense.size():
  var d:=dense[i].distance_squared_to(source[0])
  if d<distance:distance=d;best=i
 var result: Array[Vector2]=[]
 for i in dense.size():result.append(dense[(best+i)%dense.size()])
 return result
static func centerline(course: String,spacing:=2.0) -> Array[Vector2]:
 var id:=clean_course(course);var street:=_street_line(id,1.0)
 var curved: Array[Vector2]=[];var station:=0.0
 for i in street.size():
  var tangent: Vector2=(street[(i+1)%street.size()]-street[posmod(i-1,street.size())]).normalized()
  var offset:=0.0
  for sector: Dictionary in SEQUENCES[id]:
   var t:=clampf((station-float(sector.start))/float(sector.span),0,1)
   # sin(2t) sin(t)^2 has a peak of 3 sqrt(3)/8; sweep is the actual metres.
   offset+=float(sector.sweep)*sin(TAU*t)*pow(sin(PI*t),2)/.6495190528
  curved.append(street[i]+Vector2(tangent.y,-tangent.x)*offset)
  station+=street[i].distance_to(street[(i+1)%street.size()])
 return _uniform(curved,spacing)
static func corner_sequences(course: String,points: Array[Vector3],cumulative: Array[float],total: float) -> Array[Dictionary]:
 var id:=clean_course(course);var street:=_street_line(id,1.0);var out: Array[Dictionary]=[]
 if points.size()<20 or total<=0:return out
 var base_length:=length(street)
 for sector: Dictionary in SEQUENCES[id]:
  var stations: Array[float]=[]
  for distance: float in [float(sector.start),float(sector.start)+float(sector.span)]:
   var anchor: Vector2=street[clampi(roundi(distance/base_length*street.size()),0,street.size()-1)]
   var nearest:=INF;var chosen:=0
   for i in points.size():
    var gap:=Vector2(points[i].x,points[i].z).distance_squared_to(anchor)
    if gap<nearest:nearest=gap;chosen=i
   stations.append(cumulative[chosen])
  out.append({"name":sector.name,"start":stations[0],"span":fposmod(stations[1]-stations[0],total),"turn":signf(float(sector.sweep))})
 return out
static func sampled(course: String) -> Array[Vector2]:
 return _uniform(centerline(course),SPACING)
static func feature_indices(count: int,course: String) -> Array[Dictionary]:
 # Optional acceleration lines leave room for an overtake or a supply detour.
 var result: Array[Dictionary]=[]
 var fractions: Array={"unity":[.23,.69],"downtown":[.16,.61],"falls":[.35,.78]}.get(clean_course(course),[.22,.67])
 for i in fractions.size():result.append({"gate":clampi(roundi(count*float(fractions[i])),2,maxi(2,count-3)),"kind":"boost","lane":-2.6 if i%2==0 else 2.6})
 var kickers: Array={"unity":[.18,.78],"downtown":[.44,.77],"falls":[.53,.80]}[clean_course(course)]
 for i in kickers.size():result.append({"gate":clampi(roundi(count*float(kickers[i])),2,maxi(2,count-3)),"kind":"jump","lane":2.6 if i%2==0 else -2.6})
 return result

static func sections(course: String) -> Array:
 return {"unity":["Bridge turn","Riverbank esses","Reedy weave","Park return"],"downtown":["Main Street chicane","McBee esses","River Street carve","Peace Center sweep"],"falls":["Ballpark weave","District 356 esses","Augusta turn","West End finish"]}[clean_course(course)]

static func section(course: String,fraction: float) -> String:
 return sections(course)[clampi(floori(fposmod(fraction,1.0)*4),0,3)]

static func skill_cuts(course: String,points: Array[Vector3],cumulative: Array[float],total: float) -> Array[Dictionary]:
 # Real inside lines on the existing road: the tighter arc saves distance,
 # while the broad outside lane remains level and forgiving. No invisible
 # gate skip, boost award, off-road collision lease or forced jump is needed.
 var out: Array[Dictionary]=[]
 if points.size()<20 or total<=0:return out
 for anchor: Dictionary in TURN_ANCHORS[clean_course(course)]:
  var chosen:=0;var nearest:=INF
  for i in points.size():
   var distance:=Vector2(points[i].x,points[i].z).distance_squared_to(anchor.at)
   if distance<nearest:nearest=distance;chosen=i
  var before:=points[chosen]-points[posmod(chosen-7,points.size())]
  var after:=points[(chosen+7)%points.size()]-points[chosen]
  before.y=0;after.y=0
  var bend:=before.normalized().signed_angle_to(after.normalized(),Vector3.UP)
  if absf(bend)<.35:continue
  out.append({"name":anchor.name,"start":fposmod(float(cumulative[chosen])-22.0,total),"span":44.0,"lane":-signf(bend)*3.15,"turn":bend})
 return out

static func riding_lanes(course: String,points: Array[Vector3],cumulative: Array[float],length: float) -> Array:
 var result: Array=[]
 var seeds: Array={"unity":[.18,.53,.78],"downtown":[.16,.44,.77],"falls":[.22,.53,.80]}.get(course,[])
 for n in seeds.size():
  var best:=-1;var cost:=INF
  for i in points.size():
   var fraction: float=float(cumulative[i])/length
   var distance:=absf(fraction-float(seeds[n]))
   if distance>.075:continue
   var before:=points[i]-points[posmod(i-6,points.size())]
   var after:=points[(i+6)%points.size()]-points[i]
   before.y=0;after.y=0
   var bend:=absf(before.normalized().signed_angle_to(after.normalized(),Vector3.UP))
   var candidate:=distance+bend*.8
   if candidate<cost:cost=candidate;best=i
  if best>=0:
   result.append({"start":float(cumulative[best]),"span":30.0 if course=="unity" else 34.0,"lane":3.2 if n%2==0 else -3.2,"half_width":2.5,"height":1.35 if n%2==0 else 1.6,"name":"River roller" if course=="unity" else "Stadium hop"})
 return result

# An elevation rhythm rather than a repeated sawtooth: broad climb, linked
# roller, then a shorter approach. Zero slope at each end keeps seams smooth.
static func hill_height(course: String,fraction: float) -> float:
 var hills: Array={
  "unity":[[.12,.15,3.4],[.43,.18,4.2],[.76,.14,3.1]],
  "downtown":[[.08,.18,3.1],[.40,.19,3.8],[.75,.16,2.8]],
  "falls":[[.12,.20,3.0],[.43,.22,3.6],[.76,.17,2.8]]
 }.get(clean_course(course),[])
 var height:=0.0
 for hill: Array in hills:
  var t:=clampf((fraction-float(hill[0]))/float(hill[1]),0,1)
  height+=float(hill[2])*pow(sin(PI*t),2)
 return height
