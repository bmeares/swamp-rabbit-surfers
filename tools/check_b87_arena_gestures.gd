extends SceneTree
# Real Player movement across automatic overview fallback and its actual retry.
var host: Node
var party: Node
var arena: Node
var p1: Node
var p2: Node
var rows: Array=[]
var errors: Array=[]
var checks:=0
var failures:=0
func check(ok: bool,label: String):
	checks+=1;failures+=int(not ok);print("ARENA87_GESTURE ","PASS " if ok else "FAIL ",label)
func horizontal(row: Dictionary) -> Vector2:return Vector2(row.velocity[0],row.velocity[2])
func yaw_change(a: Dictionary,b: Dictionary) -> float:return absf(wrapf(float(a.heading_deg)-float(b.heading_deg),-180,180))
func _initialize():call_deferred("run")
func record(label: String) -> Dictionary:
	var row: Dictionary={"label":label,"overview":arena.enabled(),"fallback":arena.fallback_reason,"heading_deg":rad_to_deg(p1.rotation.y),"speed":p1.speed,"throttle":p1.throttle,"velocity":[p1.velocity.x,p1.velocity.y,p1.velocity.z],"position":[p1.position.x,p1.position.y,p1.position.z],"right":Input.get_action_strength("move_right"),"forward":Input.get_action_strength("move_forward")}
	return row
func release():
	for action in ["move_forward","move_back","move_left","move_right"]:Input.action_release(action)
func drive(frames: int):
	for index in frames:
		await physics_frame
		p1._drive(1.0/60)
func overview():
	p2.position=p1.position+Vector3(0,0,8)
	var delay:=maxi(0,int(arena._retry_at)-Time.get_ticks_msec()+20)
	if delay>0:OS.delay_msec(delay)
	arena._physics_process(.016)
	if not arena.enabled():errors.append("Unable to regain overview: "+arena.fallback_reason)
func fallback():
	p2.position=p1.position+Vector3(400,0,0)
	arena._physics_process(.016)
	if arena.enabled() or not arena.fallback_reason.begins_with("Players spread out"):errors.append("Did not reach genuine automatic spread fallback")
func reset():
	release();p1.position=Vector3(-2,.03,0);p2.position=Vector3(-2,.03,8);p1.velocity=Vector3.ZERO;p1.speed=0;p1.rotation=Vector3.ZERO;p1.party_locked=false;p1._blocked_move_s=0
	arena.stop();arena.start(party);arena._physics_process(.016)
	await drive(20)
func held_case(kind: String,diagonal: bool):
	await reset()
	Input.action_press("move_right")
	if diagonal:Input.action_press("move_forward")
	await drive(30)
	var data: Dictionary={"kind":kind,"gesture":"forward+right" if diagonal else "right","started":"shared","before_fallback":record("before")}
	fallback();await drive(1);data.after_fallback_frame=record("first split frame")
	await drive(19);data.after_fallback20=record("20 split frames")
	overview();await drive(1);data.after_return_frame=record("first overview frame")
	await drive(19);data.after_return20=record("20 overview frames")
	var prefix:=kind+" "+str(data.gesture)
	check(horizontal(data.before_fallback).length()>5,prefix+" reaches actual unobstructed walking speed before fallback")
	check(horizontal(data.before_fallback).distance_to(horizontal(data.after_fallback_frame))<.02,prefix+" first fallback frame preserves world velocity")
	check(horizontal(data.before_fallback).distance_to(horizontal(data.after_fallback20))<.02 and yaw_change(data.before_fallback,data.after_fallback20)<.05,prefix+" held world-space gesture does not brake or turn in split view")
	check(horizontal(data.before_fallback).distance_to(horizontal(data.after_return_frame))<.02 and yaw_change(data.after_fallback20,data.after_return_frame)<.05,prefix+" overview return has no velocity discontinuity or yaw snap")
	check(horizontal(data.before_fallback).distance_to(horizontal(data.after_return20))<.02,prefix+" continuous gesture keeps its course after overview returns")
	fallback();await drive(1);release();await drive(20);Input.action_press("move_right");await drive(20)
	data.after_neutral_split_gesture=record("new split gesture after world gesture release")
	check(horizontal(data.after_neutral_split_gesture).length()<.01 and float(data.after_neutral_split_gesture.throttle)==0,prefix+" releasing the held world gesture adopts split controls")
	rows.append(data);print("ARENA_HELD ",JSON.stringify(data));release()
func split_start_case(kind: String):
	await reset();fallback()
	Input.action_press("move_right");await drive(20)
	var data: Dictionary={"kind":kind,"gesture":"right","started":"split","before_return":record("before")}
	overview();await drive(1);data.after_return_frame=record("first overview frame")
	await drive(19);data.after_return20=record("20 overview frames")
	check(horizontal(data.before_return).length()<.01 and horizontal(data.after_return20).length()<.01 and float(data.after_return_frame.throttle)==0,kind+" split-started turn never starts walking when overview returns")
	check(yaw_change(data.before_return,data.after_return_frame)<5,kind+" split-started turn continues smoothly without arrival yaw snap")
	release();await drive(2);Input.action_press("move_right");await drive(20)
	data.after_neutral_new_gesture=record("new overview gesture")
	check(horizontal(data.after_neutral_new_gesture).x>5 and absf(horizontal(data.after_neutral_new_gesture).y)<.02,kind+" releasing the stick adopts overview controls for the next gesture")
	rows.append(data);print("ARENA_HELD ",JSON.stringify(data));release()
