extends Node3D
# Somebody on the river ride (interact/river_ride.gd): where they are on the path and which place in the group is theirs.
# Place 0 is player 1. For the friends on this screen it also sits in their `river_ride`, so player.gd asks it what the
# pedals mean, just as it asks the ride itself for player 1.
const LEFT := -.62       # m from the middle of the path, both among the lanes of river_passing.gd
const RIGHT := .72
const ROW := 2.7         # m from one pair of bicycles to the next
const ABREAST := 1.1     # m between two bicycles that ride side by side
const PULL_UP := 1.55    # m: at the bridge player 1 stops beside Mary, the friends right behind the two of them
var ride: Node3D
var guide: Node3D        # Mary: the camera and the postcard ask every river ride for her
var rider: Node3D
var place := 0
var along := 0.          # m on the path
var away := 0.           # m from it
var pace := 0.           # m/s along it
var at := Vector2.INF    # where they were at the last look
var manual := 0.         # s in which they steer by themselves
var lane := 0.
var limit := INF
var riding := false
var _file := 0.          # s in which the path has room for one: this one stays behind the other
var _drop := 0.          # m

func look(course: RefCounted, dt: float, bikes: Array):
	var here := Vector2(rider.position.x,rider.position.z)
	var now: float = course.curve.get_closest_offset(here)
	pace = maxf(0.,(now-along)/maxf(.001,dt)) if at.is_finite() else 0.
	at = here
	along = now
	away = here.distance_to(course.at(now))
	_file = maxf(0.,_file-dt)
	_drop = move_toward(_drop,ROW if _file>0. else 0.,dt*(2.4 if _file>0. else 1.))
	# In the seat of a friend's trishaw one rides along just as well.
	var driver = rider.carried_by
	riding = (rider.mode in bikes and not rider.parked) or (is_instance_valid(driver) and driver.mode in bikes)

func home() -> float:
	return RIGHT if place%2 else LEFT

# How far behind the front of the group this place is.
func back() -> float:
	return place/2*ROW+_drop

# 0 on the way, 1 where the ride ends.
func arrived(course: RefCounted) -> float:
	return smoothstep(course.length-9.,course.length-3.,along)

# Two people wide where there is room, one behind the other where somebody comes the other way.
func keep_clear(partner: Node3D):
	if absf(lane-partner.lane)<ABREAST: _file = 1.6

func pedal(throttle: float, steer: float, dt: float) -> Vector2:
	return ride.assist(self,throttle,steer,dt)

func hold_bus(bus: Node3D) -> bool:
	return ride.hold_bus(bus)
