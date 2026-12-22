extends RefCounted
## A light touch on the bars in solo Free Play. Uses the same two-way
## centerlines as the trail mesh. Only changes the bike inputs. The wheels,
## slopes, obstacles and the player's own brakes still drive the physics.
const MANUAL_SECONDS := .84
const ACQUIRE := 1.35
const RELEASE := 2.9   # out to the grass edge, where she passes people who walk abreast
## Where the trail to the Swamp Rabbit Cafe leaves the loop through the park, the straighter branch runs back to the park. Whoever
## comes along the river from the first point goes on to the second one, north. The way back south stays as it is.
const TURNS := {Vector2(-1379.3,-1014.0): [Vector2(-1396.3,-999.2),Vector2(-1386.3,-1020.8)]}
const BESIDE := .9     # m to her side of the middle while a friend rides along
const DRAFT := 1.12    # whoever has fallen behind the friend rolls a little faster until they are together again
const FEEL := preload("res://player/feel_prefs.gd")
var _rest := 0.
var _tracking := false
var _last := Vector2.INF
var _grid: Dictionary
var _map_id := 0
var _through := {}
var _behind := Vector2.INF
var _joint := Vector2.INF
var _beyond := Vector2.INF
var _turn := 0.
var _lane := 0.
var _passing := preload("res://interact/river_passing.gd").new()
var _level_left := 0.
var _side := 0.
var _edges := true
var _around_t := 0.
var draft := 1.

func reset():
	if _tracking:
		_passing.reset_lane()
		_lane = 0.
	_tracking = false
	_last = Vector2.INF
	_turn = 0.
	_behind = Vector2.INF
	_joint = Vector2.INF
	_beyond = Vector2.INF
	_level_left = 0.
	draft = 1.

func bind(world: Node, data: Dictionary):
	reset()
	world.trail_index(data)
	_grid = world._trail_segs
	_map_id = world.get_instance_id()
	_through.clear()
	# If a spur ends in the middle of a continuous trail, record the pair
	# of adjacent segments once. End-to-end joins still use the heading.
	var trails: Array = data.get("trail",[])
	var ends := {}
	for path in trails:
		if path.size()<2: continue
		ends[world._v2(path[0])] = true
		ends[world._v2(path[-1])] = true
	for path in trails:
		for i in range(1,path.size()-1):
			var q: Vector2 = world._v2(path[i])
			if ends.has(q):
				_through[q] = [world._v2(path[i-1]),world._v2(path[i+1])]

func _next(world: Node, joint: Vector2, direction: Vector2) -> Vector2:
	# Stay on the through path at junctions, in either direction. Don't
	# latch on to an intersecting path just because its line crosses ours.
	if _through.has(joint):
		var pair: Array = _through[joint]
		if joint.direction_to(pair[0]).dot(direction)<-.999: return pair[1]
		if joint.direction_to(pair[1]).dot(direction)<-.999: return pair[0]
	for at: Vector2 in TURNS:
		if joint.distance_squared_to(at)<.25 and joint.direction_to(TURNS[at][0]).dot(direction)<-.99: return TURNS[at][1]
	var best := -.25
	var next := joint
	var ways := 0
	for line in _grid.get(world._cell(joint),[]):
		var v: Vector2
		if joint.is_equal_approx(line[0]): v = line[1]
		elif joint.is_equal_approx(line[1]): v = line[0]
		else: continue
		var score := direction.dot(joint.direction_to(v))
		if score > -.95: ways += 1  # not the way she came
		if score > best:
			best = score
			next = v
	# A path that simply bends goes on, however sharply. Where there is a choice, only a branch that leads on counts.
	return next if best>.05 or ways==1 else joint

