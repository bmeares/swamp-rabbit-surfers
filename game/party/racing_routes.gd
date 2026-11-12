extends RefCounted
# Authored from the existing world.json street/trail centre lines. Coordinates
# remain in the game's real Greenville frame; there are no floating oval roads.
const LAPS := 3 # default; see laps(course) — the shortest circuit runs four
const COURSE_LAPS := {"unity":3,"downtown":3,"falls":4}
# Corner rounding per circuit: the trail flows, Main Street turns square.
const ROUND := {"unity":20.0,"downtown":15.0,"falls":13.0}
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
 "downtown":[{"name":"McBee esses","start":183.0,"span":114.0,"sweep":-6.2},{"name":"Peace Center sweep","start":651.0,"span":102.0,"sweep":6.4},{"name":"Broad Street kink","start":540.0,"span":60.0,"sweep":3.6}],
 "falls":[{"name":"Ballpark weave","start":20.0,"span":88.0,"sweep":6.0},{"name":"District 356 esses","start":195.0,"span":112.0,"sweep":-6.8},{"name":"Augusta chicane","start":407.0,"span":68.0,"sweep":3.3}]
}
const RAW := {
 "unity":[Vector2(-947.5,-492.4), Vector2(-927.4,-484.7), Vector2(-906.8,-480.1), Vector2(-887.4,-478.3), Vector2(-866.5,-477.8), Vector2(-843.8,-475.0), Vector2(-830.3,-499.3), Vector2(-838.5,-504.0), Vector2(-845.2,-510.6), Vector2(-850.3,-518.7), Vector2(-854.4,-536.4), Vector2(-859.4,-543.2), Vector2(-866.2,-548.2), Vector2(-882.1,-553.3), Vector2(-893.9,-558.7), Vector2(-899.6,-562.3), Vector2(-909.9,-570.9), Vector2(-918.2,-581.5), Vector2(-938.9,-616.9), Vector2(-947.2,-627.6), Vector2(-961.3,-643.0), Vector2(-976.9,-656.8), Vector2(-983.4,-661.7), Vector2(-1040.0,-699.4), Vector2(-1067.4,-719.5), Vector2(-1093.5,-741.2), Vector2(-1108.1,-754.7), Vector2(-1141.9,-789.5), Vector2(-1152.2,-798.8), Vector2(-1177.7,-768.8), Vector2(-1174.5,-762.7), Vector2(-1166.7,-751.1), Vector2(-1155.9,-738.9), Vector2(-1142.1,-726.2), Vector2(-1117.2,-708.7), Vector2(-1102.0,-696.3), Vector2(-1058.1,-654.5), Vector2(-1053.1,-648.6), Vector2(-1044.5,-635.7), Vector2(-1038.2,-621.5), Vector2(-1035.9,-614.1), Vector2(-1030.6,-589.5), Vector2(-1023.2,-568.7), Vector2(-1016.4,-555.9), Vector2(-1008.2,-543.1), Vector2(-994.6,-526.1), Vector2(-984.5,-516.5), Vector2(-972.8,-507.3), Vector2(-953.9,-495.5)],
 "downtown":[Vector2(96.3,-320.3), Vector2(149.2,-461.6), Vector2(-34.7,-532.5), Vector2(-41.6,-526.2), Vector2(-46.7,-519.1), Vector2(-85.3,-425.1), Vector2(-101.9,-391.3), Vector2(-106.6,-386.0), Vector2(-145.2,-350.8), Vector2(-123.4,-323.9), Vector2(-105.7,-304.8), Vector2(-91.9,-296.2), Vector2(-77.8,-289.4), Vector2(-57.4,-281.4), Vector2(-56.0,-285.3), Vector2(-26.2,-273.8), Vector2(21.8,-258.1), Vector2(66.9,-241.8)],
 "falls":[Vector2(-556.3,420.8),Vector2(-609.7,432.1),Vector2(-680.6,450.7),Vector2(-689.1,454.9),Vector2(-727.0,472.1),Vector2(-680.7,487.0),Vector2(-641.7,502.1),Vector2(-627.4,508.3),Vector2(-576.8,532.9),Vector2(-548.2,547.9),Vector2(-499.4,573.9),Vector2(-486.9,580.0),Vector2(-487.9,505.0),Vector2(-489.4,464.1),Vector2(-492.4,447.7),Vector2(-492.1,430.8),Vector2(-489.3,413.6),Vector2(-511.3,415.6),Vector2(-531.4,416.7)],
}
static func clean_course(course: String) -> String: return course if course in COURSES else "unity"
static func laps(course: String) -> int: return int(COURSE_LAPS.get(clean_course(course),LAPS))
static func start_xz(course: String) -> Vector2: return RAW[clean_course(course)][0]
static func description(course: String) -> Dictionary:
 var id:=clean_course(course)
 return {"id":id,"name":TITLES[id],"landmarks":LANDMARKS[id].duplicate(),"width":WIDTHS[id],"laps":laps(id),"start":start_xz(id),"length":length(RAW[id])}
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
  var cut:=minf(80.0,float(ROUND[clean_course(course)])*sin(half)/maxf(.025,cos(half)*cos(half)))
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
# --- Circuit design (b93). Stations are metres along the planar centre line
# (centerline()); runtime converts them to fractions of the scored lap so the
# 3D length never shifts a set piece. Lateral offsets: + is LEFT of travel.
# pinch: the road narrows to 2*half metres (fences move in; never wider than 12).
# bank: the road tilts by `angle` degrees toward the bend's inside.
# pads: boost pads; kickers: full-width launch ramps; springs: lane springs.
# items: rows of three supply crates placed before decision points.
# roofs: rooftop runs (the high line), dressed as Greenville storefront blocks:
#   a ramp up (or none: a `gate` run is reachable only with Jump stacks >= gate,
#   or from a neighbouring roof), then [length, height, gap, side?] blocks at
#   storefront heights (6.4 / 8.8 / 11.2 m, a 9.5 m gate roof). Joined steps up get a
#   short roof ramp; gaps are level or downhill leaps (a side change leaps across the street), an
#   `awning` (metres from the run start) bounces street riders up beside the
#   run, and a missed leap just drops you onto the street.
# orbs: power orb lines [metres, lane, stack]; roof blocks add their own.
const DESIGN := {
 "unity":{
  "theme":"Flowing park sweepers, a bridge kicker, the Honor Tower hairpin and the Pavilion rooftop run",
  "pinches":[],
  "banks":[{"start":86.0,"span":52.0,"angle":7.0}],
  "pads":[{"at":398.0,"lane":0.0},{"at":618.0,"lane":-2.6,"outside":true},{"at":866.0,"lane":-3.2},{"at":912.0,"lane":-3.2}],
  "kickers":[{"name":"Bridge kicker","at":56.0,"lift":5.8,"half":4.6}],
  "springs":[{"at":800.0,"lane":2.8}],
  "items":[244.0,546.0,820.0],
  "roofs":[
   {"name":"Pavilion roofs","start":836.0,"side":1.0,"ramp":26.0,"awning":24.0,"blocks":[[20.0,6.4,0.0],[18.0,8.8,9.0],[18.0,8.8,0.0,-1.0],[14.0,11.2,0.0,-1.0]]},
   {"name":"Riverbank lofts","start":150.0,"side":-1.0,"ramp":24.0,"blocks":[[20.0,6.4,0.0],[20.0,8.8,8.0],[20.0,6.4,0.0]]},
   {"name":"Honor Tower roof","start":520.0,"side":1.0,"ramp":0.0,"gate":2,"blocks":[[36.0,9.5,0.0]]},
   {"name":"Esses warehouses","start":700.0,"side":1.0,"ramp":20.0,"blocks":[[20.0,6.4,10.0],[20.0,6.4,0.0],[20.0,8.8,0.0]]}],
  "orbs":[[30.0,0.0,"speed"],[160.0,-2.0,"jump"],[300.0,2.0,"sprint"],[470.0,0.0,"speed"],[690.0,-2.0,"jump"],[790.0,2.0,"sprint"]],
  "rollers":[.20,.46,.80],
  "hills":[[.06,.16,3.6],[.43,.18,4.2],[.76,.14,3.1]]
 },
 "downtown":{
  "theme":"Main Street canyon: square corners, a boost straight and two rooftop runs",
  "pinches":[{"name":"Broad Street works","start":700.0,"span":34.0,"half":4.5}],
  "banks":[],
  "pads":[{"at":40.0,"lane":-3.2},{"at":86.0,"lane":-3.2},{"at":838.0,"lane":0.0},{"at":618.0,"lane":0.0},{"at":420.0,"lane":3.2}],
  "kickers":[],
  "springs":[{"at":760.0,"lane":3.0},{"at":250.0,"lane":-3.0}],
  "items":[300.0,500.0,800.0],
  "roofs":[
   {"name":"Main Street rooftops","start":30.0,"side":1.0,"ramp":26.0,"awning":16.0,"blocks":[[16.0,6.4,0.0],[16.0,8.8,12.0],[16.0,8.8,0.0,-1.0],[14.0,11.2,0.0,-1.0]]},
   {"name":"Peace Center terraces","start":384.0,"side":-1.0,"ramp":24.0,"awning":18.0,"blocks":[[18.0,6.4,0.0],[18.0,8.8,8.0],[18.0,8.8,0.0],[16.0,6.4,0.0]]},
   {"name":"McBee high roof","start":228.0,"side":1.0,"ramp":0.0,"gate":2,"blocks":[[28.0,9.5,0.0]]},
   {"name":"Broad Street roofs","start":595.0,"side":1.0,"ramp":20.0,"blocks":[[16.0,6.4,8.0],[16.0,6.4,0.0]]}],
  "orbs":[[120.0,0.0,"speed"],[230.0,2.0,"sprint"],[480.0,0.0,"jump"],[640.0,-2.0,"speed"],[770.0,0.0,"sprint"]],
  "rollers":[],
  "hills":[[.08,.18,3.1],[.40,.19,3.8],[.75,.16,2.8]]
 },
 "falls":{
  "theme":"Big climbs: the Markley climb, the 40 ft Liberty terraces and a banked downhill carousel",
  "pinches":[],
  "banks":[{"start":348.0,"span":66.0,"angle":11.0}],
  "pads":[{"at":250.0,"lane":3.2},{"at":172.0,"lane":-2.4,"outside":true},{"at":578.0,"lane":2.6}],
  "kickers":[],
  "springs":[{"at":150.0,"lane":0.0,"inside":true}],
  "items":[46.0,310.0,498.0],
  "roofs":[
   {"name":"Liberty terraces","start":196.0,"side":-1.0,"ramp":30.0,"awning":28.0,"blocks":[[16.0,8.8,0.0],[16.0,11.2,8.0],[16.0,8.8,8.0],[16.0,6.4,0.0],[14.0,6.4,0.0]]},
   {"name":"Markley climb","start":18.0,"side":1.0,"ramp":24.0,"blocks":[[18.0,6.4,0.0],[18.0,8.8,10.0],[16.0,8.8,0.0,-1.0]]},
   {"name":"Augusta high roof","start":462.0,"side":1.0,"ramp":0.0,"gate":2,"blocks":[[30.0,9.5,0.0]]}],
  "orbs":[[30.0,0.0,"speed"],[340.0,0.0,"sprint"],[420.0,-2.0,"jump"],[530.0,2.0,"speed"]],
  "rollers":[.06,.55],
  "hills":[[-.02,.52,7.5],[.66,.30,4.0]]
 }
}
const STEP_RAMP:=8.0              # metres of roof ramp between a block and a taller joined one
const ROOF_INNER:=.8              # roof lanes run from this offset ...
const ROOF_OUTER:=9.2             # ... to this one: an 8.4 m running lane; the road widens to match
const ROOF_WIDEN_EASE:=12.0       # metres over which the road widens before a run and narrows after
const ROOF_ORB_LIFT:=1.1
static var _planar_lengths: Dictionary={}

