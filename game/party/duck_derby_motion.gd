extends RefCounted
# Duck Derby buoyant motion, run on the OWNER peer of each rider body (humans on
# their own machine, CPUs on the host). The rider's own CharacterBody becomes the
# duck: its replicated position is the duck, so steering is latency-free and the
# existing MultiplayerSynchronizer carries it. No move_and_slide: the duck is held
# analytically inside the river corridor (duck_derby_course.gd), on its water surface,
# so it can never leave the river or sink through the falls. step() is pure for checks.
const COURSE=preload("res://party/duck_derby_course.gd")
# ---- tuning --------------------------------------------------------------------------
const DRAG:=1.7                 # how quickly a duck settles into the current (1/s)
const STEER_ACCEL:=9.0          # across-current paddling (b95: was 7.5, steering keeps up with the faster river)
const PADDLE_ACCEL:=2.8         # forward/back paddling (b95: was 2.2)
const MAX_REL:=1.8              # paddled speed relative to the water (b95: was 1.35)
const BURST_SPEED:=3.2          # b95: was 2.6; paddle burst: extra relative speed for BURST_TIME
const BURST_TIME:=.55
const BURST_STAMINA:=3.0        # bursts in the tank
const BURST_REGEN:=.42          # bursts per second
const BURST_COOLDOWN:=.4
const HOP_SPEED:=5.2
const HOP_COOLDOWN:=.75
const GRAVITY:=15.0             # cartoon gravity; ducks pop up quickly
const AIR_STEER:=.45
const CASCADE_LAUNCH:=1.6       # small upward kick as a duck leaves a ledge
const LEDGE_DROP:=.45           # surface falling faster than this over 1.5 m launches the duck
const BOUNCE_KEEP:=.46          # cascade landings bounce a fraction of their fall speed
const BOUNCE_MIN:=3.2           # slower landings settle
const SPIN_STEER:=.25
const BOOST_SPEED:=2.2          # b95: was 1.7; crumbs / boost waves / great toss: extra along speed
const CRUMB_BOOST:=.45
const WAVE_BOOST:=1.4
const STALL_SPEED:=.35          # progress m/s below which a duck counts as stalled
const STALL_NUDGE:=1.3          # seconds stalled before the river nudges it back into the flow
const SLIPSTREAM:=.55
const CATCHUP_MAX:=.75
const CATCHUP_GAP:=70.0
const SEPARATION:=1.15          # owner keeps its duck from overlapping replicated rivals
const BONK_COOLDOWN:=.7          # one BONK per contact, not one per frame pinned against it
const MAX_SPEED:=18.0           # never exceeded (the host validates against this)

class Body:
	var pos:=Vector3.ZERO
	var vel:=Vector2.ZERO
	var vy:=0.0
	var air:=false
	var s:=0.0
	var lat:=0.0
	var yaw:=0.0
	var stamina:=BURST_STAMINA
	var burst_t:=0.0
	var burst_cd:=0.0
	var hop_cd:=0.0
	var spin_t:=0.0
	var spin_dir:=1.0
	var boost_t:=0.0
	var stall_t:=0.0
	var nudges:=0
	var bank_hits:=0
	var rock_hits:=0
	var bounces:=0
	var landings:=0
	var hops:=0
	var bursts:=0
	var crumbs_eaten:=0
	var eaten: PackedByteArray=PackedByteArray()
	var waves_used: PackedByteArray=PackedByteArray()
	var progress_rate:=0.0
	var since_air:=1.0
	var bonk_cd:=0.0
	var finished:=false
	var round_id:=-1
	func place(course: COURSE,s0: float,lat0: float):
		s=s0;lat=lat0;pos=course.world(s0,lat0);vel=course.current_world(s0,lat0);vy=0;air=false
		var f: Vector2=course.forward(s0);yaw=atan2(-f.x,-f.y)
		eaten.resize(course.crumbs.size());eaten.fill(0);waves_used.resize(course.waves.size());waves_used.fill(0)

