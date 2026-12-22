extends Node3D
## An unhurried Free Play outing. The route, company and pace are transient.
## Only the places reached together belong to the journal in this save.
const PROMPT = preload("res://ui/input_prompts.gd")
const Course = preload("res://interact/river_course.gd")
const Cyclist = preload("res://content/river_cyclist.gd")
const ID := "along_the_reedy"
const WHO := "mary_mcgowan"
const BIKES := ["bike","ebike","cargo_bike","bmx","trishaw"]
var course := Course.new()
var guide := Cyclist.new()
var passers := preload("res://interact/river_passing.gd").new()
var _offset := .72
var _crowd: Node
var tour: Node
var actor: Node3D
var rider: Node3D
var follow := true
var _manual := 0.
var _stop_at := INF
# Intersections with Greenlink 504/507, 502 and 506 in places.json.
const CROSSINGS := [Vector2(-192.28,-307.29),Vector2(-246.74,-393.11),Vector2(-295.63,-341.00)]
var _cross_s := PackedFloat32Array()
var _cross := -1
var _look := 0.
var s := 0.
var speed := 0.
var stage := 0
var stopped := 0.
var separated := 0.
var done := false
var closed := false
var distance := 0.
var _last_s := 0.
var _last_position := Vector2.INF
var _floor := {}
var _warned := false

static func available(main: Node) -> bool:
	return main.free_play() and not main.party_session and main.multiplayer.multiplayer_peer is OfflineMultiplayerPeer

func prepare(games: Node) -> bool:
	tour = games
	var main: Node = tour.ex.main
	var p: Node3D = main.me()
	if not available(main) or not p or not is_instance_valid(main.content.npcs.get(WHO)): return false
	if not course.build(main.wj): return false
	for at in CROSSINGS: _cross_s.append(course.curve.get_closest_offset(at))
	var here := Vector2(p.position.x,p.position.z)
	if here.distance_to(Course.START)>12.: return false
	if p.mode not in BIKES and not p.select_vehicle("bike"): return false
	add_child(guide)
	guide.build(main.content.npc_body(main.content.npc(WHO)))
	return true

func depart():
	var main: Node = tour.ex.main
	var p: Node3D = main.me()
	rider = p
	_crowd = get_node_or_null("/root/Crowd")
	p.river_ride = self
	_swap(main.content.npcs[WHO])
	var tangent := course.forward(0.)
	p.rotation.y = atan2(-tangent.x,-tangent.y)
	p.velocity = Vector3.ZERO
	p._cam_fresh = true
	p.reset_physics_interpolation()
	s = 4.7
	_place(0.,0.,p)
	guide.reset_physics_interpolation()
	tour.ex.show_toast("Mary McGowan","Up the Reedy","I’ll take the lead. Stop anywhere you like and I’ll wait for you.",4.6)
	var audio := get_node_or_null("/root/Audio")
	if audio: audio.play_event("bicycle_bell",guide.global_position)

func _swap(person: Node3D):
	if actor == person: return
	_restore()
	actor = person
	if is_instance_valid(actor):
		actor.set_meta("on_river_ride",true)
		actor.hide()

func _restore():
	if is_instance_valid(actor):
		actor.remove_meta("on_river_ride")
		actor.show()
	actor = null

func _detach():
	if is_instance_valid(rider) and rider.river_ride==self:
		rider.river_ride = null
	rider = null

func _exit_tree():
	_detach()
	_restore()

func leave():
	if closed: return
	closed = true
	_detach()
	hide()
	_restore()
	queue_free()

# Sample the greenway level instead of the cross street above it. Two
# contact points set the bike's pitch. Interpolate across curb-height seams.
func _sample(i: int) -> float:
	if not _floor.has(i):
		var q := course.lane(i*.65)
		_floor[i] = tour.ex.world.ground_y(q,true)
	return _floor[i]

func _height(pos: float) -> float:
	var u := pos/.65
	var n := floori(u)
	return lerpf(_sample(n),_sample(n+1),u-n)