static func design(course: String) -> Dictionary:return DESIGN[clean_course(course)]
static func planar_length(course: String) -> float:
 var id:=clean_course(course)
 if not _planar_lengths.has(id):_planar_lengths[id]=length(centerline(id))
 return float(_planar_lengths[id])
## Design metres -> fraction of the lap.
static func fraction(course: String,metres: float) -> float:return fposmod(metres/maxf(1.0,planar_length(course)),1.0)

## Smooth 0..1 weight of a [start, start+span] window at `fraction_value`, with
## `ease` metres of ramp at both ends (so fences and banks never kink).
static func window(course: String,fraction_value: float,start: float,span: float,ease: float) -> float:
 var total:=planar_length(course)
 var at:=fposmod(fraction_value*total-start,total)
 if at>span:return 0.0
 var edge:=minf(at,span-at)
 return smoothstep(0.0,maxf(.01,ease),edge)

## Road half width at a lap fraction (pinch points only ever narrow it).
static func half_width(course: String,fraction_value: float,full: float) -> float:
 var half:=full*.5
 for pinch: Dictionary in design(course).pinches:
  half=minf(half,lerpf(full*.5,float(pinch.half),window(course,fraction_value,float(pinch.start),float(pinch.span),10.0)))
 # Rooftop runs: the whole run (gaps included) gets a wide road, both sides,
 # so roof lanes are 8.4 m and a missed leap always lands on street.
 for run: Dictionary in design(course).get("roofs",[]):
  var extent:=run_length(run)
  var weight:=window(course,fraction_value,float(run.start)-ROOF_WIDEN_EASE,extent+ROOF_WIDEN_EASE*2.0,ROOF_WIDEN_EASE)
  half=maxf(half,lerpf(full*.5,ROOF_OUTER,weight))
 return half

