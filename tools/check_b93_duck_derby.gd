extends "res://../tools/check_b81_party_ui.gd"
# b93 Duck Derby: pure current field + duck motion, toss (meter, encoded guest power,
# auto-throw), host progress validation (teleports rejected), bump/spin, photo finish,
# team placement scoring, Party Games lineup/finale, kind registration and session
# config round trip, victory split lifetime.
#   tools/run_check.sh --timeout=400 check_b93_duck_derby
const COURSE=preload("res://party/duck_derby_course.gd")
const MOTION=preload("res://party/duck_derby_motion.gd")
const DERBY=preload("res://party/duck_derby.gd")
func check(value: bool,label: String,detail: Variant=""):
	checks+=1;failures+=int(not value)
	print("DUCK93 ","PASS " if value else "FAIL ",label,"" if value else " "+str(detail))

func run():
	for node in root.get_children():node.process_mode=Node.PROCESS_MODE_DISABLED
	pure_course()
	pure_motion()
	registration()
	fixture=load("res://../tools/party_bots_fixture.gd")
	for view in ["shared","split"]:
		await setup(2);party.name="Party"
		await toss_and_race(view)
		await clear()
	await setup(1);party.name="Party"
	await cup_finale()
	await clear()
	print("DUCK93_RESULT ",checks," checks ",failures," failures");quit(1 if failures else 0)

func pure_course():
	var c: COURSE=COURSE.new()
	check(c.load_data(),"baked river corridor loads from res://data/party_duck_derby.json")
	check(c.start_s<c.lip_s and c.lip_s<c.base_s and c.base_s<c.finish_s and c.finish_s<c.end_s,"marks run start < lip < falls base < finish < end",[c.start_s,c.lip_s,c.base_s,c.finish_s,c.end_s])
	check(c.surface(c.lip_s-2)-c.surface(c.base_s+2)>8.0,"the falls drop the water surface by more than 8 m",c.surface(c.lip_s-2)-c.surface(c.base_s+2))
	check(c.bank.size()>=6,"six toss spots on the RiverPlace bank")
	var finite:=true;var thread_faster:=true;var downstream:=true
	var s:=c.start_s
	while s<c.finish_s:
		var lim:=c.lat_limits(s)
		for k in 9:
			var lat:=lerpf(lim.x,lim.y,k/8.0);var v:=c.current(s,lat)
			finite=finite and v.is_finite()
		var t:=c.current(s,c.thread(s)).x;var edge:=c.current(s,lim.x).x
		if s<c.lip_s-c.APPROACH and not c.rocks.any(func(r):return absf(float(r.s)-s)<5) and not c.whirlpools.any(func(p):return absf(float(p.s)-s)<5):
			thread_faster=thread_faster and t>edge
			downstream=downstream and t>.5
		s+=1.0
	check(finite,"current(s,lat) is finite over the whole corridor")
	check(thread_faster,"the fast thread beats the slack edge on open reaches")
	check(downstream,"the thread always carries ducks downstream")
	check(c.current(c.lip_s-3,c.thread(c.lip_s-3)).x>c.current(c.start_s+30,c.thread(c.start_s+30)).x,"the river speeds up toward the lip")
	check(c.chutes.size()==3 and c.chutes.map(func(x):return x.kind)==["fast","mid","safe"],"three falls chutes: fast, middle, safe")
	var fast:=c.current(c.lip_s-1,(float(c.chutes[0].lat0)+float(c.chutes[0].lat1))*.5).x
	var safe:=c.current(c.lip_s-1,(float(c.chutes[2].lat0)+float(c.chutes[2].lat1))*.5).x
	check(fast>safe,"the fast chute runs faster than the safe chute",[fast,safe])
	check(c.crumbs.size()>20,"bread crumbs mark the fast line",c.crumbs.size())

