extends RefCounted
# Duck Derby (kind "duck_derby"): riders toss rubber ducks into the Reedy at
# RiverPlace, then steer them down the river, over Reedy River Falls and on to a
# floating finish banner below the plunge pool. Each rider's own body becomes the
# duck (owner-driven buoyant motion in duck_derby_motion.gd, replicated by its
# MultiplayerSynchronizer); the host owns the toss, validates progress along the
# baked river centreline, resolves bumps, orders the finish and runs the victory.
# Presentation: duck_derby_visuals.gd (props, ducks, pops, sound, HUD) and
# duck_derby_victory.gd (diagonal split victory screen).
const COURSE=preload("res://party/duck_derby_course.gd")
const MOTION=preload("res://party/duck_derby_motion.gd")
const BOTS=preload("res://party/duck_derby_bots.gd")
const KIND:="duck_derby"
# ---- round tuning -------------------------------------------------------------------
const TOSS_SECONDS:=7.0
const METER_PERIOD:=1.3          # seconds for the power meter to sweep 0 -> 1 -> 0
const GREAT_LO:=.66              # a throw landing in this band hits the fast thread...
const GREAT_HI:=.84
const GREAT_BOOST:=1.6           # ...and earns a splash-boost (s)
const AUTO_POWER:=.42            # a duck still in hand at the horn is lobbed in
const VICTORY_SECONDS:=5.5
const GRACE:=18.0                # after the first duck finishes, the rest have this long
const ROUND_SECONDS:=preload("res://party/kinds/duck_derby.gd").CLOCK # hard cap: toss + race + victory (one number, owned by the descriptor)
const CREDIT_WINDOW:=.8           # maximum silence to cover when samples stall
const MOVING_WINDOW:=.135         # timing jitter between fresh position samples
const BOUND_MARGIN:=2.0           # m/s over the honest maximum (bump impulses, waves)
const OVERSHOOT_LIMIT:=3          # overshoots within OVERSHOOT_FORGET before a duck is sent back
const OVERSHOOT_FORGET:=2.0
const UNTRACKED_LIMIT:=1.0        # seconds lost from the corridor before a duck is sent back
const PROJECT_WINDOW:=30.0
const STEER_LATCH:=.2             # stick below this counts as released (re-reads the view)
const TOSS_LATENCY:=.6            # a guest's meter reading may be this old on arrival
const TOSS_TOLERANCE:=.03
const TIE_BREAK:=.5               # the winning duck's team takes a tied placement total
const ARC_SLACK:=2.5             # inner-bend lines cover centreline arc faster than metres travelled
const PENDING_TIMEOUT:=1.6       # a guest's body may still be on the bank this long after the horn
const BUMP_RADIUS:=1.3
const BUMP_SOFT:=.45
const BUMP_HARD:=1.5
const BUMP_COOLDOWN:=.7
const SPIN_TIME:=.75
const SHARED_VIEWS:=[Vector2(-1,0),Vector2(56,0),Vector2(70,0),Vector2(16,9.0),Vector2(10,6.0)] # pitch deg (-1: zone pitch), max distance (0 = fit)
const CAM_CLEAR:=1.6              # chase lens at least this far over the duck's water
const CAM_SOFFIT:=.45             # keep this much air between the lens and a bridge deck
const CAM_LOW_BACK:=4.8           # under a deck: a low line this far behind the duck...
const CAM_LOW_UP:=.55             # ...and this high
const CAM_EASE:=6.0
const FALLS_CAM_IN:=5.0           # metres before the lip where the swing to the falls view starts
const FALLS_CAM_OUT:=14.0         # metres past the falls base where it has eased back
const FALLS_CAM_BACK:=16.0        # falls view: this far down the plunge pool...
const FALLS_CAM_UP:=7.5           # ...and this high, looking back up the cascade
const FALLS_CAM_LEAD:=34.0        # the lens stays this far downstream of the duck
const POINTS_BASE:=1             # placement points: last place 1, each place above +1
var party: Node
var course: COURSE
var _round:=-1
var _local_clock:=0.0            # guests: a smoothed copy of state.elapsed for logs/meter
var _toss_clock:=0.0
var _velocity: Dictionary={}     # host: id -> smoothed planar velocity estimate
var _bump_ready: Dictionary={}
var _others: Array=[]            # reused per owner step
var _input: Dictionary={"steer":0.0,"paddle":0.0,"burst":false,"hop":false}
var _env: Dictionary={"clock":0.0,"others":[],"lead_s":0.0}
var _events: Dictionary={}
var _exclude: Array[RID]=[]
var _visuals: Node

func _init(owner: Node):
	party=owner
	course=COURSE.shared()

static func start_xz() -> Vector2:
	var c: COURSE=COURSE.shared()
	if not c.ok:return Vector2(-88.8,-143.6)
	var at:=c.at(c.start_s);return Vector2(at.x,at.z)

## The toss line-up on the RiverPlace bank (session spawn: never in the water, where
## the rider would swim once the round ends).
static func bank_xz() -> Vector2:
	var c: COURSE=COURSE.shared()
	if not c.ok or c.bank.is_empty():return start_xz()
	var at: Vector3=c.bank[0].at
	return Vector2(at.x,at.z)