## Planar metres a roof run occupies (ramp, blocks and gaps).
static func run_length(run: Dictionary) -> float:
 var total:=float(run.ramp)
 for block: Array in run.blocks:total+=float(block[0])+float(block[2])
 return total

## Bank in radians (+ lowers the left side) at a lap fraction; `turn` is the
## local bend sign (+ = left) so the inside edge is always the low one.
static func bank(course: String,fraction_value: float,turn: float) -> float:
 var angle:=0.0
 for row: Dictionary in design(course).banks:
  angle=maxf(angle,deg_to_rad(float(row.angle))*window(course,fraction_value,float(row.start),float(row.span),14.0))
 return angle*signf(turn)

static func feature_indices(count: int,course: String) -> Array[Dictionary]:
 # Boost pads, full-width kickers and lane springs at authored stations. `gate`
 # remains for older readers; `fraction` is what places them.
 var result: Array[Dictionary]=[]
 var plan:=design(course)
 for pad: Dictionary in plan.pads:result.append({"kind":"boost","fraction":fraction(course,float(pad.at)),"lane":float(pad.lane),"half":1.9})
 for kicker: Dictionary in plan.kickers:result.append({"kind":"kicker","fraction":fraction(course,float(kicker.at)),"lane":0.0,"half":float(kicker.half),"lift":float(kicker.lift),"name":str(kicker.name)})
 for spring: Dictionary in plan.springs:result.append({"kind":"jump","fraction":fraction(course,float(spring.at)),"lane":float(spring.lane),"half":1.6,"inside":bool(spring.get("inside",false))})
 # Rooftop boost strips: every roof block pays the high line back.
 var total_m:=planar_length(course)
 for element: Dictionary in roof_elements(course,total_m):
  if element.kind!="block":continue
  var lane: float=float(element.side)*((ROOF_INNER+ROOF_OUTER)*.5)
  result.append({"kind":"boost","fraction":fposmod((float(element.start)+float(element.span)*.4)/total_m,1.0),"lane":lane,"half":2.2,"roof":true})
 # Awnings: a street-side bounce up onto the run's first tall block.
 for run: Dictionary in plan.get("roofs",[]):
  if not run.has("awning"):continue
  var tallest:=0.0
  for block: Array in run.blocks:tallest=maxf(tallest,float(block[1]))
  var lift:=sqrt(2.0*9.8*(minf(tallest,9.5)+2.2))
  result.append({"kind":"kicker","fraction":fraction(course,float(run.start)+float(run.ramp)+float(run.awning)),"lane":-float(run.side)*1.4,"half":1.3,"lift":lift,"name":"Awning","awning":true,"side":float(run.side)})
 for feature: Dictionary in result:feature.gate=clampi(roundi(count*float(feature.fraction)),0,maxi(0,count-1))
 return result