func _guide(world: Node, here: Vector2, forward: Vector2, speed: float, rider: CharacterBody3D, dt: float) -> Vector2:
	var best := INF
	var point := Vector2.ZERO
	var start := Vector2.ZERO
	var end := Vector2.ZERO
	var dir := Vector2.ZERO
	var margin := RELEASE if _tracking else ACQUIRE
	var threshold := .45 if _tracking else .89
	for line in _grid.get(world._cell(here),[]):
		var a: Vector2 = line[0]
		var b: Vector2 = line[1]
		var pos := Geometry2D.get_closest_point_to_segment(here,a,b)
		var gap := pos.distance_squared_to(here)
		if gap>margin*margin: continue
		var d := a.direction_to(b)
		var alignment := d.dot(forward)
		if absf(alignment)<threshold: continue
		var score := gap+1.35*(1.-absf(alignment))
		if _tracking and (a==_joint or b==_joint):
			# At a fork the way is chosen before she gets there, and it holds, however close another branch runs by her side:
			# two who ride together take the same one.
			if a==_beyond or b==_beyond: score -= .42
			elif a!=_behind and b!=_behind: continue
		if score >= best: continue
		best = score
		point = pos
		start = a if alignment>=0. else b
		end = b if alignment>=0. else a
		dir = d if alignment>=0. else -d
	if is_inf(best): return Vector2(INF,INF)
	var lead := clampf(2.02+.261*speed,2.42,5.94)
	_behind = start
	_joint = end
	_beyond = _next(world,end,dir)
	var anchor := point
	var head := dir
	var turn_axis := dir
	var target := point
	var ahead := speed*.86+2.5
	var bend := 0.
	var length := 0.
	for i in 12:
		var run := point.distance_to(end)
		if length<lead:
			target = point.move_toward(end,lead-length)
			turn_axis = dir
		length += run
		if length>=maxf(ahead,lead): break
		var joint := _beyond if i==0 else _next(world,end,dir)
		if joint==end: break
		point = end
		end = joint
		dir = point.direction_to(end)
		bend = maxf(bend,absf(head.angle_to(dir)))
	var side := _side*(1.-smoothstep(.5,1.,bend))  # one behind the other round a sharp bend
	var traffic := _passing.local_lane(rider.get_node_or_null("/root/Crowd"),rider.global_position,anchor.direction_to(target),anchor,dt,side,_edges)
	_lane = move_toward(_lane,traffic.x,dt*3.6)
	target += Vector2(-turn_axis.y,turn_axis.x)*_lane
	var d := target-here
	if d.dot(forward)<.21: return Vector2(INF,INF)
	var angle := -forward.angle_to(d)
	if absf(angle)>1.32: return Vector2(INF,INF)
	var rate := sin(angle)*maxf(3.6,2.*speed/maxf(1.9,d.length()))
	var limit := lerpf(20.,4.7,smoothstep(.19,1.12,maxf(bend,absf(angle))))
	if _passing.around: limit = minf(limit,10.25)
	return Vector2(rate,minf(traffic.y,limit))

func pedal(host: Node, rider: CharacterBody3D, pedal_input: float, steer: float, dt: float) -> Vector2:
	var manual := Vector2(pedal_input,steer)
	if absf(steer)>.008 or pedal_input < -.01:
		reset()
		_rest = MANUAL_SECONDS
		return manual
	_rest = maxf(0.,_rest-dt)
	if _rest>0. or not FEEL.trail_steering() or not host or rider.speed<-.01 or (pedal_input<.05 and not _tracking):
		reset()
		return manual
	if host.party_session or not host.content:
		reset()
		return manual
	if not rider.is_on_floor(): return manual
	var world := host.get_node_or_null("World")
	if not world or not world.has_method("trail_index") or not host.has_method("busy"):
		reset()
		return manual
	if _map_id!=world.get_instance_id():
		bind(world,host.wj)
	var pos := rider.global_position
	var here := Vector2(pos.x,pos.z)
	if _tracking and _last.distance_squared_to(here)>4.: reset()
	var direction := Vector2(-rider.global_basis.z.x,-rider.global_basis.z.z).normalized()
	var speed: float = maxf(rider.speed,0.)
	var line := _guide(world,here,direction,speed,rider,dt)
	if not line.is_finite() or host.busy(rider.get_multiplayer_authority()) or not host.content.is_free_exploration():
		reset()
		return manual
	# Avoid picking up a trail from the road on an overpass.
	_level_left -= dt
	if _level_left<=0.:
		if absf(pos.y-world.ground_y(here,true))>1.56:
			reset()
			return manual
		_level_left = .25
	_around_t -= dt
	if _around_t<=0.:
		_around_t = .25
		_look_around(host,world,rider,here)
	_tracking = true
	_last = here
	var mode: Dictionary = rider.MODES[rider.mode]
	var capacity: float = deg_to_rad(mode.turn)*rider.steer_speed_k(speed)
	_turn = move_toward(_turn,clampf(line.x/capacity,-1.,1.),7.6*dt)
	# Coasting and braking remain manual. Ease off while pedalling into a
	# sharp bend or a busy stretch, then let the ordinary drivetrain resume.
	if pedal_input>.05 and speed>line.y: rider.speed = move_toward(speed,line.y,8.*dt)
	return Vector2(minf(pedal_input,line.y/mode.speed),_turn)

## Four times a second: does a friend ride along, and is there grass beside the trail to ride on? Bridges have railings.
func _look_around(host: Node, world: Node, rider: CharacterBody3D, here: Vector2):
	var near := 256. if _side!=0. else 144.
	_side = 0.
	draft = 1.
	if host.coop and host.coop.active():
		for other: Node3D in [host.me()]+host.coop.riders():
			if other==null or other==rider: continue
			var way := other.global_position-rider.global_position
			if way.length_squared()<near: _side = -BESIDE if int(rider.coop_index)%2==0 and int(rider.coop_index)>0 else BESIDE
			var ahead := -way.dot(rider.global_basis.z)
			if ahead>3. and ahead<70. and other.speed>4.: draft = DRAFT
	_edges = true
	for b: Array in world.trail_bridges:
		if here.distance_to(b[4])<b[1]*.5+8.: _edges = false
	for g: Array in world._span_geo:
		if here.distance_to(g[0])<g[2]+8.: _edges = false