func _host() -> bool: return party._authority()
func _playing() -> bool:
	return party.state.get("phase","")=="playing" and not party.state.get("circuit_paused",false) and not (party.has_method("preparing_round") and party.preparing_round())
func data() -> Dictionary: return party.state.get("duck",{})
func phase() -> String: return str(data().get("phase",""))
func clock() -> float: return _local_clock

func _ensure():
	if party.state.is_empty():return
	var round_id:=int(party.state.get("round",0))
	if _round!=round_id:
		_round=round_id;_velocity.clear();_bump_ready.clear();_toss_clock=0.0;_local_clock=float(party.state.get("elapsed",0))
	if _host() and int(party.state.get("duck",{}).get("round",-1))!=round_id:
		party.state.duck={"round":round_id,"phase":"toss","toss_left":TOSS_SECONDS,"race_t":0.0,"victory_left":0.0,"winner":"","lead":"","lead_s":0.0,"lead_changes":0,"first_finish":-1.0,"horn_seq":0,"toss_seq":0,"tosses":[],"bump_seq":0,"bumps":[],"finish_seq":0,"finishes":[],"rejects":0}
		var lane:=0
		for id: String in party.state.roster:
			_row(id).lane=lane;lane+=1
		party.set_clock(ROUND_SECONDS)
func _row(id: String) -> Dictionary:
	var row: Dictionary=party.state.roster[id]
	if _host() and int(row.get("duck",{}).get("round",-1))!=int(party.state.round):
		row.finish=-1.0;row.points=0
		row.duck={"round":int(party.state.round),"lane":int(row.get("duck",{}).get("lane",0)),"tossed":false,"power":0.0,"great":false,"land":[course.start_s,0.0],"s":course.start_s,"lat":0.0,"last":[],"credit":0.0,"tracked":false,"pending":true,"since":0.0,"rejects":0,"finish":-1.0,"place":1,"spins":0,"bumps":0,"final":[]}
	return row.duck

# ---- module contract ------------------------------------------------------------------
func spawn(_id: String,index: int) -> Vector3:
	if not course.ok:return party._ground(start_xz())
	var spot: Dictionary=course.bank[posmod(index,course.bank.size())]
	return spot.at+Vector3.UP*.05

func prepare_rider(rider: Node,row: Dictionary):
	_ensure()
	if not (rider.party_stats is Dictionary and rider.party_stats.get("duck_derby",false)):
		rider.party_stats={"duck_derby":true,"speed":0.0,"accel":0.0,"turn":0.0,"hops":0,"stationary":true}
		rider.air_hops_max=0
	if not rider.has_meta("duck_derby_game") or rider.get_meta("duck_derby_game").get_ref()!=self:
		rider.set_meta("duck_derby_game",weakref(self))
	if rider.is_multiplayer_authority() and int(rider.get_meta("duck_derby_faced",-1))!=int(party.state.round) and course.ok:
		rider.set_meta("duck_derby_faced",int(party.state.round))
		var spot: Dictionary=course.bank[posmod(local_lane(party._id(rider)),course.bank.size())]
		rider.rotation.y=atan2(-spot.facing.x,-spot.facing.z)
	_hide_rider(rider,_in_duck(party._id(rider)))

## Is this rider currently a duck (body in the river, rider model hidden)?
func _in_duck(id: String) -> bool:
	var p:=phase()
	if p=="race":return true
	if p=="victory":return id!=str(data().get("winner",""))
	return false

func _hide_rider(rider: Node,hidden: bool):
	var visual: Variant=rider.get("visual")
	if not visual is Node3D:return
	# party_physics_unavailable keeps physical_ragdoll from drawing its jointed copy of the hidden rider.
	if hidden:
		if not visual.has_meta("duck_derby_hidden") or not visual.has_meta("party_pose_hidden") or not visual.has_meta("party_physics_unavailable"):
			visual.set_meta("party_pose_hidden",true);visual.set_meta("party_physics_unavailable",true);visual.set_meta("duck_derby_hidden",true)
		if visual.visible:visual.visible=false
	elif not hidden and visual.has_meta("duck_derby_hidden"):
		for key in ["duck_derby_hidden","party_pose_hidden","party_physics_unavailable"]:visual.remove_meta(key)
		visual.visible=true

func build_world():
	_ensure()
	if not course.ok:return
	_visuals=load("res://party/duck_derby_visuals.gd").new()
	_visuals.name="DuckDerby"
	party._world.add_child(_visuals)
	_visuals.setup(self)

func action(id: String,which: String) -> bool:
	_ensure()
	if not _host() or not _playing() or not party.state.roster.has(id):return true
	if which in ["use","interact"] and phase()=="toss":
		var rider: Node=party._riders().get(id)
		var aim: Vector3=rider.get_meta("party_shot_aim",Vector3.ZERO) if is_instance_valid(rider) else Vector3.ZERO
		toss(id,plausible_power(decode_power(aim),int(_row(id).lane)))
	return true

## A guest reports its own meter reading; the host only accepts a value the meter really
## showed for that lane within the last TOSS_LATENCY seconds (else it uses its own reading).
func plausible_power(reported: float,lane: int) -> float:
	var t:=_toss_clock;var probe:=t-TOSS_LATENCY
	while probe<=t+.1:
		if absf(meter(maxf(0,probe),lane)-reported)<=TOSS_TOLERANCE:return reported
		probe+=.01
	return meter(t,lane)

