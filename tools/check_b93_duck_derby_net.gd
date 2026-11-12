extends "res://../tools/check_b81_party_net.gd"
# b93 Duck Derby over real ENet: the guest throws through the validated
# round_action_up (its own meter reading; a spoofed throw for the host is refused),
# floats its own body down the whole river (owner-driven, host-validated without
# rejections), both peers agree on the finish order, and the guest builds and tears
# down the diagonal victory split.   python3 tools/check_b93_duck_derby_net.py
const STEPS_PER_FRAME:=4
const GAP_STEPS:=30        # 0.5 s of motion delivered in one burst
const CHEAT_STEPS:=120
const CHEAT_EXTRA:=16.0
var gap_hold:=0
var gap_steps:=0
var gaps:=0
var cheat_steps:=0
var cheat_rejects:=0
var cheat_end_t:=-1.0
var late_resets:=0
const CHEAT_SETTLE:=1.0    # game seconds for the last cheat reset to land
func check(value: bool,label: String):
	print("DUCK_NET93 ",role," ","PASS " if value else "FAIL ",label)
	if not value:failures+=1
func barrier(key: String):check(await until(func():return seen(key)),"barrier "+key)
func run():
	for node in root.get_children():node.process_mode=Node.PROCESS_MODE_DISABLED
	var peer:=ENetMultiplayerPeer.new()
	var err:=peer.create_server(port,1) if role=="host" else peer.create_client("127.0.0.1",port)
	check(err==OK,"ENet socket opens");get_multiplayer().multiplayer_peer=peer
	check(await until(func():return peer.get_connection_status()==MultiplayerPeer.CONNECTION_CONNECTED and (not get_multiplayer().get_peers().is_empty() if role=="host" else true)),"two real peers connect")
	var guest: int=get_multiplayer().get_peers()[0] if role=="host" else get_multiplayer().get_unique_id();var gid:=str(guest)
	var world:=SessionWorld.new();world.name="Main";root.add_child(world);current_scene=world
	var fx: Script=load("res://../tools/party_bots_fixture.gd")
	for id: int in [1,guest]:
		var rider: Node3D=fx.Human.new();rider.name=str(id);world.players.add_child(rider);rider.set_multiplayer_authority(id);rider._build_visual()
	party=load("res://party/competition.gd").new();party.name="Party";party.main=world;world.party=party;world.add_child(party);party.set_physics_process(false)
	var derby=load("res://party/duck_derby.gd")
	var crew: Array=[{"type":"human","id":"1"},{"type":"human","id":gid},{"type":"bot","difficulty":"easy"}]
	if role=="host":
		await barrier("guest_ready")
		check(party.start_round("duck_derby","falls",{"format":"practice","participants":crew}),"host starts the Duck Derby")
		freeze();party.state.phase="playing";party._prepare();party._publish();mark("started")
	else:
		mark("guest_ready");await barrier("started")
		check(await until(func():return party.state.get("kind","")=="duck_derby" and party.state.get("duck",{}).get("phase","")=="toss"),"guest receives the toss");freeze()
	var game: RefCounted=party._game_module();var own: Node3D=world.me()
	if role=="guest":
		party.round_action_up.rpc_id(1,"1","use",int(party.state.round),derby.encode_power(.2)) # spoof: throw the host's duck
		# Throw when the guest's own meter shows the green band, sending that reading.
		var lane: int=int(party.state.roster[gid].duck.lane);var reading:=0.0
		while true:
			await process_frame;party._physics_process(1.0/60)
			reading=derby.meter(game.toss_clock(),lane)
			if reading>derby.GREAT_LO+.03 and reading<derby.GREAT_HI-.03:break
		FileAccess.open(work+"/reading",FileAccess.WRITE).store_string(str(reading))
		party.round_action_up.rpc_id(1,gid,"use",int(party.state.round),derby.encode_power(reading))
		mark("thrown")
		check(await until(func():return bool(party.state.roster[gid].get("duck",{}).get("tossed",false))),"guest sees its own throw land")
		check(bool(party.state.roster[gid].duck.great),"the guest's meter reading earns its great throw")
	else:
		while not seen("thrown"): # the host's toss clock keeps running while the guest aims
			await process_frame;party._physics_process(1.0/60)
		await create_timer(.3).timeout
		check(await until(func():return bool(party.state.roster[gid].get("duck",{}).get("tossed",false))),"host accepts the guest's validated throw")
		var sent:=float(FileAccess.get_file_as_string(work+"/reading"))
		check(absf(float(party.state.roster[gid].duck.power)-sent)<.01,"host accepts the sender's genuine meter reading")
		check(not bool(party.state.roster["1"].duck.tossed),"a spoofed throw for another rider is refused")
		party.state.duck.toss_left=.05
	# Race: each peer drives only its own body; the host also steps its CPU and rules.
	var end:=Time.get_ticks_msec()+120000
	var seen_victory:=false;var max_rejects:=0
	if role=="guest":Input.action_press("move_forward") # the guest paddles its own duck with its own input
	while Time.get_ticks_msec()<end:
		await process_frame
		# Guest: a 2 s cheat early on (+16 m/s on top of honest motion), then 0.5 s packet
		# gaps (own steps withheld, then delivered in one burst) all through the falls.
		var own_steps:=STEPS_PER_FRAME
		var gbody: RefCounted=game._body(own) if role=="guest" else null
		if gbody!=null and game.phase()=="race":
			var in_falls: bool=gbody.s>game.course.lip_s-8 and gbody.s<game.course.base_s+8
			if in_falls and gap_hold<=0 and gap_steps==0:gap_hold=GAP_STEPS
			if gap_hold>0:gap_steps+=STEPS_PER_FRAME;gap_hold-=STEPS_PER_FRAME;own_steps=0
			elif gap_steps>0:own_steps+=gap_steps;gaps+=1;gap_steps=0;gap_hold=-GAP_STEPS # breathe one gap-length before the next
			else:gap_hold=mini(0,gap_hold+STEPS_PER_FRAME)
		for i in own_steps:
			if own.has_method("_physics_process_body") and party.state.get("phase","")=="playing":
				own._physics_process_body(1.0/60)
				if gbody!=null and cheat_steps<CHEAT_STEPS and float(game.data().get("race_t",0))>1.0 and not bool(party.state.roster[gid].duck.get("pending",false)):
					var f: Vector3=game.course.forward3(gbody.s);gbody.pos+=f*CHEAT_EXTRA/60.0;own.global_position=gbody.pos;cheat_steps+=1
					if cheat_steps==CHEAT_STEPS:mark("cheat_done")
		for i in STEPS_PER_FRAME:
			if role=="host":
				for bot in party._bots.actors.values():bot._physics_process(1.0/60)
				party._physics_process(1.0/60)
			else:party._physics_process(1.0/60)
		if role=="host" and seen("cheat_done") and cheat_end_t<0:cheat_end_t=float(game.data().race_t)
		if role=="guest" and game._body(own)!=null:
			# The guest steers its own duck toward the fast line with ordinary input actions.
			var body: RefCounted=game._body(own);var steer_err: float=game.course.thread(body.s+5.0)-body.lat
			Input.action_release("move_left");Input.action_release("move_right")
			if absf(steer_err)>.3:Input.action_press("move_right" if steer_err>0 else "move_left",clampf(absf(steer_err)*.6,.2,1.0))
		if role=="guest" and Engine.get_process_frames()%40==0:Input.action_press("sprint")
		elif role=="guest":Input.action_release("sprint")
		if role=="guest" and game.phase()=="victory" and party.state.phase=="playing":
			var visuals: Node=party._world.get_node_or_null("DuckDerby") if is_instance_valid(party._world) else null
			if visuals and visuals.get_node_or_null("DuckDerbyVictory"):seen_victory=true
		if role=="host":
			var now_rejects:=int(party.state.roster[gid].duck.get("rejects",0))
			if now_rejects>max_rejects and cheat_end_t>=0 and float(game.data().race_t)>cheat_end_t+CHEAT_SETTLE:late_resets+=1
			elif now_rejects>max_rejects:cheat_rejects=now_rejects
			if now_rejects>max_rejects:print("DUCK_NET93_RESET rejects=",now_rejects," s=",snappedf(float(party.state.roster[gid].duck.s),.1)," race_t=",snappedf(float(game.data().race_t),.1)," cheat_done=",seen("cheat_done"))
			max_rejects=maxi(max_rejects,now_rejects)
			if Engine.get_process_frames()%60==0:print("DUCK_NET93_TRACE ",game.phase()," s=",snappedf(float(party.state.roster[gid].duck.get("s",0)),.1)," pend=",party.state.roster[gid].duck.get("pending")," at=",world.players.get_node(gid).global_position," bot_s=",snappedf(float(party.state.roster["bot3"].duck.get("s",0)),.1) if party.state.roster.has("bot3") else "")
		if party.state.get("phase","")=="results":break
	check(party.state.get("phase","")=="results","the race reaches results on the "+role)
	if role=="host":
		check(float(party.state.roster[gid].duck.finish)>=0,"the guest's owner-driven duck finishes, validated by the host")
		check(cheat_rejects>=1,"a guest holding +16 m/s for 2 s is sent back (sustained-speed cheat)")
		check(late_resets==0,"0.5 s packet gaps through the falls never reset the honest guest")
		print("DUCK_NET93_GAPS cheat_resets=",cheat_rejects," late_resets=",late_resets," final=",max_rejects," withheld=",party.state.roster[gid].duck.get("withheld",0))
		FileAccess.open(work+"/ranking",FileAccess.WRITE).store_string(JSON.stringify(party.state.ranking))
		mark("ranked");await barrier("compared")
	else:
		check(seen_victory,"the guest builds the diagonal victory split")
		check(gaps>=2,"the guest delivered 0.5 s packet gaps through the falls")
		print("DUCK_NET93_GAPS guest_gaps=",gaps)
		await barrier("ranked")
		var host_rank: Variant=JSON.parse_string(FileAccess.get_file_as_string(work+"/ranking"))
		check(await until(func():return party.state.get("ranking",[])==host_rank),"both peers agree on the finish order")
		await process_frame;await process_frame
		var visuals: Node=party._world.get_node_or_null("DuckDerby") if is_instance_valid(party._world) else null
		check(visuals==null or visuals.get_node_or_null("DuckDerbyVictory")==null or visuals.get_node("DuckDerbyVictory").finished,"the guest's victory split is torn down at results")
		mark("compared")
	party.stop_round()
	for i in 30:await process_frame # let queued frees finish before exit
	# The finish fanfare (party_duck_fanfare, about 2 s) is often still playing in the Audio pool here. Quitting
	# then frees its player while the AudioServer still holds the Ogg playback, which the engine reports as
	# "2 resources still in use at exit" (the stream and its packet sequence). Stop every player and give the
	# mixer a few periods to drop the playbacks before quitting.
	var audio: Node=root.get_node_or_null("Audio")
	if audio:
		for player in audio.find_children("*","AudioStreamPlayer",true,false)+audio.find_children("*","AudioStreamPlayer3D",true,false):player.stop()
	await create_timer(.25).timeout
	print("DUCK_NET93_RESULT ",role," failures=",failures)
	quit(1 if failures else 0)
