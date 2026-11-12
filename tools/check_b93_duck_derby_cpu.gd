extends "res://../tools/check_b81_party_ui.gd"
# b93 Duck Derby full-course CPU races on real rider bodies (party_bot_rider.gd ->
# party_bots.think -> duck_derby_bots -> owner drive in player.gd): 2, 4 and 6 ducks at
# every difficulty. Everyone finishes; nobody leaves the river, sinks, or stalls > 2 s;
# reports race length, finish spread, lead changes, chutes and bumps.
#   tools/run_check.sh --timeout=900 check_b93_duck_derby_cpu [-- --sizes=2,4,6 --levels=easy,normal,hard]
var rows: Array=[]
func check(value: bool,label: String,detail: Variant=""):
	checks+=1;failures+=int(not value)
	print("DUCK93_CPU ","PASS " if value else "FAIL ",label,"" if value else " "+str(detail))
func arg(name: String,fallback: String) -> String:
	for value: String in OS.get_cmdline_user_args():
		if value.begins_with("--"+name+"="):return value.trim_prefix("--"+name+"=")
	return fallback
func run():
	for node in root.get_children():node.process_mode=Node.PROCESS_MODE_DISABLED
	fixture=load("res://../tools/party_bots_fixture.gd");await setup(1);party.name="Party"
	for size in arg("sizes","2,4,6").split(","):
		for level in arg("levels","easy,normal,hard").split(","):
			await race(int(size),level)
	print("DUCK93_CPU_SUMMARY ",JSON.stringify(rows))
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://../build/b93/duck-derby"))
	FileAccess.open("res://../build/b93/duck-derby/cpu-races.json",FileAccess.WRITE).store_string(JSON.stringify(rows,"  "))
	var lengths: Array=rows.map(func(r):return r.winner_time)
	check(rows.all(func(r):return r.winner_time>=40 and r.winner_time<=66 and r.last_time<=80),"b95 livelier river: race length after the toss sits in the ~45-60 s window (winner 40-66 s, everyone home < 80 s; was 70-100 s)",lengths)
	await clear();print("DUCK93_CPU_RESULT ",checks," checks ",failures," failures");quit(1 if failures else 0)

func race(size: int,level: String):
	var crew: Array=[{"type":"human","id":"1"}]
	for i in size:crew.append({"type":"bot","difficulty":level})
	check(party.start_round("duck_derby","falls",{"format":"practice","participants":crew}),"%d CPU ducks start at %s" % [size,level])
	freeze();party.state.countdown=0.0;party.state.phase="playing";party._prepare()
	main.me().position+=Vector3(40,0,40);party.state.roster["1"].eliminated=true
	var game: RefCounted=party._game_module();var course: RefCounted=game.course
	var stats: Dictionary={}
	for cpu in party._bots.actors.values():stats[str(cpu.name)]={"stall":0.0,"worst_stall":0.0,"outside":0,"sunk":0,"last_s":0.0,"chute":"","bursts":0,"hops":0,"rocks":0,"nudges":0}
	var frame:=0;var horn_t:=-1.0;var tick_us:=0;var tick_frames:=0
	while frame<roundi(200*60) and party.state.phase=="playing":
		var t0:=Time.get_ticks_usec()
		for cpu in party._bots.actors.values():cpu._physics_process(1.0/60)
		party._physics_process(1.0/60)
		if game.phase()=="race":tick_us+=Time.get_ticks_usec()-t0;tick_frames+=1
		frame+=1
		if game.phase()=="race" and horn_t<0:horn_t=float(party.state.elapsed)
		if game.phase()!="race":continue
		for cpu in party._bots.actors.values():
			var id:=str(cpu.name);var st: Dictionary=stats[id];var body: RefCounted=game._body(cpu)
			if body==null or float(party.state.roster[id].duck.finish)>=0:continue
			var lim: Vector2=course.lat_limits(body.s)
			if body.lat<lim.x-.05 or body.lat>lim.y+.05:st.outside+=1
			if cpu.global_position.y<course.surface(body.s)-.02:st.sunk+=1
			if body.s-float(st.last_s)<.3/60.0 and float(party.state.roster[id].duck.finish)<0:st.stall=float(st.stall)+1.0/60
			else:st.stall=0.0
			st.worst_stall=maxf(float(st.worst_stall),float(st.stall));st.last_s=body.s
			if course.in_cascade(body.s) and st.chute=="":st.chute=str(course.chute_at(body.lat).get("kind",""))
			if "--trace" in OS.get_cmdline_user_args() and body.rock_hits>int(st.rocks):print("DUCK93_ROCK ",id," s=",snappedf(body.s,.1)," lat=",snappedf(body.lat,.1)," air=",body.air," v=",body.vel.length())
			st.bursts=body.bursts;st.hops=body.hops;st.rocks=body.rock_hits;st.nudges=body.nudges
	var finishes: Array=[]
	for id in stats:finishes.append(float(party.state.roster[id].duck.finish)-horn_t)
	finishes.sort()
	var row:={"size":size,"level":level,"winner_time":snappedf(finishes[0],.01),"last_time":snappedf(finishes[-1],.01),"spread":snappedf(finishes[-1]-finishes[0],.01),"lead_changes":int(game.data().lead_changes),"bumps":int(game.data().bump_seq),"rejects":int(game.data().rejects),"phase":party.state.phase,"tick_ms":snappedf(float(tick_us)/maxf(1,tick_frames)/1000.0,.001),"stats":stats}
	rows.append(row)
	print("DUCK93_CPU_RACE ",JSON.stringify(row))
	check(stats.keys().all(func(id):return float(party.state.roster[id].duck.finish)>=0),"%d/%s every CPU duck finishes" % [size,level],finishes)
	check(stats.values().all(func(st):return st.outside==0 and st.sunk==0),"%d/%s no duck leaves the river or sinks" % [size,level])
	check(stats.values().all(func(st):return st.worst_stall<2.0),"%d/%s no duck stalls for 2 s" % [size,level],stats.values().map(func(st):return st.worst_stall))
	check(stats.values().all(func(st):return int(st.rocks)<10),"%d/%s rock bonks stay occasional (single digits per duck)" % [size,level],stats.values().map(func(st):return st.rocks))
	check(int(game.data().rejects)==0,"%d/%s honest CPU motion never trips the teleport validator" % [size,level])
	check(party.state.phase=="results","%d/%s the round reaches results via the victory" % [size,level])
	party.stop_round()