static func sections(course: String) -> Array:
 return {"unity":["Bridge kicker","Riverbank esses","Honor Tower hairpin","Pavilion roofs"],"downtown":["Main Street rooftops","McBee esses","Peace Center terraces","Broad Street"],"falls":["Hilltop kicker","Reid Street hairpin","Liberty terraces","Carousel"]}[clean_course(course)]

static func section(course: String,at: float) -> String:
 return sections(course)[clampi(floori(fposmod(at,1.0)*4),0,3)]

## Rooftop runs as landmark data (HUD "landmark ahead", signs): start/span in
## scored metres, `lane` the roof lane's centre offset (+ left), `side` +1/-1.
static func skill_cuts(course: String,points: Array[Vector3],cumulative: Array[float],total: float) -> Array[Dictionary]:
 var out: Array[Dictionary]=[]
 if points.size()<20 or total<=0:return out
 var elements:=roof_elements(course,total)
 for run_index in design(course).get("roofs",[]).size():
  var first:={};var last:={}
  for element: Dictionary in elements:
   if int(element.run)!=run_index:continue
   if first.is_empty():first=element
   last=element
  if first.is_empty():continue
  var side:=float(first.side)
  out.append({"name":str(first.name),"start":float(first.start),"span":float(last.start)+float(last.span)-float(first.start),"side":side,"gate":int(first.get("gate",0)),"lane":side*((ROOF_INNER+ROOF_OUTER)*.5),"turn":_bend(points,cumulative,total,float(first.start),float(last.start)+float(last.span))})
 return out