# Guests send their own meter reading through the existing validated round_action_up
# (power encoded as a unit aim vector), so the throw matches what they saw.
static func encode_power(power: float) -> Vector3:
	var a:=clampf(power,0,1)*PI*.5
	return Vector3(sin(a),cos(a),0)
static func decode_power(aim: Vector3) -> float:
	if not aim.is_finite() or aim.length_squared()<.5:return AUTO_POWER
	return clampf(atan2(aim.x,aim.y)/(PI*.5),0,1)
## Triangle-wave power meter (0..1) at a toss clock, offset per lane so a row of
## riders never pulses in lockstep.
static func meter(t: float,lane: int) -> float:
	var u:=fposmod(t/METER_PERIOD+lane*.17,1.0)
	return 1.0-absf(u*2.0-1.0)
static func great(power: float) -> bool: return power>=GREAT_LO and power<=GREAT_HI
## Where a throw lands: the near bank at 0, the fast thread at the sweet spot, the far side at 1.
func landing(power: float,lane: int) -> Vector2:
	var s:=course.start_s-1.2+float(posmod(lane,3))*1.1+power*1.4
	var limits:=course.lat_limits(s)
	var near:=limits.y-.3 if course.bank_side>0 else limits.x+.3
	var far:=limits.x+.4 if course.bank_side>0 else limits.y-.4
	var best:=clampf(course.thread(s),limits.x+.6,limits.y-.6)
	var sweet:=(GREAT_LO+GREAT_HI)*.5
	var lat:=lerpf(near,best,power/sweet) if power<=sweet else lerpf(best,far,(power-sweet)/(1.0-sweet))
	lat+=float(lane%2*2-1)*.35
	return Vector2(s,clampf(lat,limits.x,limits.y))

func toss(id: String,power: float):
	if not party.state.roster.has(id) or phase()!="toss":return
	var row:=_row(id)
	if bool(row.tossed):return
	power=clampf(power,0,1)
	var land:=landing(power,int(row.lane))
	row.tossed=true;row.power=power;row.great=great(power);row.land=[land.x,land.y]
	if row.great:party.state.roster[id].duck_great=1
	var d: Dictionary=data();d.toss_seq=int(d.toss_seq)+1
	var rider: Node3D=party._riders().get(id)
	var from: Vector3=rider.global_position+Vector3.UP*1.3 if is_instance_valid(rider) else course.world(land.x,land.y)
	d.tosses.append({"seq":d.toss_seq,"id":id,"from":from,"to":course.world(land.x,land.y),"great":row.great,"power":power})
	while d.tosses.size()>8:d.tosses.pop_front()
	party._publish()

func _horn():
	var d: Dictionary=data()
	for id: String in party.state.roster:
		if not bool(_row(id).tossed):toss(id,AUTO_POWER+.05*float(posmod(int(_row(id).lane),3)))
	d.phase="race";d.horn_seq=int(d.horn_seq)+1;d.race_t=0.0
	for id: String in party.state.roster:
		var row:=_row(id);var at:=course.world(float(row.land[0]),float(row.land[1]))
		row.s=float(row.land[0]);row.lat=float(row.land[1]);row.last=[at.x,at.y,at.z];row.pending=true;row.since=0.0;row.credit=0.0;row.overshoots=0
	party._publish()

func tick(dt: float,riders: Dictionary):
	if not is_finite(dt) or dt<=0:return
	dt=minf(dt,.25)
	_ensure()
	if not course.ok or party.state.is_empty():return
	var target:=float(party.state.get("elapsed",0))
	_local_clock=target if absf(_local_clock+dt-target)>.3 else _local_clock+dt
	if phase()=="toss":_toss_clock+=dt
	else:_toss_clock=0.0
	if not _host() or not _playing():return
	var d: Dictionary=data()
	match phase():
		"toss":
			d.toss_left=maxf(0,float(d.toss_left)-dt)
			_toss_clock=TOSS_SECONDS-float(d.toss_left)
			if float(d.toss_left)<=0:_horn()
		"race":
			d.race_t=float(d.race_t)+dt
			for id: String in party.state.roster:_track(id,riders.get(id),dt)
			_bumps(riders)
			_update_places()
			_check_victory()
		"victory":
			d.victory_left=maxf(0,float(d.victory_left)-dt)

