extends RefCounted
# Two authored city playgrounds; the entire kit is round-scoped and leaves the city intact.
static func rooftop(course: String,round_number: int) -> bool:
 return course=="downtown" or (course not in ["unity","downtown"] and round_number%2==0)
static func start_xz(round_number: int,course:="") -> Vector2:
 return Vector2(51,-87) if rooftop(course,round_number) else Vector2(-950,-455)
static func title(course: String,round_number: int) -> String:
 return "Downtown Rooftop Bounce" if rooftop(course,round_number) else "Unity Park Bounce Yard"
static func central_radius(course:="unity",round_number:=1) -> float:
 return 12.0
static func extent(course:="unity",round_number:=1) -> float:
 return 27.8 if rooftop(course,round_number) else 44.6
static func layout(center: Vector2,floor_y: float,course:="unity",round_number:=1) -> Array:
 var city_roof:=rooftop(course,round_number)
 var out: Array=[{"at":Vector3(center.x,floor_y,center.y),"radius":central_radius(course,round_number),"color":Color("64c9c3")}]
 # Broad landings, varied height and overlapping flight paths make movement useful.
 for i in 6:
  var angle:=i*TAU/6
  var orbit:=21.0 if city_roof else 22.0
  out.append({"at":Vector3(center.x+cos(angle)*orbit,floor_y+(.8 if i%2==0 else 2.2),center.y+sin(angle)*orbit),"radius":6.8 if city_roof else 7.6,"color":Color("f7bc58") if i%2==0 else Color("b59cf0")})
 if not city_roof:
  # Stagger the outer islands so each has two nearby inner landings. A full
  # ordinary trampoline launch reaches either neighbour even without air hops.
  for i in 6:
   var angle:=(float(i)+.5)*TAU/6
   out.append({"at":Vector3(center.x+cos(angle)*37,floor_y+(1.8 if i%2==0 else 3.0),center.y+sin(angle)*37),"radius":7.6,"color":Color("8ddaa1") if i%2==0 else Color("eba3bb")})
 return out