static func _bend(points: Array[Vector3],cumulative: Array[float],total: float,from: float,to: float) -> float:
 var a:=_heading(points,cumulative,total,from);var b:=_heading(points,cumulative,total,to)
 var sum:=0.0;var step:=4.0;var at:=from;var previous:=a
 while at<to:
  at+=step;var next:=_heading(points,cumulative,total,at);sum+=previous.signed_angle_to(next,Vector3.UP);previous=next
 return sum

static func _heading(points: Array[Vector3],cumulative: Array[float],total: float,station: float) -> Vector3:
 var wrapped:=fposmod(station,total);var i:=cumulative.bsearch(wrapped)-1
 i=clampi(i,0,points.size()-1)
 var d:=points[(i+2)%points.size()]-points[posmod(i-1,points.size())];d.y=0
 return d.normalized() if d.length_squared()>.0001 else Vector3.FORWARD

## Rooftop runs in scored metres: each element is a ramp or a block on one side
## of the road: {kind, start, span, side, h0, h1, run, name}. Gaps are street.
static func roof_elements(course: String,total: float) -> Array[Dictionary]:
 var out: Array[Dictionary]=[]
 var scale:=total/maxf(1.0,planar_length(course))
 for run_index in design(course).get("roofs",[]).size():
  var run: Dictionary=design(course).roofs[run_index]
  var at:=fraction(course,float(run.start))*total;var side:=float(run.side)
  var first: Array=run.blocks[0];var gate:=int(run.get("gate",0))
  if float(run.ramp)>0.0:
   out.append({"kind":"ramp","start":at,"span":float(run.ramp)*scale,"side":side,"h0":0.0,"h1":float(first[1]),"run":run_index,"name":str(run.name),"gate":gate})
   at+=float(run.ramp)*scale
  for b in run.blocks.size():
   var block: Array=run.blocks[b]
   var block_side:=float(block[3]) if block.size()>3 else side
   var length:=float(block[0])
   # A step up to a joined, taller neighbour is a short roof ramp (stairs you
   # can roll up at speed); leaps across gaps are level or downhill.
   var next: Array=run.blocks[b+1] if b+1<run.blocks.size() else []
   var stair:=not next.is_empty() and float(block[2])<.01 and float(next[1])>float(block[1])+.05
   if stair:length-=STEP_RAMP
   out.append({"kind":"block","start":at,"span":length*scale,"side":block_side,"h0":float(block[1]),"h1":float(block[1]),"run":run_index,"name":str(run.name),"gate":gate})
   at+=length*scale
   if stair:
    out.append({"kind":"ramp","start":at,"span":STEP_RAMP*scale,"side":block_side,"h0":float(block[1]),"h1":float(next[1]),"run":run_index,"name":str(run.name),"gate":gate})
    at+=STEP_RAMP*scale
   at+=float(block[2])*scale
 return out