## Step bare bodies (no input) from every lane through every chute: nobody leaves
## the river, sinks, or stalls for more than 2 s, and every duck reaches the finish.
func pure_motion():
	var c: COURSE=COURSE.shared()
	var lanes:=[]
	for chute: Dictionary in c.chutes:lanes.append(clampf((float(chute.lat0)+float(chute.lat1))*.5,c.lat_limits(c.lip_s).x+.4,c.lat_limits(c.lip_s).y-.4))
	var results:=[]
	for lane_lat: float in lanes:
		var b:=MOTION.Body.new();b.place(c,c.start_s,0.0)
		var inside:=true;var above:=true;var stall:=0.0;var worst_stall:=0.0;var t:=0.0;var last:=b.s;var chute_seen:={}
		var airborne_in_falls:=0.0
		while t<180.0 and not b.finished:
			var target:=c.thread(b.s+4) if b.s<c.lip_s-c.APPROACH*.8 or b.s>c.base_s else lane_lat
			var steer:=clampf((target-b.lat)*.8-b.vel.dot(c.right(b.s))*.3,-1,1)
			MOTION.step(b,{"steer":steer,"paddle":0.0},1.0/60,c,{"clock":t,"others":[],"lead_s":b.s})
			t+=1.0/60
			var lim:=c.lat_limits(b.s)
			inside=inside and b.lat>=lim.x-.01 and b.lat<=lim.y+.01
			above=above and b.pos.y>=c.surface(b.s)-.001
			if b.s-last<.3/60.0:stall+=1.0/60
			else:stall=0.0
			worst_stall=maxf(worst_stall,stall);last=b.s
			if c.in_cascade(b.s):
				chute_seen[c.chute_at(b.lat).get("kind","none")]=true
				if b.air:airborne_in_falls+=1.0/60
		results.append({"lane":lane_lat,"time":t,"finished":b.finished,"inside":inside,"above":above,"stall":worst_stall,"nudges":b.nudges,"bounces":b.bounces,"air":airborne_in_falls,"chutes":chute_seen.keys(),"rock_hits":b.rock_hits})
	print("DUCK93_PURE ",results)
	check(results.all(func(r):return r.finished),"a drifting duck reaches the finish down every chute")
	check(results.all(func(r):return r.inside and r.above),"no duck leaves the corridor or sinks below the water surface")
	check(results.all(func(r):return r.stall<2.0),"no stall longer than 2 s (the river nudges ducks back)",results.map(func(r):return r.stall))
	check(results.all(func(r):return r.air>.4 and r.bounces>=1),"ducks go airborne and bounce down the cascade",results.map(func(r):return [r.air,r.bounces]))
	check(results.all(func(r):return r.time>45 and r.time<90),"drift-only race time is in a sane window (b95 livelier river: 45-90 s, was 55-120 s)",results.map(func(r):return r.time))
	check(c.current(c.start_s+30,c.thread(c.start_s+30)).x>=4.0,"b95: the ordinary reach's fast thread runs at >= 4 m/s (was 3.0)",c.current(c.start_s+30,c.thread(c.start_s+30)).x)
	# Paddling + bursts are faster than drifting.
	var drift:=float(results[1].time)
	var b:=MOTION.Body.new();b.place(c,c.start_s,0.0);var t:=0.0
	while t<180 and not b.finished:
		MOTION.step(b,{"steer":clampf((c.thread(b.s+4)-b.lat)*.8,-1,1),"paddle":1.0,"burst":fmod(t,1.1)<1.0/60},1.0/60,c,{"clock":t,"others":[]})
		t+=1.0/60
	check(t<drift-6.0,"active paddling beats a passive drift by several seconds",[t,drift])
	print("DUCK93_PACE paddled=",snappedf(t,.01)," drift=",snappedf(drift,.01))
	check(t<60.0,"b95: a paddling duck finishes in under a minute (was ~65 s)",t)
	# Hop clears a rock; a rock hit spins.
	var rock: Dictionary=c.rocks.filter(func(r):return r.chute=="")[0]
	var h:=MOTION.Body.new();h.place(c,float(rock.s)-3.0,float(rock.lat))
	var hit:=false
	var hopped:=false
	for i in 120:
		var go:=not hopped and float(rock.s)-h.s<float(rock.r)+COURSE.DUCK_RADIUS+.9
		hopped=hopped or go
		var ev:=MOTION.step(h,{"hop":go},1.0/60,c,{"clock":0.0,"others":[]})
		hit=hit or ev.has("rock")
	check(not hit and h.hops==1,"a hop skips over a rock")
	var r:=MOTION.Body.new();r.place(c,float(rock.s)-2.2,float(rock.lat));r.vel=c.forward(r.s)*6.0
	var rocked:=false
	for i in 60:rocked=MOTION.step(r,{},1.0/60,c,{"clock":0.0,"others":[]}).has("rock") or rocked
	check(rocked and r.rock_hits>=1,"a fast rock hit bonks and spins")
	check(DERBY.decode_power(DERBY.encode_power(.73))>.729 and DERBY.decode_power(DERBY.encode_power(.73))<.731 and absf(DERBY.encode_power(.2).length()-1.0)<.001,"toss power survives the validated unit-aim encoding")
	check(DERBY.great(.75) and not DERBY.great(.3) and DERBY.meter(0.0,0)<.01 and absf(DERBY.meter(DERBY.METER_PERIOD*.5,0)-1.0)<.01,"triangle meter and great band")

