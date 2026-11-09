extends RefCounted
# Cup-only controls. No road magnet, velocity redirection or position correction:
# input still steers the ordinary CharacterBody through the real road collision.
const GRIP := 19.5
static func stick(value: float) -> float:
 return signf(value)*pow(clampf(absf(value),0,1),1.35)
static func grip(turn_degrees: float) -> float:
 # Sharp-turning skates/BMX retain an advantage; heavy/fast rides retain theirs.
 return GRIP*sqrt(clampf(turn_degrees/150.0,.75,1.35))
static func turn_rate(turn_degrees: float,speed: float,throttle: float,on_floor: bool) -> float:
 var pace:=absf(speed)
 var low_speed:=deg_to_rad(turn_degrees)*clampf(pace/2.0,0,1)
 var control:=grip(turn_degrees)*(1.12 if throttle*speed<-.1 else 1.0)
 var rate:=minf(low_speed,control/maxf(pace,1.0))
 return rate*(1.0 if on_floor else .76)
static func corner_speed(turn_degrees: float,curvature: float) -> float:
 return sqrt(grip(turn_degrees)*.74/maxf(absf(curvature),.001))
