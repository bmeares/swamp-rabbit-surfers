extends RefCounted
# Authored from the existing world.json street/trail centre lines. Coordinates
# remain in the game's real Greenville frame; there are no floating oval roads.
const LAPS := 2
const SPACING := 22.0
const MAX_GATES := 96
const COURSES := ["unity","downtown","falls"]
const TITLES := {"unity":"Unity River Circuit","downtown":"Main Street Circuit","falls":"West End Ballpark Circuit"}
const LANDMARKS := {"unity":["Unity Park bridges","Honor Tower","Reedy River"],"downtown":["Main Street","Peace Center","River Street","McBee Avenue"],"falls":["Fluor Field","District 356","South Main Street","Augusta Street"]}
const WIDTHS := {"unity":6.2,"downtown":8.0,"falls":8.0}
const RAW := {
 "unity":[Vector2(-947.5,-492.4), Vector2(-927.4,-484.7), Vector2(-906.8,-480.1), Vector2(-887.4,-478.3), Vector2(-866.5,-477.8), Vector2(-843.8,-475.0), Vector2(-830.3,-499.3), Vector2(-838.5,-504.0), Vector2(-845.2,-510.6), Vector2(-850.3,-518.7), Vector2(-854.4,-536.4), Vector2(-859.4,-543.2), Vector2(-866.2,-548.2), Vector2(-882.1,-553.3), Vector2(-893.9,-558.7), Vector2(-899.6,-562.3), Vector2(-909.9,-570.9), Vector2(-918.2,-581.5), Vector2(-938.9,-616.9), Vector2(-947.2,-627.6), Vector2(-961.3,-643.0), Vector2(-976.9,-656.8), Vector2(-983.4,-661.7), Vector2(-1040.0,-699.4), Vector2(-1067.4,-719.5), Vector2(-1093.5,-741.2), Vector2(-1108.1,-754.7), Vector2(-1141.9,-789.5), Vector2(-1152.2,-798.8), Vector2(-1177.7,-768.8), Vector2(-1174.5,-762.7), Vector2(-1166.7,-751.1), Vector2(-1155.9,-738.9), Vector2(-1142.1,-726.2), Vector2(-1117.2,-708.7), Vector2(-1102.0,-696.3), Vector2(-1058.1,-654.5), Vector2(-1053.1,-648.6), Vector2(-1044.5,-635.7), Vector2(-1038.2,-621.5), Vector2(-1035.9,-614.1), Vector2(-1030.6,-589.5), Vector2(-1023.2,-568.7), Vector2(-1016.4,-555.9), Vector2(-1008.2,-543.1), Vector2(-994.6,-526.1), Vector2(-984.5,-516.5), Vector2(-972.8,-507.3), Vector2(-953.9,-495.5)],
 "downtown":[Vector2(96.3,-320.3), Vector2(149.2,-461.6), Vector2(-34.7,-532.5), Vector2(-41.6,-526.2), Vector2(-46.7,-519.1), Vector2(-85.3,-425.1), Vector2(-101.9,-391.3), Vector2(-106.6,-386.0), Vector2(-145.2,-350.8), Vector2(-123.4,-323.9), Vector2(-105.7,-304.8), Vector2(-91.9,-296.2), Vector2(-77.8,-289.4), Vector2(-57.4,-281.4), Vector2(-56.0,-285.3), Vector2(-26.2,-273.8), Vector2(21.8,-258.1), Vector2(66.9,-241.8)],
 "falls":[Vector2(-556.3,420.8), Vector2(-609.7,432.1), Vector2(-680.6,450.7), Vector2(-689.1,454.9), Vector2(-727.0,472.1), Vector2(-766.4,458.1), Vector2(-762.3,450.8), Vector2(-722.8,379.7), Vector2(-716.2,368.6), Vector2(-751.3,262.6), Vector2(-371.0,133.4), Vector2(-332.8,119.7), Vector2(-282.2,103.1), Vector2(-283.4,108.4), Vector2(-287.8,115.2), Vector2(-350.3,186.5), Vector2(-371.9,213.0), Vector2(-406.9,260.5), Vector2(-421.9,282.5), Vector2(-436.5,306.2), Vector2(-457.6,343.8), Vector2(-474.2,376.4), Vector2(-479.7,390.4), Vector2(-487.7,404.4), Vector2(-489.3,413.6), Vector2(-496.4,413.6), Vector2(-524.2,417.2), Vector2(-531.4,416.7)],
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
static func sampled(course: String) -> Array[Vector2]:
 var raw: Array=RAW[clean_course(course)]
 var out: Array[Vector2]=[]
 for i in raw.size():
  var a: Vector2=raw[i];var b: Vector2=raw[(i+1)%raw.size()]
  var steps:=maxi(1,ceili(a.distance_to(b)/SPACING))
  for j in steps: out.append(a.lerp(b,float(j)/steps))
 return out
static func feature_indices(count: int,course: String) -> Array[Dictionary]:
 # Alternating short boosts, elastic hop pads and an optional raised line.
 # Features are separated by at least ~90m rather than filling every corner.
 var fractions: Array=[.14,.31,.49,.68,.84]
 var result: Array[Dictionary]=[]
 for i in fractions.size():
  var kind: String=["boost","bounce","roof","boost","bounce"][i]
  if course=="unity" and kind=="roof":kind="boost"
  result.append({"gate":clampi(roundi(count*fractions[i]),2,maxi(2,count-3)),"kind":kind})
 return result