func registration():
	var playlist=load("res://party/playlist.gd")
	var comp=load("res://party/competition.gd")
	check("duck_derby" in comp.CIRCUIT and "duck_derby" in playlist.CORE and comp.CIRCUIT.size()==7,"seventh kind registered (Practice picker + team scoring)")
	check(playlist.party_games(0).map(func(x):return x.kind)==["soccer","shootout","platform_climb","baseball","duck_derby"] and playlist.party_games(1).size()==5,"Party Games lineup closes on the Duck Derby")
	var cup=load("res://party/greenville_cup.gd")
	check(cup.MAX_EVENTS==5 and cup.weight(4)==2 and cup.weight(3)==1,"the double-points finale is the last event (the Derby)")
	check(ResourceLoader.exists("res://ui/party_previews/duck_derby.png"),"lobby preview image exists")
	check(comp.KINDS.display_name("duck_derby")=="Reedy River Duck Derby" and str(comp.KINDS.of("duck_derby").stage_goal).contains("duck"),"stage name and goal")
	var cfg=load("res://party/session_config.gd")
	check(cfg.write_saved("duck_derby","falls",{"format":"practice"}),"session config saves a Duck Derby practice")
	var back: Dictionary=cfg.read_saved()
	check(back.get("kind","")=="duck_derby" and back.get("course","")=="falls","session config round-trips the Derby",back)
	var f:=FileAccess.open(cfg.PATH,FileAccess.WRITE);f.store_string(JSON.stringify({"schema":5,"kind":"soccer","course":"unity","config":{"format":"cup"}}));f.close()
	check(cfg.read_saved().get("kind","")=="soccer","old saved configs still load")
	var venue: Dictionary=load("res://party/venues.gd").select("duck_derby",1)
	check(venue.name=="Reedy River Duck Derby" and Vector2(venue.at[0],venue.at[2]).distance_to(DERBY.start_xz())<1,"venue table points at RiverPlace")

func _step(frames: int):
	for i in frames:
		for rider in party._riders().values():
			if rider.get_meta("party_bot",false):rider._physics_process(1.0/60)
			else:rider._physics_process_body(1.0/60)
		party._physics_process(1.0/60)

