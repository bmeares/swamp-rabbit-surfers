extends RefCounted
# Cup-only controls. No road magnet, velocity redirection or position correction:
# input still steers the ordinary CharacterBody through the real road collision.
# The kart model (racing_kart.gd) uses turn_rate for its gripping yaw.
const GRIP := 25.0 # arcade cornering grip, m/s² (b93: powered-up speeds on 12 m streets)
const SENSITIVITY_DEFAULT := .6
static func stick(value: float) -> float:
 return signf(value)*pow(clampf(absf(value),0,1),1.35)
## The player's turn-sensitivity preference shapes the stick's centre response
## (higher = livelier small tilts) but full deflection is always full lock, as
## on the keyboard.
static func sensitivity(value: float,preference: float) -> float:
 var exponent:=clampf(SENSITIVITY_DEFAULT/maxf(preference,.05),.4,2.5)
 return signf(value)*pow(clampf(absf(value),0,1),exponent)
static func grip(turn_degrees: float) -> float:
 # Sharp-turning skates/BMX retain an advantage; heavy/fast rides retain theirs.
 return GRIP*sqrt(clampf(turn_degrees/150.0,.75,1.35))
static func turn_rate(turn_degrees: float,speed: float,throttle: float,on_floor: bool) -> float:
 var pace:=absf(speed)
 var low_speed:=deg_to_rad(turn_degrees)*clampf(pace/2.0,0,1)
 var control:=grip(turn_degrees)*(1.12 if throttle*speed<-.1 else 1.0)
 var rate:=minf(low_speed,control/maxf(pace,1.0))
 return rate*(1.0 if on_floor else .76)
