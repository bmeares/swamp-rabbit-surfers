extends RefCounted
## Share the four-metre trail with the people already on it. All offsets
## are measured across the path, so a bend never looks like a clear lane.
const Course = preload("res://interact/river_course.gd")
const LANES := [-1.22,-.94,-.62,-.32,0.,.32,.72,1.07,1.24]
## The grass edge on both sides, for somebody exploring on her own when people walk abreast.
const EDGES := [-2.2,2.2]
const EDGE_COST := .9
const WALKING := 2.5  # m/s: past people she rolls on, she does not wait until they have gone
var center := 0.
var lead := .72
var bike_limit := INF
var guide_limit := INF
var around := false   # she leaves her usual lane for somebody
var _elapsed := 0.
var _near: Array[Vector3] = []

func refresh(dt: float, crowd: Node, course: Course, feet: Vector3, along: float, guide: float):
	_elapsed -= dt
	if _elapsed>0.: return
	_elapsed = .15
	_near.clear()
	if crowd:
		var here := course.at(along)
		for a in crowd.agents:
			if a.hidden or a.type=="table" or a.xz.distance_squared_to(here)>400.: continue
			if absf(a.get("gy",feet.y)-feet.y)>3.: continue
			var s: float = course.curve.get_closest_offset(a.xz)
			if s<along-3. or s>guide+10.: continue
			var lateral := course.forward(s).cross(a.xz-course.at(s))
			if absf(lateral)>2.5: continue
			_near.append(Vector3(s,lateral,1.08 if a.type in crowd.WHEELED else .97))
	var a := choose(along,center,0.)
	var b := choose(guide,lead,.72)
	center = a.x
	bike_limit = a.y
	lead = b.x
	guide_limit = b.y

# A rider exploring solo only needs a short view along the current bend.
# The shared scoring below keeps both kinds of ride consistent in a crowd.
func reset_lane():
	_elapsed = 0.
	center = 0.
	bike_limit = INF
	around = false

func local_lane(crowd: Node, feet: Vector3, axis: Vector2, anchor: Vector2, dt: float, home := 0., edges := true) -> Vector2:
	_elapsed -= dt
	if _elapsed<=0.:
		_elapsed = .105
		_near.clear()
		if crowd:
			for a in crowd.agents:
				if a.hidden or a.type=="table": continue
				var d: Vector2 = a.xz-anchor
				if d.length_squared()>260. or absf(a.get("gy",feet.y)-feet.y)>2.: continue
				var along := d.dot(axis)
				if along< -2.45 or along>15.2: continue
				var across := axis.cross(d)
				if absf(across)>3.3: continue
				# Look a little farther ahead at full free-play speed.
				_near.append(Vector3(along*.63,across,1.12 if a.type in crowd.WHEELED else .956))
		var choice := choose(0.,center,home,true,edges)
		center = choice.x
		bike_limit = choice.y
		around = not _near.is_empty() and absf(center-home)>.25
	return Vector2(center,bike_limit)

func choose(s: float, previous: float, home: float, solo := false, edges := false) -> Vector2:
	var best := INF
	var offset := home
	var speed := INF
	for i in LANES.size()+(EDGES.size() if solo and edges else 0):
		var lane: float = LANES[i] if i<LANES.size() else EDGES[i-LANES.size()]
		# A little hysteresis keeps cyclists on the passing line until
		# both wheels are past the walker, even if a second bike appears.
		var score := absf(lane-home)*.61 + absf(lane-previous)*.37
		if i>=LANES.size(): score += EDGE_COST
		var first := INF
		for a in _near:
			var ahead := a.x-s
			if ahead< -1.95 or ahead>8.8: continue
			var space := absf(lane-a.y)-a.z
			if space<0.:
				# Keep the lane clear until we've fully passed. A walker
				# already behind the rear axle shouldn't make us brake.
				if not solo or ahead>0.: first = minf(first,maxf(0.,ahead))
				score += (3.6-4.*space)*(1.-.65*smoothstep(1.,9.,ahead))
			elif space<.16:
				score += .21
		if score<best:
			best = score
			offset = lane
			speed = sqrt(maxf(0.,first-1.48)*8.5)
	return Vector2(offset,maxf(WALKING,speed) if solo else speed)