func _place(dt: float, moved: float, p: Node3D):
	var lane := lerpf(passers.lead,.77,smoothstep(course.length-10.,course.length-5.,s))
	var shift := clampf((lane-_offset)*.31,-.31,.31)
	_offset += shift*moved
	var q := course.lane(s,_offset)
	var f := course.forward(s).rotated(shift*smoothstep(.05,2.5,speed))
	var a := _height(s-.67)
	var b := _height(s+.67)
	var ahead := Vector3(f.x,(b-a)/1.34,f.y)
	guide.global_transform = Transform3D(Basis.looking_at(ahead,Vector3.UP),
		Vector3(q.x,(a+b)*.5+.018,q.y))
	var local := guide.to_local(p.global_position)
	if stopped<.4: _look = 0.
	elif stopped>1. and _look==0.: _look = -.87 if local.x>=0. else .87
	var steer := -course.forward(s-1.).angle_to(course.forward(s+1.))* .68
	guide.ride(dt,moved,steer,_look,stopped)

# Only assist a rider who asked for help and is actually pedalling.
# Manual steering wins immediately. Never write the player's transform or
# bypass the regular slope, braking, turning and collision simulation.
func pedal(throttle: float, steer: float, dt: float) -> Vector2:
	var input := Vector2(throttle,steer)
	if closed or not is_instance_valid(rider): return input
	if done:
		if follow and throttle>.02 and absf(steer)<.02:
			rider.speed = 0.
			return Vector2.ZERO
		_detach()
		return input
	if not follow: return input
	_manual = .85 if absf(steer)>.015 or throttle<0. else maxf(0.,_manual-dt)
	if _manual>0. or throttle<=.01 or not _last_position.is_finite(): return input
	var here := Vector2(rider.position.x,rider.position.z)
	if here.distance_squared_to(course.at(_last_s))>4.*4.: return input
	var v := maxf(0.,rider.speed)
	var arrival := smoothstep(course.length-9.,course.length-3.,_last_s)
	var lane := lerpf(passers.center,-.81,arrival)
	var aim := course.lane(_last_s+clampf(1.72+.24*v,1.9,4.5),lane)
	var toward := here.direction_to(aim)
	var turn := wrapf(atan2(-toward.x,-toward.y)-rider.rotation.y,-PI,PI)
	if absf(turn)>1.65: return input
	var bend := absf(course.forward(_last_s).angle_to(course.forward(_last_s+6.)))
	var limit := lerpf(8.6,3.2,smoothstep(.14,1.06,maxf(bend,absf(turn))))
	# Leave room to pull up alongside a stopped guide. Ease off at the
	# crossing and the end of the ride, even if the pedals are held down.
	var room := minf(s-lerpf(2.55,.5,arrival),_stop_at-3.)-_last_s
	limit = minf(limit,sqrt(4.5*maxf(0.,course.length-.75-_last_s)))
	limit = minf(minf(limit,passers.bike_limit),sqrt(2.*6.8*maxf(0.,room)))
	var top: float = rider.MODES[rider.mode].speed
	input.x = minf(throttle,maxf(.054,limit/top))
	if v>limit and v>.04: rider.speed = move_toward(v,limit,dt*10.)
	if (room<=.06 or limit<.25) and v<.5:
		input.x = 0.
		rider.speed = 0.
	input.y = clampf(turn*3.9,-1.,1.)
	return input

func hold_bus(bus: Node3D) -> bool:
	if _cross<0 or closed or done: return false
	var delta: Vector2 = CROSSINGS[_cross]-Vector2(bus.position.x,bus.position.z)
	if delta.length_squared()>18.*18.: return false
	var direction := Vector2(-sin(bus.rotation.y),-cos(bus.rotation.y))
	return delta.dot(direction)>9. and absf(delta.cross(direction))<4.