## Host progress validation: continuous motion along the centreline only, at no more
## than the local water speed plus everything a duck can add (paddle, burst, boost,
## catch-up, slipstream). An overshoot (a packet gap, or a cheat) is never credited:
## progress is withheld to the credit budget and the sample rebased. Only repeated
## overshoots, a non-finite position or a duck lost from the corridor are sent back.
func _track(id: String,rider: Node3D,dt: float):
	var row:=_row(id)
	if not is_instance_valid(rider) or float(row.finish)>=0 or bool(party.state.roster[id].get("eliminated",false)):return
	var at:=rider.global_position
	var expected:=course.world(float(row.s),float(row.lat))
	if bool(row.pending):
		row.since=float(row.since)+dt
		if at.is_finite() and Vector2(at.x-expected.x,at.z-expected.z).length()<3.5:
			row.pending=false;row.last=[at.x,at.y,at.z];row.tracked=true;row.untracked=0.0;row.last_t=float(party.state.elapsed)
		elif float(row.since)>PENDING_TIMEOUT:
			row.since=0.0;party._effect(id,"duck_reset",expected,Vector2(float(row.s),float(row.lat)))
		return
	if not at.is_finite():
		_send_back(id,row,expected);return
	var last:=Vector3(float(row.last[0]),float(row.last[1]),float(row.last[2]))
	var step:=Vector2(at.x-last.x,at.z-last.z);var moved:=step.length()
	var bound:=speed_bound(float(row.s))
	var credit:=minf(bound*CREDIT_WINDOW,float(row.credit)+bound*dt)
	var velocity: Vector2=_velocity.get(id,Vector2.ZERO)
	_velocity[id]=velocity.lerp(step/dt,1.0-exp(-10.0*dt))
	var now:=float(party.state.elapsed)
	var budget:=moved
	if moved>credit+.05:
		row.overshoots=int(row.get("overshoots",0))+1;row.overshoot_at=now;row.withheld=int(row.get("withheld",0))+1
		if int(row.overshoots)>=OVERSHOOT_LIMIT:
			_send_back(id,row,expected);return
		budget=credit
	elif now-float(row.get("overshoot_at",-99.0))>OVERSHOOT_FORGET:row.overshoots=0
	row.credit=maxf(0,credit-budget)
	# Fresh motion ends the packet gap. Only carry a little timing slack
	# into the next sample, so a slow stretch cannot fund a later sprint.
	if moved > .001:
		row.credit=minf(row.credit,bound*MOVING_WINDOW)
	var p:=course.project(Vector2(at.x,at.z),float(row.s),PROJECT_WINDOW)
	var old:=float(row.s)
	# Arc length may outrun the metres travelled on the inside of a bend, never by much.
	var gain:=clampf(p.x-old,-budget,budget if budget<moved else budget*ARC_SLACK+.5)
	row.tracked=absf(p.y)<=maxf(course.half(p.x,-1),course.half(p.x,1))+2.5
	if row.tracked:row.s=old+maxf(0,gain);row.lat=p.y;row.untracked=0.0
	else:
		row.untracked=float(row.get("untracked",0))+dt
		if float(row.untracked)>UNTRACKED_LIMIT:_send_back(id,row,expected);return
	var sample_t:=float(row.get("last_t",now-dt))
	row.last=[at.x,at.y,at.z]
	if moved>.0005:row.last_t=now
	if old<course.finish_s and float(row.s)>=course.finish_s:
		# Interpolate across the whole interval since the previous position sample, so a
		# guest whose packet arrived after a gap is timed at its true crossing.
		var fraction:=clampf((course.finish_s-old)/maxf(.0001,float(row.s)-old),0,1)
		var when:=maxf(0,lerpf(minf(sample_t,now-dt),now,fraction))
		row.finish=when;party.state.roster[id].finish=when
		var d: Dictionary=data()
		if float(d.first_finish)<0:d.first_finish=float(d.race_t)
		d.finish_seq=int(d.finish_seq)+1;d.finishes.append({"seq":d.finish_seq,"id":id,"at":at,"time":when})
		while d.finishes.size()>8:d.finishes.pop_front()

func _send_back(id: String,row: Dictionary,expected: Vector3):
	row.credit=0.0;row.tracked=false;row.rejects=int(row.rejects)+1;data().rejects=int(data().rejects)+1
	row.pending=true;row.since=0.0;row.overshoots=0;row.untracked=0.0
	party._effect(id,"duck_reset",expected,Vector2(float(row.s),float(row.lat)))

## The fastest an honest duck can move here (m/s): the fast thread's water plus every
## speed a duck can add; the cascade keeps the motion model's hard ceiling.
func speed_bound(s: float) -> float:
	if s>course.lip_s-3.0 and s<course.base_s+6.0:return MOTION.MAX_SPEED+3.0
	return absf(course.current(s,course.thread(s)).x)+MOTION.MAX_REL+MOTION.BURST_SPEED+MOTION.BOOST_SPEED+MOTION.CATCHUP_MAX+MOTION.SLIPSTREAM+BOUND_MARGIN

func _bumps(riders: Dictionary):
	var ids: Array=party.state.roster.keys()
	var now:=float(party.state.elapsed)
	for i in ids.size():
		var a: String=ids[i];var ra: Node3D=riders.get(a)
		if not is_instance_valid(ra) or bool(_row(a).pending) or float(_row(a).finish)>=0:continue
		for j in range(i+1,ids.size()):
			var b: String=ids[j];var rb: Node3D=riders.get(b)
			if not is_instance_valid(rb) or bool(_row(b).pending) or float(_row(b).finish)>=0:continue
			var delta:=rb.global_position-ra.global_position
			var flat:=Vector2(delta.x,delta.z);var dist:=flat.length()
			if dist>BUMP_RADIUS or dist<.001 or absf(delta.y)>.9:continue
			var key:=i*16+j
			if float(_bump_ready.get(key,-1.0))>now:continue
			var n:=flat/dist
			var va: Vector2=_velocity.get(a,Vector2.ZERO);var vb: Vector2=_velocity.get(b,Vector2.ZERO)
			var closing:=(va-vb).dot(n)
			if closing<BUMP_SOFT:continue
			_bump_ready[key]=now+BUMP_COOLDOWN
			var hard:=closing>=BUMP_HARD
			var victim:=b if va.dot(n)>=vb.dot(-n) else a
			var attacker:=a if victim==b else b
			var away:=n if victim==b else -n
			var mid:=(ra.global_position+rb.global_position)*.5
			party._effect(victim,"duck_bump",mid,away*(2.6 if hard else 1.2),str(SPIN_TIME if hard else 0.0))
			party._effect(attacker,"duck_bump",mid,-away*(.8 if hard else 1.2),"0")
			if hard:_row(victim).spins=int(_row(victim).spins)+1;party.state.roster[victim].duck_spins=int(_row(victim).spins)
			_row(attacker).bumps=int(_row(attacker).bumps)+1;party.state.roster[attacker].duck_bumps=int(_row(attacker).bumps)
			var d: Dictionary=data();d.bump_seq=int(d.bump_seq)+1
			d.bumps.append({"seq":d.bump_seq,"at":mid,"victim":victim,"attacker":attacker,"hard":hard})
			while d.bumps.size()>8:d.bumps.pop_front()

