extends RefCounted
# Two authored city playgrounds; the entire kit is round-scoped and leaves the city intact.
static func rooftop(course: String,round_number: int) -> bool:
 return course=="downtown" or (course not in ["unity","downtown"] and round_number%2==0)
static func start_xz(round_number: int,course:="") -> Vector2:
 return Vector2(51,-87) if rooftop(course,round_number) else Vector2(-950,-455)
static func title(course: String,round_number: int) -> String:
 return "Downtown Rooftop Bounce" if rooftop(course,round_number) else "Unity Park Bounce Yard"
static func layout(center: Vector2,floor_y: float) -> Array:
 var out: Array=[{"at":Vector3(center.x,floor_y,center.y),"radius":12.0,"color":Color("64c9c3")}]
 # Broad landings, varied height and overlapping flight paths make movement useful.
 for i in 6:
  var angle:=i*TAU/6
  out.append({"at":Vector3(center.x+cos(angle)*21,floor_y+(.8 if i%2==0 else 3.2),center.y+sin(angle)*21),"radius":6.8,"color":Color("f7bc58") if i%2==0 else Color("b59cf0")})
 return out