func toss_and_race(view: String):
	var crew: Array=[{"type":"human","id":"1"},{"type":"human","id":"local2"},{"type":"bot","difficulty":"hard"},{"type":"bot","difficulty":"easy"}]
	check(party.start_round("duck_derby","falls",{"format":"practice","participants":crew,"arena_camera":view}),"Practice starts the Duck Derby ("+view+" view)")
	freeze();party.state.countdown=0.0;party.state.phase="playing";party._prepare()
	var game: RefCounted=party._game_module()
	check(game!=null and game.get_script().resource_path.ends_with("duck_derby.gd") and game.phase()=="toss","module dispatch and toss phase")
	var me: Node3D=main.me()
	check(me.party_stats.get("duck_derby",false) and me.global_position.distance_to(game.course.bank[0].at)<2.0,"riders line up on the RiverPlace bank holding their ducks",me.global_position)
	# The host-side encoded-power path used by guests' round_action_up.
	var second: Node3D=party._riders()["local2"]
	# A spoofed reading the meter never showed is replaced by the host's own reading.
	var lane2: int=int(party.state.roster["local2"].duck.lane)
	game._toss_clock=0.0
	var spoof_ok: bool=absf(game.plausible_power(.75,lane2)-.75)>.01
	check(spoof_ok,"the host refuses a toss power the guest's meter never showed")
	var t_great:=0.0
	while t_great<DERBY.METER_PERIOD and absf(DERBY.meter(t_great,lane2)-.75)>.004:t_great+=.002
	game._toss_clock=t_great+.3 # the reading arrives 0.3 s late
	second.set_meta("party_shot_aim",DERBY.encode_power(.75));party._action("local2","use");second.remove_meta("party_shot_aim")
	var row: Dictionary=party.state.roster["local2"].duck
	check(row.tossed and absf(float(row.power)-.75)<.01 and row.great,"a validated remote toss lands with the sender's meter reading (great throw)")
	var lat2:=float(row.land[1]);var thread: float=game.course.thread(float(row.land[0]))
	check(absf(lat2-thread)<1.2,"a great throw lands on the fast thread",[lat2,thread])
	_step(1)
	var power_before:=float(row.power);second.set_meta("party_shot_aim",DERBY.encode_power(.1));party._action("local2","use")
	check(float(party.state.roster["local2"].duck.power)==power_before,"a duck can only be thrown once")
	_step(roundi(DERBY.TOSS_SECONDS*60)+5)
	check(game.phase()=="race","the horn ends the toss")
	check(party.state.roster["1"].duck.tossed and is_equal_approx(float(party.state.roster["1"].duck.power),DERBY.AUTO_POWER),"a duck still in hand is auto-thrown at the horn")
	check(party.state.roster.values().all(func(r):return r.duck.tossed),"every duck is in the water")
	check(party.state.roster.keys().filter(func(id):return party._riders()[id].get_meta("party_bot",false)).all(func(id):return float(party.state.roster[id].duck.power)!=DERBY.AUTO_POWER),"CPU riders time their own throws")
	_step(60)
	var water:=true
	for id in party.state.roster:
		var r: Node3D=party._riders()[id];var p: Vector2=game.course.project_global(Vector2(r.global_position.x,r.global_position.z))
		water=water and absf(r.global_position.y-game.course.surface(p.x))<.8
	check(water,"after the horn every body floats on the river")
	var shown: Array=[]
	for rider_id in party.state.roster:
		var body3d: Node3D=party._riders()[rider_id]
		for node in body3d.find_children("*","GeometryInstance3D",true,false):
			if node.is_visible_in_tree() and not (node is Label3D):shown.append(str(body3d.get_path_to(node)))
	check(shown.is_empty(),"the rider model is hidden while the body is a duck",shown)
	# Teleport rejection.
	var bot: Node3D=party._riders()["bot3"];var before:=float(party.state.roster["bot3"].duck.s)
	bot.global_position=game.course.world(before+60,0)
	party._physics_process(1.0/60)
	var trow: Dictionary=party.state.roster["bot3"].duck
	check(int(trow.get("withheld",0))+int(trow.rejects)>=1 and float(trow.s)<before+game.speed_bound(before)*game.CREDIT_WINDOW+.5,"a teleport earns no more than the banked honest credit",{"withheld":trow.get("withheld"),"rejects":trow.rejects,"s":trow.s,"before":before,"pending":trow.pending,"phase":game.phase()})
	_step(90)
	check(float(party.state.roster["bot3"].duck.s)<before+40,"the rejected duck is sent back to its last validated spot",[before,party.state.roster["bot3"].duck.s])
	# Bump: drive two ducks into each other.
	var a: Node3D=party._riders()["1"];var b: Node3D=party._riders()["local2"]
	var ba: MOTION.Body=game._body(a);var bb: MOTION.Body=game._body(b)
	var s0:=ba.s+3.0
	ba.place(game.course,s0,-1.6);bb.place(game.course,s0,1.6)
	ba.vel+=game.course.right(s0)*5.0;bb.vel-=game.course.right(s0)*3.0
	for id in ["1","local2"]:
		var rr: Dictionary=party.state.roster[id].duck;var at: Vector3=game.course.world(s0,-1.6 if id=="1" else 1.6)
		rr.s=s0;rr.last=[at.x,at.y,at.z];rr.pending=false;rr.credit=5.0
	a.global_position=ba.pos;b.global_position=bb.pos
	var seq:=int(game.data().bump_seq)
	var rs: Vector2=game.course.right(s0)
	for i in 90:
		ba.vel+=rs*.45;bb.vel-=rs*.45
		_step(1)
		if i%3==0:print("DUCK93_BUMPTRACE ",i," d=",a.global_position.distance_to(b.global_position)," va=",game._velocity.get("1")," vb=",game._velocity.get("local2")," pend=",party.state.roster["1"].duck.pending,party.state.roster["local2"].duck.pending)
		if int(game.data().bump_seq)>seq:break
	check(int(game.data().bump_seq)>seq,"ducks that paddle into each other bump")
	var hard: Array=game.data().bumps.filter(func(e):return bool(e.hard))
	check(not hard.is_empty() and (ba.spin_t>0 or bb.spin_t>0),"a solid bump spins the victim",[game.data().bumps,ba.spin_t,bb.spin_t])
	await review_cases(game,view)
	# Photo finish: two ducks cross in the same host tick; interpolated times decide.
	var f: float=game.course.finish_s
	for pair in [["1",.2],["local2",.9]]:
		var id: String=pair[0];var rr: Dictionary=party.state.roster[id].duck;var r: Node3D=party._riders()[id]
		rr.s=f-float(pair[1]);var last: Vector3=game.course.world(f-float(pair[1]),0);rr.last=[last.x,last.y,last.z];rr.pending=false;rr.credit=5.0;rr.finish=-1.0
		r.global_position=game.course.world(f+.6,0)
		game._velocity[id]=Vector2.ZERO
	game._track("1",party._riders()["1"],1.0/60);game._track("local2",party._riders()["local2"],1.0/60)
	var f1:=float(party.state.roster["1"].duck.finish);var f2:=float(party.state.roster["local2"].duck.finish)
	check(f1>=0 and f2>=0 and f1<f2 and game.ahead("1","local2"),"photo finish orders by interpolated crossing time",[f1,f2])
	# Victory: everyone finished -> diagonal split screen, then results.
	for id in party.state.roster:
		var rr: Dictionary=party.state.roster[id].duck
		if float(rr.finish)<0:rr.finish=float(party.state.elapsed)+1.0;party.state.roster[id].finish=rr.finish
	_step(2)
	check(game.phase()=="victory" and game.data().winner=="1","victory goes to the first duck home")
	party.state.remaining=99
	var visuals: Node=game._visuals;await frames(2)
	var overlay: CanvasLayer=visuals.get_node_or_null("DuckDerbyVictory")
	check(overlay!=null and overlay.layer>=30 and overlay._screen.get_global_rect().size.is_equal_approx(overlay._screen.get_viewport_rect().size),"the victory split covers the whole screen above every view ("+view+")")
	var victory: Node=visuals.get_node_or_null("DuckDerbyVictory")
	check(is_instance_valid(victory) and victory.find_children("*","SubViewport",true,false).size()==2,"the diagonal victory composites two SubViewports ("+view+")")
	if is_instance_valid(victory):
		victory._time=1.0;victory._process(1.0/60)
		check(root.disable_3d and not victory._hero_port.disable_3d and not victory._duck_port.disable_3d,"once revealed, only the two victory views render 3D ("+view+")")
		# b95: both halves show the winner's duck (never the rider), each at the window's real pixel size.
		var head: Vector3=visuals.duck_node("1").global_position+Vector3.UP*.8;var rider_at: Vector3=party._riders()["1"].global_position+Vector3.UP
		var framed:=func(cam: Camera3D,port: SubViewport,at: Vector3) -> bool:return not cam.is_position_behind(at) and cam.global_position.distance_to(at)<6.0 and (cam.unproject_position(at)/Vector2(port.size)-(victory.HERO_ANCHOR if cam==victory._hero_cam else victory.DUCK_ANCHOR)).length()<.15 # its triangle's centroid
		check(framed.call(victory._hero_cam,victory._hero_port,head) and framed.call(victory._duck_cam,victory._duck_port,head),"both victory views frame the winner's duck ("+view+")")
		check(not framed.call(victory._hero_cam,victory._hero_port,rider_at) and not framed.call(victory._duck_cam,victory._duck_port,rider_at),"neither view features the winner's rider on the bank ("+view+")")
		check(visuals.find_children("*","",true,false).all(func(n):return n.get_script()==null or not str(n.get_script().resource_path).ends_with("victory_pose.gd")),"no rider victory pose is staged for the Derby ("+view+")")
		var px:=Vector2i(root.get_window().size)
		check(victory._hero_port.size==px and victory._duck_port.size==px,"each victory view renders at the window's pixel size %s (was .55 of the canvas rect)"%str(px),[victory._hero_port.size,victory._duck_port.size])
	var shader: Shader=victory._screen.material.shader if is_instance_valid(victory) else null
	check(shader!=null and "duck_view" in shader.code and "hero_view" in shader.code,"one canvas shader masks the diagonal")
	_step(roundi(DERBY.VICTORY_SECONDS*60)+10)
	await frames(2)
	visuals._process(1.0/60)
	print("DUCK93_VICTRACE ",is_instance_valid(victory)," ",visuals._victory," ",victory.finished if is_instance_valid(victory) else "")
	check(party.state.phase=="results","results follow the victory")
	check(not root.disable_3d,"the main view renders 3D again after the victory ("+view+")")
	check(not is_instance_valid(victory) or victory.finished,"the victory split tears down at results ("+view+")",[game.phase(),party.state.phase,is_instance_valid(visuals),visuals.is_processing() if is_instance_valid(visuals) else null])
	var scores:=[game.team_score(0),game.team_score(1)]
	check(scores[0]+scores[1]>0 and party.state.event_metrics==scores,"team placement points feed the event metrics",[scores,party.state.event_metrics])
	# The winner's +0.5 stays out of the shown points, but a level-looking card that awards a win says why.
	var kept: Array=party.state.event_metrics.duplicate()
	party.state.event_metrics=[5.5,5.0];party._hud_text()
	var level: String=party._label.text
	party.state.event_metrics=[6.5,4.0];party._hud_text()
	var clear: String=party._label.text
	party.state.event_metrics=kept;party._hud_text()
	check(level.contains("Blue 5  ·  Gold 5") and level.contains("tiebreak: winning duck"),"a 5-5 looking Derby result notes tiebreak: winning duck ("+view+")",level)
	check(clear.contains("Blue 6  ·  Gold 4") and not clear.contains("tiebreak"),"no tiebreak note when the whole points already differ ("+view+")",clear)
	check(party.state.get("fun_awards",[]).any(func(a):return a.title=="Top Duck" and a.id=="1"),"MVP callout names the Top Duck",party.state.get("fun_awards",[]))
	party.stop_round();await frames(2)
	check(not is_instance_valid(victory) and root.find_children("DuckDerby*","",true,false).is_empty(),"no Duck Derby nodes remain after stop_round ("+view+")")
	check(party.state.is_empty() and not me.has_meta("duck_body") and not me.visual.has_meta("duck_derby_hidden"),"riders are restored after the round")