## Owner side of the host's effects (the rider's own peer moves its own duck).
## Hub hook: the owner moves its own duck for duck_* effects (true = handled).
func apply_effect(rider: Node,kind: String,_at: Vector3,push: Vector2,extra: String) -> bool:
	if not kind.begins_with("duck_"):return false
	if not rider.is_multiplayer_authority():return true
	var body:=_body(rider)
	if body==null:return true
	if kind=="duck_bump":
		body.vel+=push
		var spin:=float(extra) if extra.is_valid_float() else 0.0
		if spin>0:body.spin_t=maxf(body.spin_t,spin);body.spin_dir=1.0 if push.x>=0 else -1.0
	elif kind=="duck_reset" and push.is_finite():
		body.s=push.x;body.lat=push.y;body.pos=course.world(push.x,push.y);body.vel=course.current_world(push.x,push.y);body.air=false;body.vy=0
		rider.global_position=body.pos
	return true

static func launch_xz(_kind: String,_course: String,_round: int) -> Vector2: return bank_xz() # riders arrive on the RiverPlace bank, never in the river

## Hub hook (stage end, every peer): the rider stops being a duck and keeps nothing of the Derby.
func release_rider(rider: Node):
	_hide_rider(rider,false)
	for key in ["duck_derby_game","duck_derby_faced","duck_derby_thrown","duck_steer_flip","duck_cam","duck_body"]:
		if rider.has_meta(key):rider.remove_meta(key)

func _update_places():
	var order:=ranking()
	var d: Dictionary=data()
	for i in order.size():_row(str(order[i])).place=i+1
	if not order.is_empty():
		var lead:=str(order[0])
		if lead!=str(d.lead) and float(d.race_t)>4.0 and str(d.lead)!="":d.lead_changes=int(d.lead_changes)+1
		d.lead=lead;d.lead_s=float(_row(lead).s)

func ranking() -> Array:
	var order: Array=party.state.roster.keys()
	order.sort_custom(ahead)
	return order

func _check_victory():
	var d: Dictionary=data()
	var all_done:=true
	for id: String in party.state.roster:
		if float(_row(id).finish)<0 and not bool(party.state.roster[id].get("eliminated",false)):all_done=false
	var late:=float(d.first_finish)>=0 and float(d.race_t)-float(d.first_finish)>GRACE
	if all_done or late or float(party.state.remaining)<=VICTORY_SECONDS+1.0:
		var order:=ranking()
		d.phase="victory";d.victory_left=VICTORY_SECONDS;d.winner=str(order[0]) if not order.is_empty() else ""
		if d.winner!="":party.state.roster[d.winner].duck_wins=1
		for i in order.size():party.state.roster[str(order[i])].points=placement_points(i,order.size())
		party.set_clock(VICTORY_SECONDS+2.0)
		for id: String in party.state.roster:
			var rider: Node3D=party._riders().get(id)
			if is_instance_valid(rider):_row(id).final=[rider.global_position.x,rider.global_position.y,rider.global_position.z]
		party._publish()

func finished() -> bool:
	return phase()=="victory" and float(data().get("victory_left",1))<=0

func ahead(a: String,b: String) -> bool:
	var ra: Dictionary=party.state.roster[a].get("duck",{});var rb: Dictionary=party.state.roster[b].get("duck",{})
	var fa:=float(ra.get("finish",-1));var fb:=float(rb.get("finish",-1))
	if fa>=0 or fb>=0:
		if fa<0:return false
		if fb<0:return true
		if not is_equal_approx(fa,fb):return fa<fb
	var sa:=float(ra.get("s",0));var sb:=float(rb.get("s",0))
	return sa>sb if not is_equal_approx(sa,sb) else a.naturalnocasecmp_to(b)<0

## Placement points per duck (last place 1, +1 per place), summed per team and
## scaled to the larger team when sides are uneven (practice crews).
func team_score(team: int) -> float:
	var order:=ranking();var count:=order.size()
	var totals:=[0.0,0.0];var members:=[0,0]
	for i in count:
		var t: int=party.team_of(str(order[i]))
		if t<0 or t>1:continue
		totals[t]+=float(placement_points(i,count));members[t]+=1
	if members[team]==0:return 0.0
	var size:=maxi(members[0],members[1])
	var score: float=totals[team]*float(size)/float(members[team])
	# 2v2 placement totals can tie (4+1 = 3+2): the winning duck's team takes it.
	if count>1 and party.team_of(str(order[0]))==team:score+=TIE_BREAK
	return score