## Power orb placements: [station (scored m), lane, height above road, kind, roof].
static func orbs(course: String,total: float) -> Array:
 var out: Array=[]
 var scale:=total/maxf(1.0,planar_length(course))
 for row: Array in design(course).get("orbs",[]):
  for k in 3:out.append([fraction(course,float(row[0]))*total+k*4.0*scale,float(row[1]),.9,str(row[2]),false])
 var kinds:=["jump","speed","sprint"]
 for element: Dictionary in roof_elements(course,total):
  if element.kind!="block":continue
  var lane: float=float(element.side)*((ROOF_INNER+ROOF_OUTER)*.5)
  out.append([float(element.start)+float(element.span)*.5,lane,float(element.h1)+ROOF_ORB_LIFT,kinds[out.size()%3],true])
 return out

## Bonus rings hang over the gaps between roofs (boost for clearing them).
static func rings(course: String,total: float) -> Array:
 var out: Array=[]
 var elements:=roof_elements(course,total)
 for i in range(1,elements.size()):
  var before: Dictionary=elements[i-1];var after: Dictionary=elements[i]
  if before.kind!="block" or after.kind!="block" or int(before.run)!=int(after.run):continue
  var gap:=float(after.start)-(float(before.start)+float(before.span))
  if gap<1.0:continue
  # A side change puts the ring over the street the leap crosses.
  var reach_lane: float=(ROOF_INNER+ROOF_OUTER)*.5
  var lane: float=(float(before.side)+float(after.side))*.5*reach_lane
  out.append([float(before.start)+float(before.span)+gap*.5,lane,maxf(float(before.h1),float(after.h1))+.8])
 return out

static func item_rows(course: String) -> Array:
 return design(course).items

static func riding_lanes(course: String,points: Array[Vector3],cumulative: Array[float],length: float) -> Array:
 var result: Array=[]
 var seeds: Array=design(course).get("rollers",[])
 var roofs:=roof_elements(course,length)
 for n in seeds.size():
  var best:=-1;var cost:=INF
  for i in points.size():
   var fraction_value: float=float(cumulative[i])/length
   var distance:=absf(fraction_value-float(seeds[n]))
   if distance>.075:continue
   # Rollers never sit under (or run into) a rooftop run.
   var clash:=false
   for element: Dictionary in roofs:
    if fposmod(float(cumulative[i])-float(element.start)+40.0,length)<float(element.span)+80.0:clash=true;break
   # ...nor in a pinch point or on a banked turn (full, flat width only).
   var f:=float(cumulative[i])/length
   for probe in 5:
    var g:=fposmod(f+float(probe)*9.0/length,1.0)
    if absf(half_width(course,g,WIDTHS[clean_course(course)])-WIDTHS[clean_course(course)]*.5)>.01 or absf(bank(course,g,1.0))>.001:clash=true
   if clash:continue
   var before:=points[i]-points[posmod(i-6,points.size())]
   var after:=points[(i+6)%points.size()]-points[i]
   before.y=0;after.y=0
   var bend:=absf(before.normalized().signed_angle_to(after.normalized(),Vector3.UP))
   var candidate:=distance+bend*.8
   if candidate<cost:cost=candidate;best=i
  if best>=0:
   result.append({"start":float(cumulative[best]),"span":30.0 if course=="unity" else 34.0,"lane":3.2 if n%2==0 else -3.2,"half_width":2.5,"height":1.35 if n%2==0 else 1.6,"name":"River roller" if course=="unity" else "Stadium hop"})
 return result

# An elevation rhythm per circuit. Zero slope at each end keeps seams smooth.
static func hill_height(course: String,fraction_value: float) -> float:
 var height:=0.0
 for hill: Array in design(course).hills:
  var t:=clampf((fraction_value-float(hill[0]))/float(hill[1]),0,1)
  height+=float(hill[2])*pow(sin(PI*t),2)
 return height
