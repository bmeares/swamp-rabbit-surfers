extends RefCounted
## The three chutes at Unity Park. The marker hierarchy is shared by every
## graphics tier, including the server. The marker pair supplies both length
## and heading, so this continues to work if the playscape moves.
const BEND := [0., .8, .7]
const SIT := .545
const DURATION := 1.6

static func at_top(p: Node3D, slides: Array, climb: bool) -> int:
	if p.get("mode") != "walk" or p.get("parked") or p.get("indoors"): return -1
	var best := -1
	var closest := 1.92 * 1.92 if climb else .78 * .78
	for i in mini(slides.size(),BEND.size()):
		var off: Vector3 = p.global_position - slides[i][0]
		if off.y < (-3.16 if climb else -.52) or off.y > .48: continue
		var axis: Vector3 = (slides[i][1]-slides[i][0])*Vector3(1.,0.,1.)
		if climb and off.y < -.62 and off.dot(axis.normalized()) > .65: continue
		var d := off.x*off.x + off.z*off.z
		if d < closest:
			best = i
			closest = d
	return best

static func centre(a: Vector3, b: Vector3, bend: Vector3, t: float) -> Vector3:
	var point := a.lerp(b,t) + bend*sin(PI*t)
	point.y = lerpf(b.y-.10, a.y-.16, (1.-t)*(1.-t))
	return point

static func start(p: Node3D, pair: Array, i: int) -> Dictionary:
	var a: Vector3 = pair[0]
	var b: Vector3 = pair[1]
	var d := (b-a)*Vector3(1.,0.,1.)
	var bend: Vector3 = d.normalized().cross(Vector3.UP)*BEND[i]
	var end := b + d.normalized()*1.18
	# Stand on the downslope of the actual turf mound, not the height of
	# the lip. The character's own physics shape can't count as ground.
	var ray := PhysicsRayQueryParameters3D.create(end+Vector3.UP*1.12,end-Vector3.UP*2.5)
	if p is CollisionObject3D: ray.exclude = [p.get_rid()]
	var floor_hit := p.get_world_3d().direct_space_state.intersect_ray(ray)
	end.y = floor_hit.position.y+.019 if not floor_hit.is_empty() else b.y
	var mount := .19 if a.y-p.global_position.y < .56 else .48
	p.parked = true
	p.velocity = Vector3.ZERO
	p.speed = 0.
	p.hold_clip = "motion/slide"
	p.chute_phase = 0.
	var aim := d + bend * PI
	p.rotation.y = atan2(-aim.x,-aim.z)
	return {"from":a,"to":b,"bend":bend,"start":p.global_position,"end":end,"mount":mount,"t":0.}

static func advance(p: Node3D, state: Dictionary, dt: float) -> bool:
	state.t += dt
	var a: Vector3 = state.from
	var b: Vector3 = state.to
	var bend: Vector3 = state.bend
	var elapsed: float = state.t - state.mount
	var u := clampf(elapsed / DURATION,0.,1.)
	# Short push away from the platform, accelerate on the steepest
	# section, sweep through the last bank with the toes facing forward.
	var t := u*u*(2.-u)
	var heading := b-a + bend*(PI*cos(PI*t))
	p.rotation.y = atan2(-heading.x,-heading.z)
	var point := centre(a,b,bend,t)-Vector3.UP*SIT
	if elapsed < 0.:
		point = state.start.lerp(point,smoothstep(0.,state.mount,state.t))
	var feet := smoothstep(DURATION-.07,DURATION+.213,elapsed)
	p.global_position = point.lerp(state.end,feet)
	# The last four of 32 intervals bring the shoes under the rising
	# rider. A longer climb must never start the stand-up early.
	p.chute_phase = lerpf(t*.875,1.,feet)
	if feet < 1.: return false
	p.chute_phase = -1.
	p.parked = false
	p.hold_clip = ""
	p.velocity = Vector3.ZERO
	return true