## Placement points: last place POINTS_BASE, +1 per place above.
static func placement_points(index: int,count: int) -> int: return count-index-1+POINTS_BASE

func status(id: String) -> String:
	if not party.state.roster.has(id):return "Spectating"
	var row: Dictionary=party.state.roster[id].get("duck",{})
	var count: int=party.state.roster.size()
	match phase():
		"toss":return "THROW YOUR DUCK!" if not bool(row.get("tossed",false)) else ("GREAT THROW!" if bool(row.get("great",false)) else "Duck in! Wait for the horn")
		"victory":return "%s wins!" % party.participant_name(str(data().get("winner","")))
	var place:=int(row.get("place",1))
	if float(row.get("finish",-1))>=0:return "%s · FINISH %.1fs" % [_ordinal(place),float(row.finish)]
	var s:=float(row.get("s",0))
	var units=preload("res://ui/units.gd")
	var where:="%s to the falls" % units.distance(maxf(0,course.lip_s-s)) if s<course.lip_s else "OVER THE FALLS!" if s<course.base_s else "%s to go" % units.distance(maxf(0,course.finish_s-s))
	return "%s/%d · %s" % [_ordinal(place),count,where]

static func _ordinal(n: int) -> String:
	return "%d%s" % [n,"st" if n%10==1 and n%100!=11 else "nd" if n%10==2 and n%100!=12 else "rd" if n%10==3 and n%100!=13 else "th"]

func bot_goal(id: String,_rider: Node3D) -> Vector3:
	var row: Dictionary=party.state.roster.get(id,{}).get("duck",{})
	return course.world(float(row.get("s",course.start_s))+8.0,course.thread(float(row.get("s",course.start_s))+8.0))

func bot_controls(id: String,rider: Node3D,controls: Dictionary,dt: float,level: Dictionary):
	BOTS.controls(self,id,rider,controls,dt,level)

# ---- owner-side drive (called from player.gd through drive()) -------------------------
static func drive(rider: Node,dt: float) -> bool:
	var ref: Variant=rider.get_meta("duck_derby_game") if rider.has_meta("duck_derby_game") else null
	var game: RefCounted=ref.get_ref() if ref is WeakRef else null
	if game==null or not is_instance_valid(game.party) or game.party.state.get("kind","")!=KIND:return false
	return game.drive_rider(rider,dt)

func _body(rider: Node) -> MOTION.Body:
	var body: Variant=rider.get_meta("duck_body") if rider.has_meta("duck_body") else null
	if body is MOTION.Body and body.round_id==int(party.state.get("round",-1)):return body
	return null

func drive_rider(rider: Node,dt: float) -> bool:
	var id: String=party._id(rider)
	if not party.state.roster.has(id) or not course.ok:return false
	var row: Dictionary=party.state.roster[id].get("duck",{})
	var ui: Node=party.get_node_or_null("/root/ControllerUI")
	var blocked: bool=(ui!=null and ui.blocks_gameplay()) or party.get_tree().paused
	match phase():
		"toss":
			rider.velocity=Vector3.ZERO;rider.speed=0.0
			if not blocked and not bool(row.get("tossed",false)) and _throw_pressed(rider):
				var power:=meter(_toss_clock,int(row.get("lane",0)))
				rider.set_meta("duck_derby_thrown",int(party.state.round))
				if _host():toss(id,power)
				else:party.round_action_up.rpc_id(1,id,"use",int(party.state.round),encode_power(power))
			if rider.has_method("_follow_cam"):rider._follow_cam(dt)
			return true
		"victory":
			if id==str(data().get("winner","")):
				_podium(rider)
				if rider.has_method("_follow_cam"):rider._follow_cam(dt)
				return true
	if phase() not in ["race","victory"]:return false
	var body:=_body(rider)
	if body==null:
		body=MOTION.Body.new();body.round_id=int(party.state.round)
		var land: Array=row.get("land",[course.start_s,0.0])
		body.place(course,float(land[0]),float(land[1]))
		if bool(row.get("great",false)):body.boost_t=GREAT_BOOST
		rider.set_meta("duck_body",body)
	var input:=_input
	input.steer=0.0;input.paddle=0.0;input.burst=false;input.hop=false
	if not blocked and phase()=="race":
		var raw: float=rider._iax("move_left","move_right")
		input.steer=raw if rider.get_meta("party_bot",false) else screen_steer(rider,raw,body.s)
		input.paddle=rider._iax("move_back","move_forward")
		input.burst=rider._ijp("sprint") or rider._ijp("use") or (rider.has_method("party_fire_pressed") and rider.party_fire_pressed())
		input.hop=rider._ijp("jump")
	_others.clear()
	var riders:=riders_now()
	for other_id: String in party.state.roster:
		if other_id==id:continue
		var other: Node3D=riders.get(other_id)
		if is_instance_valid(other) and not other_id==str(data().get("winner","_")):_others.append(other.global_position)
	_env.clock=_local_clock;_env.others=_others;_env.lead_s=float(data().get("lead_s",body.s))
	var events:=MOTION.step(body,input,dt,course,_env,_events)
	rider.global_position=body.pos
	rider.rotation.y=body.yaw
	rider.velocity=Vector3(body.vel.x,body.vy,body.vel.y)
	rider.speed=body.vel.length()
	if is_instance_valid(_visuals) and not events.is_empty():_visuals.local_events(id,body,events)
	if rider.has_method("_follow_cam") and not rider.get_meta("party_bot",false):
		var zone:=course.zone(body.s)
		rider._follow_cam(dt,Vector3(0,0,11.0) if zone in ["approach","falls"] else Vector3(0,0,7.5))
		_chase_camera(rider,body,dt)
	return true