func neutral_case(kind: String):
	await reset();await drive(20)
	var data: Dictionary={"kind":kind,"gesture":"neutral","started":"shared","before_fallback":record("before")}
	fallback();await drive(20);data.after_fallback20=record("split neutral")
	Input.action_press("move_right");await drive(20);data.new_split_gesture=record("new split gesture")
	check(horizontal(data.new_split_gesture).length()<.01 and float(data.new_split_gesture.throttle)==0,kind+" neutral release adopts split turn controls")
	release();await drive(20)
	overview();await drive(20);data.after_return20=record("overview neutral")
	check(horizontal(data.before_fallback).length()<.01 and horizontal(data.after_fallback20).length()<.01 and horizontal(data.after_return20).length()<.01,kind+" neutral input stays stationary through both view changes")
	rows.append(data);print("ARENA_NEUTRAL ",JSON.stringify(data))
func bot_case(kind: String):
	await reset()
	var human: Node=p1
	var bot: Node=load("res://party/party_bot_rider.gd").new();bot.name="gesture_bot";bot.coop_index=101;bot.set_meta("party_bot",true);bot.manager=party._bots;bot.process_mode=Node.PROCESS_MODE_PAUSABLE
	party._bots.add_child(bot);bot.set_physics_process(false);party._bots.actors["gesture_bot"]=bot
	party.state.roster["gesture_bot"]=party.state.roster["1"].duplicate(true)
	bot.party_stats=human.party_stats.duplicate(true);bot.mode="walk";bot.allowed=["walk"];bot.party_locked=false;bot.position=Vector3(-2,.03,0)
	await physics_frame;await physics_frame
	human.position=Vector3(-2,.03,-8);p1=bot;bot.controls={"move_right":1.0}
	await drive(30);var before:=record("bot overview")
	fallback();await drive(20);var split:=record("bot split")
	overview();await drive(20);var returned:=record("bot overview return")
	check(horizontal(before).x>5 and horizontal(split).length()<.01 and horizontal(returned).x>5,kind+" actual bot rider keeps immediate active-view steering")
	check(not bot._arena_walk_held,kind+" bot input does not acquire the human gesture latch")
	rows.append({"kind":kind,"gesture":"bot-right","started":"shared","before_fallback":before,"after_fallback20":split,"after_return20":returned})
	party._bots.actors.erase("gesture_bot");party.state.roster.erase("gesture_bot");p1=human;bot.free()
func other_modes(kind: String):
	await reset();Input.action_press("move_right");await drive(3)
	check(p1._arena_walk_held,kind+" a real walking gesture acquires its context")
	p1.mode="bike";p1.allowed=["bike"];await drive(1)
	check(not p1._arena_walk_held,kind+" switching to wheels clears the walking gesture context")
	p1.mode="walk";p1.allowed=["walk"];release();await drive(2);Input.action_press("move_right");await drive(3)
	fallback();load("res://player/feel_prefs.gd").set_first_person(true);await drive(1)
	check(not p1._arena_walk_held,kind+" actual first-person control path clears the walking gesture context")
	load("res://player/feel_prefs.gd").set_first_person(false);release()
func run():
	for node in root.get_children():node.process_mode=Node.PROCESS_MODE_DISABLED
	root.size=Vector2i(1280,800)
	var feel: Script=load("res://player/feel_prefs.gd");feel.set_first_person(false);feel.set_sprint_toggle(false);feel.set_reduce_motion(true)
	var fixture: Script=load("res://../tools/story_perks_fixture.gd");host=fixture.Main.new();host.name="Main";root.add_child(host);current_scene=host
	var floor_body:=StaticBody3D.new();var floor_shape:=CollisionShape3D.new();floor_shape.shape=WorldBoundaryShape3D.new();floor_body.add_child(floor_shape);host.add_child(floor_body)
	var player_script: Script=load("res://player/player.gd")
	p1=player_script.new();p1.name="1";host.players.add_child(p1);p1.set_physics_process(false)
	p2=player_script.new();p2.name="Local2";p2.coop_index=2;host.players.add_child(p2);p2.set_physics_process(false)
	var coop: Node=load("res://coop/coop.gd").new();coop.main=host;host.coop=coop;host.add_child(coop);coop.set_process(false);coop.set_physics_process(false)
	coop.members=[{"rider":p2,"index":2,"device":1,"slot":0,"save":{},"earned":0,"dirty":false,"appearance":p2.appearance}]
	party=load("res://party/competition.gd").new();party.main=host;host.party=party;host.add_child(party);party.process_mode=Node.PROCESS_MODE_DISABLED
	var config: Dictionary={"format":"practice","arena_camera":"shared","participants":[{"type":"human","id":"1"},{"type":"human","id":"local2"}]}
	for kind: String in ["soccer","platform_climb"]:
		if not party.start_round(kind,"unity",config):errors.append("Could not start "+kind);continue
		party.state.phase="playing";party._prepare();arena=party._arena_camera
		await held_case(kind,false);await held_case(kind,true);await split_start_case(kind);await neutral_case(kind);await bot_case(kind);await other_modes(kind)
		party.stop_round();await process_frame
	release();coop.members.clear();host.queue_free();await process_frame
	check(errors.is_empty(),"all camera transitions use the real spread fallback and retry without fixture errors")
	FileAccess.open("user://arena-gesture-report.json",FileAccess.WRITE).store_string(JSON.stringify({"checks":checks,"failures":failures,"cases":rows,"fixture_errors":errors},"  "))
	print("ARENA87_GESTURE_RESULT ",checks-failures,"/",checks);quit(int(failures>0))