func cup_finale():
	var crew: Array=[{"type":"human","id":"1"},{"type":"bot"},{"type":"bot"},{"type":"bot"}]
	check(party.start_round("soccer","unity",{"format":"cup","participants":crew}),"Party Games starts")
	check(party.state.config.playlist.size()==5 and party.state.config.playlist[4].kind=="duck_derby" and party.state.config.circuit_rounds==5,"Party Games schedules five events ending with the Derby")
	freeze()
	# Jump to the finale: the Derby as stage five, then finish it.
	party.state.cup.events=[]
	for i in 4:party.state.cup=load("res://party/greenville_cup.gd").award(party.state.cup,str(i+1)+":x",[1,0])
	party._stage_number=4;party.state.phase="results";party.state.next_kind="duck_derby";party.state.scheduled_course="falls"
	check(party.advance_stage("test"),"advances to the Derby finale")
	check(party.state.kind=="duck_derby" and int(party.state.stage_number)==5,"stage five is the Duck Derby")
	party.state.countdown=0;party.state.phase="playing";party._prepare()
	var game: RefCounted=party._game_module()
	game._horn()
	var order: Array=party.state.roster.keys()
	for i in order.size():party.state.roster[order[i]].duck.finish=10.0+i;party.state.roster[order[i]].duck.s=game.course.finish_s+1
	game._check_victory();game.data().victory_left=0.0
	party._competition_tick(1.0/60)
	check(party.state.phase=="results" and party.state.get("cup_complete",false),"the Derby closes the Party Games night")
	var last: Dictionary=party.state.cup.events[-1]
	check(bool(last.get("finale",false)) and int(last.points[0])+int(last.points[1]) in [6,4],"the Derby is the double-points finale",last)