## One owner step. input: {steer (-1..1, + right), paddle (-1..1, + downstream),
## burst (bool), hop (bool)}; env: {clock, others: Array[Vector3], lead_s, boost (float s)}.
static func step(b: Body,input: Dictionary,dt: float,course: COURSE,env: Dictionary,events: Dictionary={}) -> Dictionary:
	events.clear() # callers on the hot path pass a reused dictionary
	dt=clampf(dt,0.0,.1)
	if dt<=0 or not course.ok:return events
	var prior_s:=b.s
	b.burst_cd=maxf(0,b.burst_cd-dt);b.hop_cd=maxf(0,b.hop_cd-dt);b.burst_t=maxf(0,b.burst_t-dt)
	b.spin_t=maxf(0,b.spin_t-dt);b.boost_t=maxf(0,b.boost_t-dt)
	b.since_air=0.0 if b.air else b.since_air+dt
	b.bonk_cd=maxf(0,b.bonk_cd-dt)
	b.stamina=minf(BURST_STAMINA,b.stamina+BURST_REGEN*dt)
	if float(env.get("boost",0))>b.boost_t:b.boost_t=float(env.boost)
	var steer:=clampf(float(input.get("steer",0)),-1,1);var paddle:=clampf(float(input.get("paddle",0)),-1,1)
	if b.finished:steer*=.3;paddle=0
	if b.spin_t>0:steer*=SPIN_STEER;paddle*=SPIN_STEER
	if bool(input.get("burst",false)) and not b.finished and b.stamina>=1.0 and b.burst_cd<=0:
		b.stamina-=1.0;b.burst_t=BURST_TIME;b.burst_cd=BURST_COOLDOWN;b.bursts+=1;events.burst=true
	var f: Vector2=course.forward(b.s);var r:=Vector2(-f.y,f.x)
	if bool(input.get("hop",false)) and not b.air and b.hop_cd<=0 and not b.finished:
		b.air=true;b.vy=HOP_SPEED;b.hop_cd=HOP_COOLDOWN;b.hops+=1;events.hop=true
	var water: Vector2=course.current_world(b.s,b.lat)
	# Catch-up: trailing ducks feel a slightly stronger current; slipstream behind a rival.
	var gap:=float(env.get("lead_s",b.s))-b.s
	var help:=clampf(gap/CATCHUP_GAP,0,1)*CATCHUP_MAX if b.s<course.lip_s else 0.0
	for other: Vector3 in env.get("others",[]):
		var d:=Vector2(other.x-b.pos.x,other.z-b.pos.z)
		var ahead:=d.dot(f);var side:=absf(d.dot(r))
		if ahead>1.2 and ahead<6.5 and side<1.3:help+=SLIPSTREAM*(1.0-ahead/6.5);break
	if b.boost_t>0:help+=BOOST_SPEED
	water+=f*help
	var control:=(r*steer*STEER_ACCEL+f*paddle*PADDLE_ACCEL)
	if b.air:
		b.vel+=r*steer*STEER_ACCEL*AIR_STEER*dt
	else:
		b.vel=water+(b.vel-water)*exp(-DRAG*dt)+control*dt
		var rel:=b.vel-water;var cap:=MAX_REL+(BURST_SPEED if b.burst_t>0 else 0.0)
		if b.burst_t>0:rel+=f*BURST_SPEED*dt*6.0
		b.vel=water+rel.limit_length(cap)
	b.vel=b.vel.limit_length(MAX_SPEED)
	var xz:=Vector2(b.pos.x,b.pos.z)+b.vel*dt
	_collide(b,xz,course,env,events)
	# Vertical: the water surface, ledges launch, the cascade bounces.
	var surf: float=course.surface(b.s)
	if not b.air and course.surface(b.s+1.5)<surf-LEDGE_DROP and b.s>=course.lip_s-4 and b.s<=course.base_s+2:
		b.air=true;b.vy=CASCADE_LAUNCH;events.launch=true
	if b.air:
		b.vy-=GRAVITY*dt;b.pos.y+=b.vy*dt
		if b.pos.y<=surf:
			b.pos.y=surf
			if course.in_cascade(b.s) and -b.vy>BOUNCE_MIN:
				b.vy=-b.vy*BOUNCE_KEEP;b.bounces+=1;events.bounce=true
			else:
				events.land=-b.vy;b.air=false;b.vy=0;b.landings+=1
				_land_on_wave(b,course,events)
	else:
		b.pos.y=surf
	if b.pos.y<surf:b.pos.y=surf
	# Crumbs on the fast line: each duck eats each crumb once.
	for i in course.crumbs.size():
		if b.eaten[i]!=0:continue
		var crumb: Dictionary=course.crumbs[i]
		if absf(float(crumb.s)-b.s)<1.1 and absf(float(crumb.lat)-b.lat)<1.0 and b.pos.y-surf<.6:
			b.eaten[i]=1;b.crumbs_eaten+=1;b.boost_t=maxf(b.boost_t,CRUMB_BOOST);events.crumb=i
	# The river never lets a duck sit still for long.
	b.progress_rate=lerpf(b.progress_rate,(b.s-prior_s)/dt,1.0-exp(-4.0*dt))
	if not b.finished and not b.air and b.progress_rate<STALL_SPEED:
		b.stall_t+=dt
		if b.stall_t>STALL_NUDGE:
			var toward:=signf(course.thread(b.s)-b.lat)
			b.vel+=f*3.2+r*toward*1.8;b.stall_t=0;b.nudges+=1;b.spin_t=0;events.nudge=true
	else:b.stall_t=maxf(0,b.stall_t-dt*2)
	if b.vel.length_squared()>.04:
		var want:=atan2(-b.vel.x,-b.vel.y)
		b.yaw=lerp_angle(b.yaw,want,1.0-exp(-5.0*dt))
	if b.s>=course.finish_s:b.finished=true
	return events

