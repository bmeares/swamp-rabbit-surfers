extends RefCounted
# Duck Derby CPU riders (host). They fill the same synthetic controls a pad would:
# a timed toss with difficulty-scaled accuracy, then steer for the fast thread,
# dodge or hop rocks and logs, pick a falls chute by nerve, paddle-burst on the
# straights and nudge rivals when alongside.
const MOTION=preload("res://party/duck_derby_motion.gd")
# difficulty: toss error (power), chute preference, paddle, burst stamina floor, rock awareness, hop skill
const SKILL:={
	"easy":{"toss_error":.22,"chute":"safe","paddle":.35,"burst_floor":2.6,"look":7.0,"miss":.3,"hop":.25,"bump":.0,"gain":.7},
	"normal":{"toss_error":.11,"chute":"mid","paddle":.65,"burst_floor":1.6,"look":8.0,"miss":.1,"hop":.6,"bump":.35,"gain":1.0},
	"hard":{"toss_error":.045,"chute":"fast","paddle":1.0,"burst_floor":1.0,"look":11.0,"miss":0.0,"hop":.9,"bump":.7,"gain":1.25},
}

const LOOK_SCALE:=1.4 # b95: the faster river (duck_derby_course.gd FLOW_*) gives a CPU the same reaction time per metre
const CHUTE_ODDS:={"easy":[.05,.3,.65],"normal":[.3,.45,.25],"hard":[.7,.25,.05]} # fast, mid, safe

static func level_name(level: Dictionary) -> String:
	var pace:=float(level.get("pace",.82))
	return "easy" if pace<.72 else "normal" if pace<.92 else "hard"