func _set_view(game: RefCounted,rider: Node3D,look: Vector3,at: Vector3):
	var xf:=Transform3D(Basis.looking_at(look,Vector3.UP),at)
	if party._arena_camera and party._arena_camera.enabled():party._arena_camera.camera.global_transform=xf
	else:rider.cam_xf=xf

## Review items 2-5 (written as failing assertions first).
func review_cases(game: RefCounted,view: String):
	var course: RefCounted=game.course;var me: Node3D=main.me();var body: RefCounted=game._body(me)
	# 2. Steering follows the screen; a held direction never flips under the thumb.
	var s0: float=body.s;var fwd: Vector3=course.forward3(s0)
	_set_view(game,me,fwd,body.pos-fwd*5+Vector3.UP*2)
	game.screen_steer(me,0.0,s0)
	check(is_equal_approx(game.screen_steer(me,1.0,s0),1.0),"chase view: right is river-right ("+view+")")
	_set_view(game,me,-fwd,body.pos+fwd*20+Vector3.UP*5)
	var held: float=game.screen_steer(me,1.0,s0)
	check(is_equal_approx(held,1.0),"a held right keeps the same world direction across the camera swing ("+view+")",held)
	game.screen_steer(me,0.0,s0)
	var fresh: float=game.screen_steer(me,1.0,s0)
	var cam_right: Vector3=(party._arena_camera.camera.global_basis if party._arena_camera and party._arena_camera.enabled() else me.cam_xf.basis).x
	check(Vector2(cam_right.x,cam_right.z).dot(course.right(s0)*fresh)>0,"a fresh right press during the swing moves the duck screen-right ("+view+")",fresh)
	game.screen_steer(me,0.0,s0)
	# 3. Sustained cheat speed: host progress is bounded by the local water + paddle budget.
	var id:="local2";var rider: Node3D=party._riders()[id];var row: Dictionary=party.state.roster[id].duck
	var start_s: float=course.start_s+20.0
	row.s=start_s;row.lat=0.0;row.pending=false;row.credit=0.0;row.finish=-1.0;row.rejects=0
	var at: Vector3=course.world(start_s,0);row.last=[at.x,at.y,at.z];rider.global_position=at
	# A second of slow, regular samples must not accrue a full gap allowance.
	for i in 60:
		start_s += 4.0/60.0
		rider.global_position=course.world(start_s,0)
		game._track(id,rider,1.0/60)
	check(float(row.credit)<game.speed_bound(start_s)*.2 and not row.pending,"steady paddling carries only jitter allowance",row.credit)
	row.credit=0.
	start_s=row.s
	var cheat_s: float=start_s
	for i in 180:
		cheat_s+=20.0/60.0;rider.global_position=course.world(cheat_s,0)
		game._track(id,rider,1.0/60)
		if bool(row.pending):break
	var gained: float=float(row.s)-start_s
	check(int(row.rejects)>=1 or bool(row.pending),"a sustained 20 m/s guest is sent back by the host",{"gained":gained,"rejects":row.rejects})
	check(gained<(cheat_s-start_s)*.8,"cheated metres are not credited as progress",{"gained":gained,"cheated":cheat_s-start_s})
	# 4. Honest falls duck with 0.5 s packet gaps: progress follows, never reset.
	var fs: float=course.lip_s+6.0
	row.s=fs;row.lat=0.0;row.pending=false;row.credit=0.0;row.rejects=0;row.overshoots=0
	at=course.world(fs,0);row.last=[at.x,at.y,at.z];rider.global_position=at
	var true_s: float=fs;var resets:=0
	for gap in 4:
		for i in 30:game._track(id,rider,1.0/60) # stalled packets: host sees no motion
		true_s+=13.0*.5;rider.global_position=course.world(true_s,0)
		game._track(id,rider,1.0/60)
		if bool(row.pending):resets+=1;row.pending=false
	check(resets==0 and int(row.rejects)==0,"0.5 s packet gaps at 13 m/s in the falls never reset an honest guest",{"resets":resets,"rejects":row.rejects})
	check(float(row.s)>true_s-4.0,"host progress catches up after each gap",{"host":row.s,"true":true_s})
	row.finish=-1.0;row.pending=true;row.since=0.0
	# 5. 2v2: the winner's teammate last must not tie the event.
	var ids: Array=party.state.roster.keys()
	var by_team: Dictionary={0:[],1:[]}
	for rid in ids:by_team[party.team_of(rid)].append(rid)
	if by_team[0].size()>=2 and by_team[1].size()>=2:
		var saved: Dictionary={}
		for rid in ids:saved[rid]=float(party.state.roster[rid].duck.get("finish",-1))
		var order: Array=[by_team[0][0],by_team[1][0],by_team[1][1],by_team[0][1]]
		for i in ids.size():party.state.roster[ids[i]].duck.finish=100.0+order.find(ids[i]) if ids[i] in order else 200.0
		var scores:=[game.team_score(0),game.team_score(1)]
		check(not is_equal_approx(scores[0],scores[1]) and scores[0]>scores[1],"2v2: the winning duck's team takes the 4+1 vs 3+2 split",scores)
		for rid in ids:party.state.roster[rid].duck.finish=saved[rid]