# Collisions are resolved in world space (xz); (s, lat) is only re-derived from the
# final position, so tight bends never snap a duck back onto a stale station.
static func _collide(b: Body,xz: Vector2,course: COURSE,env: Dictionary,events: Dictionary):
	var p: Vector2=course.project(xz,b.s,10.0)
	b.s=clampf(p.x,0.0,course.end_s);b.lat=p.y
	var height:=b.pos.y-course.surface(b.s)
	for rock: Dictionary in course.rocks:
		if b.air or absf(float(rock.s)-b.s)>4.0 or height>float(rock.h):continue # a hop sails over
		var centre: Vector3=course.world(float(rock.s),float(rock.lat))
		xz=_push_circle(b,xz,Vector2(centre.x,centre.z),float(rock.r)+COURSE.DUCK_RADIUS,course,events)
	var clock:=float(env.get("clock",0.0))
	for i in course.logs.size():
		if b.air or height>.45 or absf(course.log_s(i,clock)-b.s)>5.0:continue
		var pose: Dictionary=course.log_pose(i,clock)
		if absf(float(pose.s)-b.s)>5.0:continue
		var near:=Geometry2D.get_closest_point_to_segment(xz,Vector2(pose.a.x,pose.a.z),Vector2(pose.b.x,pose.b.z))
		xz=_push_circle(b,xz,near,.45+COURSE.DUCK_RADIUS,course,events,course.forward(float(pose.s))*float(course.logs[i].speed))
	for other: Vector3 in env.get("others",[]):
		var d:=Vector2(xz.x-other.x,xz.y-other.z);var dl:=d.length()
		if dl<SEPARATION and dl>.001 and absf(other.y-b.pos.y)<.9:
			var n:=d/dl;var into:=b.vel.dot(-n)
			if into>0:b.vel+=n*into*.6
			xz+=n*(SEPARATION-dl)*.5
	p=course.project(xz,b.s,6.0)
	b.s=clampf(p.x,0.0,course.end_s);b.lat=p.y
	var limits: Vector2=course.lat_limits(b.s)
	var r: Vector2=course.right(b.s)
	if b.lat<limits.x or b.lat>limits.y:
		var into:=b.vel.dot(r)
		if (b.lat<limits.x and into<0) or (b.lat>limits.y and into>0):
			b.vel-=r*into*1.35
			if absf(into)>1.2:events.bank=true;b.bank_hits+=1
		var clamped:=clampf(b.lat,limits.x,limits.y)
		xz+=r*(clamped-b.lat);b.lat=clamped
	b.pos.x=xz.x;b.pos.z=xz.y

static func _push_circle(b: Body,xz: Vector2,centre: Vector2,radius: float,course: COURSE,events: Dictionary,carrier:=Vector2.ZERO) -> Vector2:
	var d:=xz-centre;var dl:=d.length()
	if dl>=radius:return xz
	var n:=d/dl if dl>.001 else course.right(b.s)
	var into:=(b.vel-carrier).dot(-n) # a drifting log only bonks what closes on it
	var own:=b.vel.dot(-n)
	if into>0:
		b.vel+=n*into*1.3;b.vel*=.82
		if into>2.0 and b.since_air>.3 and b.bonk_cd<=0 and own>1.2:b.bonk_cd=BONK_COOLDOWN;b.spin_t=maxf(b.spin_t,.45);b.spin_dir=signf(n.cross(b.vel)) if absf(n.cross(b.vel))>.01 else 1.0;b.rock_hits+=1;events.rock=true
	return centre+n*(radius+.02)

static func _land_on_wave(b: Body,course: COURSE,events: Dictionary):
	for i in course.waves.size():
		if b.waves_used[i]!=0:continue
		var wave: Dictionary=course.waves[i]
		if Vector2(float(wave.s)-b.s,float(wave.lat)-b.lat).length()<float(wave.r)+.6:
			b.waves_used[i]=1;b.boost_t=maxf(b.boost_t,WAVE_BOOST);events.wave=i