static func controls(game: RefCounted,id: String,rider: Node3D,out: Dictionary,_dt: float,level: Dictionary):
	var memory: Dictionary=rider.get("decisions") if rider.get("decisions") is Dictionary else {}
	var skill: Dictionary=SKILL[level_name(level)]
	var seed:=float(posmod(id.hash(),997))/997.0
	var row: Dictionary=game.party.state.roster[id].get("duck",{})
	if game.phase()=="toss":
		_toss(game,row,memory,skill,seed,out)
		return
	if game.phase()!="race":return
	var body: MOTION.Body=game._body(rider)
	if body==null or body.finished:return
	var course: RefCounted=game.course
	var lip: float=course.lip_s
	var look:=float(skill.look)*LOOK_SCALE
	var target: float=course.thread(body.s+look*.6)
	# Pick a falls chute once the approach opens.
	if body.s>course.lip_s-course.APPROACH and body.s<course.base_s:
		if not memory.has("duck_chute") or int(memory.get("duck_round",-1))!=body.round_id:
			# Nerve by difficulty, varied per rider: easy mostly safe, hard mostly the rocky run.
			var odds: Array=CHUTE_ODDS[level_name(level)]
			var roll:=fposmod(float(row.get("lane",0))*.37+seed*.3+float(body.round_id)*.21,1.0)
			var pick:="fast" if roll<float(odds[0]) else "mid" if roll<float(odds[0])+float(odds[1]) else "safe"
			memory.duck_chute=pick;memory.duck_round=body.round_id
		for chute: Dictionary in course.chutes:
			if chute.kind==memory.duck_chute:target=(float(chute.lat0)+float(chute.lat1))*.5
	var limits: Vector2=course.lat_limits(body.s)
	target=clampf(target,limits.x+.4,limits.y-.4)
	var hop:=false
	# Rocks and whirlpools ahead: steer round, or hop if skilled and close.
	for rock: Dictionary in course.rocks:
		var ahead:=float(rock.s)-body.s
		if ahead<0 or ahead>look:continue
		# Less attentive riders simply don't see some rocks coming (easy: about a third).
		if fposmod(float(rock.s)*.37+seed*5.3,1.0)<float(skill.miss):continue
		var clear: float=float(rock.r)+course.DUCK_RADIUS+.5
		if absf(target-float(rock.lat))<clear or absf(body.lat-float(rock.lat))<clear*.8:
			if ahead<2.6 and seed+float(skill.hop)>1.0 and rock.chute!="divider":hop=true
			else:target=float(rock.lat)+clear*(1.0 if body.lat>=float(rock.lat) else -1.0)
	for pool: Dictionary in course.whirlpools:
		var ahead:=float(pool.s)-body.s
		if ahead>-2 and ahead<look+4 and absf(target-float(pool.lat))<float(pool.r)+.8:
			target=float(pool.lat)+(float(pool.r)+1.0)*(1.0 if target>=float(pool.lat) else -1.0)
	for i in course.logs.size():
		var log_at: float=course.log_s(i,game.clock())
		if log_at-body.s<-1.0 or log_at-body.s>look:continue
		var pose: Dictionary=course.log_pose(i,game.clock())
		var ahead:=float(pose.s)-body.s
		if ahead>0 and ahead<2.4 and absf(float(pose.lat)-body.lat)<2.0 and seed+float(skill.hop)>.9:hop=true
		elif ahead>-1.0 and ahead<look:
			var log_clear: float=float(course.logs[i].len)*.5+course.DUCK_RADIUS+.5
			if absf(target-float(pose.lat))<log_clear or absf(body.lat-float(pose.lat))<log_clear*.8:
				target=float(pose.lat)+log_clear*(1.0 if body.lat>=float(pose.lat) else -1.0)
	# Nudge a rival when alongside.
	var party: Node=game.party
	if float(skill.bump)>0 and fposmod(game.clock()+seed*7.0,5.0)<float(skill.bump)*2.0:
		for other_id: String in party.state.roster:
			if other_id==id:continue
			var other: Dictionary=party.state.roster[other_id].get("duck",{})
			if absf(float(other.get("s",0))-body.s)<1.6 and absf(float(other.get("lat",0))-body.lat)<2.6 and float(other.get("finish",-1))<0:
				target=float(other.get("lat",0));break
	target=clampf(target,limits.x+.3,limits.y-.3)
	var error: float=target-body.lat
	var steer:=clampf(error*.75*float(skill.gain)-body.vel.dot(course.right(body.s))*.28,-1,1)
	if absf(error)<.25:steer*=.4
	out.move_right=maxf(steer,0);out.move_left=maxf(-steer,0)
	out.move_forward=float(skill.paddle)
	# Paddle bursts on a clear straight, out of a slow patch, and into the falls.
	var slow:=body.progress_rate<1.2
	var falls_run: bool=body.s>course.lip_s-18 and body.s<course.lip_s
	var want_burst:=body.stamina>=float(skill.burst_floor) and (slow or falls_run or fposmod(game.clock()+seed*3.0,4.0)<.05)
	var held: bool=bool(memory.get("duck_burst",false))
	if want_burst and not held:out.sprint=1.0
	memory.duck_burst=want_burst and not held
	var hop_held: bool=bool(memory.get("duck_hop",false))
	if hop and not hop_held and not body.air:out.jump=1.0
	memory.duck_hop=hop and not hop_held

static func _toss(game: RefCounted,row: Dictionary,memory: Dictionary,skill: Dictionary,seed: float,out: Dictionary):
	if bool(row.get("tossed",false)):return
	var round_id:=int(game.party.state.get("round",0))
	if int(memory.get("toss_round",-1))!=round_id:
		memory.toss_round=round_id
		var sweet: float=(game.GREAT_LO+game.GREAT_HI)*.5
		memory.toss_target=clampf(sweet+(seed*2.0-1.0)*float(skill.toss_error),.05,.98)
		memory.toss_wait=.9+seed*2.6
		memory.toss_press=false
	var t: float=game.toss_clock()
	if t<float(memory.toss_wait):return
	var now: float=game.meter(t,int(row.get("lane",0)))
	var press: bool=absf(now-float(memory.toss_target))<.05 or t>game.TOSS_SECONDS-.6
	if press and not bool(memory.get("toss_press",false)):out.use=1.0
	memory.toss_press=press