func _crosswalk(along: float, away: float):
	_stop_at = INF
	_cross = -1
	if away>10. or done: return
	for i in _cross_s.size():
		var ahead := _cross_s[i]-along
		if ahead>31. or ahead< -9.: continue
		_cross = i
		# A bus may be boarding passengers right on the crossing. Let
		# it finish before leading a rider into the street.
		if s<_cross_s[i]-3. and ahead<25.:
			var at: Vector2 = CROSSINGS[i]
			for box in tour.ex.main.content.bus_footprints(at,4.):
				if at.distance_to(box[0])<=9.1:
					_stop_at = _cross_s[i]-8.8
					break
		break

func _physics_process(dt: float):
	if closed or not tour or not tour.ex: return
	var main: Node = tour.ex.main
	if not is_instance_valid(main) or not is_instance_valid(main.content) or not available(main):
		leave()
		return
	var p: Node3D = main.me()
	if not p: return
	if not done and p!=rider:
		tour.end_ride(true)
		return
	_swap(main.content.npcs.get(WHO))
	var here := Vector2(p.position.x,p.position.z)
	var gap := here.distance_to(course.at(s))
	var along := course.curve.get_closest_offset(here)
	var away := here.distance_to(course.at(along))
	if done and gap>32.:
		leave()
		return
	if gap>90. or p.mode=="plane" or (_last_position.is_finite() and here.distance_to(_last_position)>35.):
		tour.end_ride(true)
		return
	var together: bool = p.mode in BIKES and not p.parked and away<15.
	var pace := maxf(0.,(along-_last_s)/maxf(.001,dt)) if _last_position.is_finite() else 0.
	_last_position = here
	_last_s = along
	if not together and not done:
		separated += dt
		if separated>4. and not _warned:
			_warned = true
			var line := "Come back to the greenway whenever you’re ready." if away>15. else "Hop back on your bike when you’re ready."
			tour.ex.show_toast("Mary McGowan","I’ll wait here",line)
	else:
		separated = 0.
		_warned = false
	_crosswalk(along,away)
	if not done: passers.refresh(dt,_crowd,course,p.position,along,s)
	var old := s
	# Keep a short lead at riding speed. Braking or stopping to take a
	# picture has no penalty, and the guide never teleports to catch up.
	var lead := 4.7 + minf(pace*.26,3.9)
	var want := clampf((along+lead-s)*1.85+pace*.79,0.,24.) if together and not done else 0.
	want = minf(minf(want,passers.guide_limit),sqrt(maxf(0.,(minf(course.length,_stop_at)-s)*10.)))
	speed = move_toward(speed,want,dt*(19. if speed<want else 12.))
	s = minf(course.length,s+speed*dt)
	stopped = stopped+dt if s-old<dt*.1 else 0.
	_place(dt,s-old,p)
	if not done and together:
		distance = maxf(distance,along)
		var last := stage==Course.STOPS.size()-1
		var reach := .96 if last and follow and _manual<=0. else 3.5
		if minf(distance,s)>=course.stations[stage]-reach:
			_reach()

func _reach():
	var stop: Array = Course.STOPS[stage]
	stage += 1
	done = stage==Course.STOPS.size()
	tour.pass_stop(stop[0])
	if done:
		if follow and _manual<=0.:
			rider.speed = 0.
		else:
			_detach()
		tour.ex.show_toast("Mary McGowan","The Commons",stop[3] % PROMPT.action("photo"),7.)
	else:
		tour.ex.show_toast("Mary McGowan",stop[1],stop[3],4.8)

func destination() -> Dictionary:
	if done: return {}
	var stop: Array = Course.STOPS[stage]
	var finish := course.stations[stage]
	var segments := PackedVector2Array()
	var v := 0. if stage==0 else course.stations[stage-1]
	while v<finish:
		segments.append(course.at(v))
		v += 7.
	segments.append(course.at(finish))
	return {"position":tour.ex.main.ground(course.at(finish),true),
		"label":stop[1],"action":"Ride with Mary","trail":segments,
		"clue":"Follow Mary toward "+str(stop[1])+". She’ll wait if you stop."}