## Chase camera for an owned duck. The player's rig follows the city ground; here the
## lens stays above the derby water, never inside or hugging a bridge soffit (it drops
## to a low river-relative line under decks), and over the falls it swings to a low
## downstream angle looking back up the cascade, then eases back behind the duck.
func _chase_camera(rider: Node,body: MOTION.Body,dt: float):
	var xf: Variant=rider.get("cam_xf")
	if not xf is Transform3D:return
	var target:=body.pos+Vector3.UP*.7
	var want: Vector3=xf.origin
	want.y=maxf(want.y,maxf(course.surface(body.s),body.pos.y)+CAM_CLEAR)
	var space: PhysicsDirectSpaceState3D=party.get_world_3d().direct_space_state if party.is_inside_tree() else null
	if space:
		_exclude.clear()
		for actor in riders_now().values():
			if actor is CollisionObject3D:_exclude.append(actor.get_rid())
		if not space.intersect_ray(PhysicsRayQueryParameters3D.create(target,want+(want-target).normalized()*CAM_SOFFIT,1,_exclude)).is_empty():
			var low:=target-course.forward3(body.s)*CAM_LOW_BACK+Vector3.UP*CAM_LOW_UP
			var blocked: Dictionary=space.intersect_ray(PhysicsRayQueryParameters3D.create(target,low,1,_exclude))
			want=low if blocked.is_empty() else target.lerp(blocked.position,.75)
	var previous: Variant=rider.get_meta("duck_cam") if rider.has_meta("duck_cam") else null
	if previous is Vector3 and previous.distance_to(want)<25.0:want=previous.lerp(want,1.0-exp(-CAM_EASE*dt))
	rider.set_meta("duck_cam",want)
	var chase:=Transform3D(Basis.looking_at(target-want,Vector3.UP) if want.distance_squared_to(target)>.01 else xf.basis,want)
	var w:=falls_weight(body.s)
	if w>0.0:chase=chase.interpolate_with(falls_view(body.pos),w)
	rider.cam_xf=chase
	var camera: Variant=rider.get("cam")
	if camera is Camera3D and is_instance_valid(camera):camera.global_transform=chase

## 0 on the river, 1 from just before the lip until the ducks are in the plunge pool.
func falls_weight(s: float) -> float:
	var into:=smoothstep(course.lip_s-FALLS_CAM_IN,course.lip_s-1.0,s)
	var out:=1.0-smoothstep(course.base_s+3.0,course.base_s+FALLS_CAM_OUT,s)
	return minf(into,out)
## The postcard: low in the plunge pool, looking back up the cascade, leaning toward the duck.
func falls_view(focus: Vector3) -> Transform3D:
	# The lens backs down the pool ahead of the duck, so the duck stays big in frame.
	var s_focus:=course.project(Vector2(focus.x,focus.z),course.lip_s,60.0).x
	var anchor_s:=clampf(s_focus+FALLS_CAM_LEAD,course.lip_s+FALLS_CAM_LEAD*.6,course.base_s+FALLS_CAM_BACK)
	var anchor:=course.world(anchor_s,0)
	anchor.y=maxf(anchor.y,course.surface(anchor_s))+FALLS_CAM_UP
	var look:=course.world(course.lip_s+(course.base_s-course.lip_s)*.3,0).lerp(focus,.5)
	return Transform3D(Basis.looking_at(look-anchor,Vector3.UP),anchor)

## HUD control hints: only the verb that applies now, with the burst charges as pips.
func hud_entries(own: Node) -> Array:
	if phase()=="toss":return [["use","Toss"]]
	var pips:=""
	var body:=_body(own) if is_instance_valid(own) else null
	var full:=int(floor(body.stamina)) if body else int(MOTION.BURST_STAMINA)
	for i in int(MOTION.BURST_STAMINA):pips+="●" if i<full else "○"
	return [["use","Burst "+pips],["jump","Hop"]]

## Steering follows the screen: while the view looks back upstream (the falls camera,
## a Shared frame) stick-right still means screen-right. The flip is latched on stick
## release, so a held direction never reverses under the player's thumb mid-swing.
## One rider lookup per physics frame (party._riders() builds a fresh merged dictionary).
var _riders_cache: Dictionary={}
var _riders_frame:=-1
var _riders_round:=-1
func riders_now() -> Dictionary:
	var frame:=Engine.get_physics_frames();var round_id:=int(party.state.get("round",-1))
	var stale: bool=frame!=_riders_frame or round_id!=_riders_round or _riders_cache.size()!=party.state.get("roster",{}).size()
	if not stale:
		for rider in _riders_cache.values():
			if not is_instance_valid(rider):stale=true;break
	if stale:_riders_cache=party._riders();_riders_frame=frame;_riders_round=round_id
	return _riders_cache

func screen_steer(rider: Node,raw: float,s: float) -> float:
	var flip:=float(rider.get_meta("duck_steer_flip")) if rider.has_meta("duck_steer_flip") else 0.0
	if absf(raw)<STEER_LATCH or flip==0.0:
		flip=_view_flip(rider,s);rider.set_meta("duck_steer_flip",flip)
	return raw*flip
func _view_flip(rider: Node,s: float) -> float:
	var arena: Variant=party.get("_arena_camera")
	var basis: Basis
	if arena is Node and is_instance_valid(arena) and arena.enabled():basis=arena.camera.global_basis
	elif rider.get("cam_xf") is Transform3D:basis=rider.cam_xf.basis
	else:return 1.0
	var look:=-basis.z
	return -1.0 if Vector2(look.x,look.z).dot(course.forward(s))<0.0 else 1.0

static func _throw_pressed(rider: Node) -> bool:
	return rider._ijp("use") or rider._ijp("jump") or rider._ijp("sprint") or (rider.has_method("party_fire_pressed") and rider.party_fire_pressed())

## The winner climbs out onto the bank beside the finish to celebrate.
func _podium(rider: Node):
	var spot:=podium()
	if rider.global_position.distance_to(spot.at)>.5:
		rider.global_position=spot.at;rider.velocity=Vector3.ZERO;rider.speed=0.0
		rider.rotation.y=atan2(-spot.facing.x,-spot.facing.z)
		if rider.get("_cam_fresh")!=null:rider._cam_fresh=true
func podium() -> Dictionary:
	var s:=course.finish_s+3.0
	var side:=course.bank_side
	var lat:=(course.half(s,side)+1.6)*side
	var at:=course.world(s,lat)
	var ground: Vector3=party._ground(Vector2(at.x,at.z))-Vector3.UP*1.2
	at.y=ground.y if is_finite(ground.y) and absf(ground.y-at.y)<6.0 and ground.y>at.y else at.y+.6
	var facing:=course.world(s,0)-at;facing.y=0
	return {"at":at,"facing":facing.normalized() if facing.length_squared()>.01 else Vector3.FORWARD}

func local_lane(id: String) -> int:
	return int(party.state.get("roster",{}).get(id,{}).get("duck",{}).get("lane",party.state.get("roster",{}).keys().find(id)))
func toss_clock() -> float: return _toss_clock
func camera_points() -> Array:
	return [course.world(course.start_s,0),course.world(course.lip_s,0),course.world(course.finish_s,0)]

## Shared-view framing: look downstream along the river at the local ducks.
func arena_transform(points: Array,aspect: float) -> Transform3D:
	if points.is_empty() or not course.ok:return Transform3D(Basis.IDENTITY,Vector3.INF)
	var centre:=Vector3.ZERO
	for p: Vector3 in points:centre+=p
	centre/=points.size()
	var p2:=course.project_global(Vector2(centre.x,centre.z))
	var zone:=course.zone(p2.x)
	var f:=course.forward3(p2.x+6.0)
	var pitch:=deg_to_rad(52.0 if zone in ["approach","falls"] else 40.0)
	var back:=(-f*cos(pitch)+Vector3.UP*sin(pitch)).normalized()
	var basis:=Basis.looking_at(-back,Vector3.UP)
	var vertical:=tan(deg_to_rad(26.0))*.78;var horizontal:=vertical*maxf(.1,aspect)
	var distance:=11.0 if zone in ["approach","falls"] else 8.0
	var inverse:=basis.inverse()
	for p: Vector3 in points:
		var local: Vector3=inverse*(p-centre)
		distance=maxf(distance,local.z+maxf(absf(local.x)/horizontal,absf(local.y)/vertical))
	distance=clampf(distance,12.0,46.0)
	var best:=Transform3D(basis,centre+back*(distance+2.0))
	var lead:=-INF
	for p: Vector3 in points:lead=maxf(lead,course.project(Vector2(p.x,p.z),p2.x,40.0).x)
	var w:=falls_weight(lead)
	if w>0.0:return best.interpolate_with(falls_view(centre),w)
	# Scenery (bridges over the river) between lens and pack: climb steeper until clear.
	var space: PhysicsDirectSpaceState3D=party.get_world_3d().direct_space_state if party.is_inside_tree() else null
	if space==null:return best
	_exclude.clear()
	for rider in party._riders().values():
		if rider is CollisionObject3D:_exclude.append(rider.get_rid())
	# Under a deck (the Main Street arch) the clear view is a low chase line beneath it.
	for option: Vector2 in SHARED_VIEWS:
		var tilt:=pitch if option.x<0 else deg_to_rad(option.x);var reach:=distance if option.y<=0 else minf(distance,option.y)
		var back2:=(-f*cos(tilt)+Vector3.UP*sin(tilt)).normalized()
		var xf:=Transform3D(Basis.looking_at(-back2,Vector3.UP),centre+back2*(reach+2.0))
		var query:=PhysicsRayQueryParameters3D.create(xf.origin,centre+Vector3.UP*.8,1,_exclude)
		if space.intersect_ray(query).is_empty():return xf
	return best
