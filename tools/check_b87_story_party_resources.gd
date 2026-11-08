extends SceneTree
# Real perk callbacks, local profile ownership, Player movement, and Competition leases.
var checks:=0
var failures:=0
var main: Node
var coop: Node
var party: Node
var ears: Node
var tails: Node
var legs: Node
var p1: Node
var p2: Node
var rows: Array=[]
var player_script: Script
var resources: Script
var progression: Node
var life: Node

class Guest extends Node3D:
	var party_stats: Dictionary={}
	var air_hops_max:=0
	var stamina_rings:=1
	var stamina:=.5
	var rabbit_sprint_speed:=1.0
	var coop_index:=3

func _initialize():call_deferred("run")
func check(ok: bool,label: String,detail: Variant=""):
	checks+=1;failures+=int(not ok)
	print("PERK87 ","PASS " if ok else "FAIL ",label," "+str(detail) if not ok else "")
func collection(size: int,prefix: String) -> Array:
	var values: Array=[]
	for index in size:values.append(prefix+str(index))
	return values
func apply_perks():
	ears._apply_capacity();tails._apply_capacity();legs._apply_capacity()
func new_player(id: String,index: int) -> Node:
	var actor: Node=player_script.new();actor.name=id;actor.coop_index=index
	main.players.add_child(actor);actor.set_physics_process(false)
	return actor
func perk_profiles():
	main.save={"free_play":false,"rabbit_ears":collection(3,"ear"),"rabbit_tails":collection(2,"tail"),"rabbit_legs":collection(2,"leg")}
	var member: Dictionary=coop.members[0]
	member.save={"rabbit_ears":collection(8,"personal_ear"),"rabbit_tails":collection(5,"personal_tail"),"rabbit_legs":collection(6,"personal_leg")}
	var guest:=Guest.new();main.players.add_child(guest)
	coop.members.append({"rider":guest,"index":3,"device":2,"slot":0,"save":{}})
	var remote:=Guest.new();remote.air_hops_max=12;remote.stamina_rings=9;remote.rabbit_sprint_speed=1.4;main.add_child(remote)
	apply_perks()
	check(p1.air_hops_max==3 and p2.air_hops_max==8 and guest.air_hops_max==3,"each local Story rider keeps the stronger personal or shared hop collection")
	check(p1.stamina_rings==3 and p2.stamina_rings==6 and guest.stamina_rings==3,"Story co-op guests receive their actual sprint capacity")
	check(is_equal_approx(p1.rabbit_sprint_speed,1.1) and is_equal_approx(p2.rabbit_sprint_speed,1.3) and is_equal_approx(guest.rabbit_sprint_speed,1.1),"Story sprint bonuses remain personal and shared")
	check(remote.air_hops_max==12 and remote.stamina_rings==9 and is_equal_approx(remote.rabbit_sprint_speed,1.4),"nonlocal actors are never assigned this instance's Story perks")
	member.save.rabbit_ears=collection(30,"ear_cap");member.save.rabbit_tails=collection(30,"tail_cap");member.save.rabbit_legs=collection(30,"leg_cap")
	apply_perks()
	check(p2.air_hops_max==14 and p2.stamina_rings==11 and is_equal_approx(p2.rabbit_sprint_speed,1.5),"richer co-op profiles respect all three original perk caps")
	main.save.rabbit_tails=["old_tail"];member.save.rabbit_tails=["own_a","own_b","own_c"]
	p1.stamina_rings=2;p1.stamina=.25;p2.stamina_rings=4;p2.stamina=.5;guest.stamina_rings=2;guest.stamina=0
	check(tails.grant("new_tail"),"real shared Tail reward is granted")
	check(p1.stamina_rings==3 and is_equal_approx(p1.stamina,.5) and guest.stamina_rings==3 and is_equal_approx(guest.stamina,1.0/3),"a new shared reserve fills for host and session guest without consuming old energy")
	check(p2.stamina_rings==4 and is_equal_approx(p2.stamina,.5),"a stronger existing profile is neither downgraded nor refilled")
	for actor in [p1,p2,guest]:
		actor.party_stats={"hops":1};actor.air_hops_max=1;actor.stamina_rings=1;actor.stamina=.37;actor.rabbit_sprint_speed=.91
	var saved: Dictionary=main.save.duplicate(true)
	apply_perks()
	check([p1,p2,guest].all(func(actor):return actor.air_hops_max==1 and actor.stamina_rings==1 and is_equal_approx(actor.stamina,.37) and is_equal_approx(actor.rabbit_sprint_speed,.91)),"all Story perk tickers leave active Party loadouts and energy untouched")
	check(main.save==saved,"applying Party-isolated perks never changes Story collections")
	for actor in [p1,p2,guest]:actor.party_stats.clear()
	apply_perks()
	check(p1.air_hops_max==3 and p2.air_hops_max==14 and guest.air_hops_max==3 and p1.stamina_rings==3 and p2.stamina_rings==4,"ending a match resumes each local Story profile immediately")
	coop.members.pop_back();guest.free();remote.free()

func tune(actor: Node,rich: bool):
	actor.gear_walk_endurance=.35 if rich else 1.0;actor.gear_endurance=.4 if rich else 1.0
	actor.gear_regen=2.4 if rich else 1.0;actor.regen_mult=2.0 if rich else 1.0
	actor.gear_speed=1.5 if rich else 1.0;actor.speed_mult=1.2 if rich else 1.0
	actor.gear_jump=1.5 if rich else 1.0;actor.rabbit_sprint_speed=1.4 if rich else 1.0
	actor.stamina_rings=11 if rich else 1;actor.free_play=false
func measure(actor: Node,mode: String,match_loadout: bool,sprint: bool) -> Dictionary:
	actor.mode=mode;actor.allowed=[mode];actor.party_locked=false
	actor.position=Vector3(-30 if actor==p1 else 30,.03,0);actor.rotation=Vector3.ZERO;actor.velocity=Vector3.ZERO;actor.speed=0
	actor.stamina=.8 if sprint else .1;actor.sprint_exhausted=false;actor._sprint_latch=false;actor._sprint_idle=0.0
	actor.party_stats={"hops":1} if match_loadout else {}
	Input.action_press("move_forward")
	if sprint:Input.action_press("sprint")
	else:Input.action_release("sprint")
	for index in 60:
		await physics_frame
		actor._drive(1.0/60)
	Input.action_release("sprint");Input.action_release("move_forward")
	return {"stamina":actor.stamina,"speed":actor.speed,"sprinting":actor.sprinting}
func player_parity():
	for mode: String in ["walk","bike"]:
		for sprint: bool in [true,false]:
			tune(p1,false);tune(p2,true)
			var fresh: Dictionary=await measure(p1,mode,false,sprint)
			var rich: Dictionary=await measure(p2,mode,false,sprint)
			var negative: bool=rich.stamina>fresh.stamina+.05 if sprint else (float(rich.stamina)-.1)*11>(float(fresh.stamina)-.1)*2
			check(negative,mode+" Story progression measurably improves "+("sprint duration" if sprint else "reserve recovery")+" (negative control)",[fresh,rich])
			tune(p1,false);tune(p2,true)
			fresh=await measure(p1,mode,true,sprint);rich=await measure(p2,mode,true,sprint)
			check(is_equal_approx(fresh.stamina,rich.stamina),mode+" Party "+("drain" if sprint else "recovery")+" is identical for fresh and upgraded actual Players",[fresh,rich])
			check(absf(float(fresh.speed)-float(rich.speed))<.01,mode+" Party movement ignores Story speed and sprint bonuses",[fresh,rich])
			rows.append({"mode":mode,"sprint":sprint,"fresh":fresh,"upgraded":rich})
	p1.party_stats={"hops":1};p2.party_stats={"hops":1};p1.stamina=.1;p2.stamina=.1;p1.sprint_exhausted=true;p2.sprint_exhausted=true
	p1.stamina_rings=1;p2.stamina_rings=11
	check(not p1.sprint_ready() and not p2.sprint_ready(),"Party exhaustion restart threshold ignores saved ring capacity")
	p2.party_stats={}
	check(p2.sprint_ready(),"Story exhaustion still uses the earned reserve capacity (negative control)")

func resource_lifecycle():
	for actor in [p1,p2]:actor.party_stats={};actor.mode="walk";actor.allowed=["walk","bike"]
	main.save={"free_play":false,"rabbit_ears":collection(3,"ear"),"rabbit_tails":collection(2,"tail"),"rabbit_legs":collection(2,"leg")}
	coop.members[0].save={"rabbit_ears":collection(8,"own_ear"),"rabbit_tails":collection(5,"own_tail"),"rabbit_legs":collection(6,"own_leg")}
	apply_perks()
	p1.stamina=.22;p2.stamina=.36;p1.sprint_exhausted=true;p2.sprint_exhausted=false
	p1.sprinting=true;p2.sprinting=false;p1._sprint_latch=true;p2._sprint_latch=false;p1._sprint_idle=.4;p2._sprint_idle=.7
	p1.air_hops_used=2;p2.air_hops_used=4;p1.free_play=true;p2.free_play=false
	p1._arena_walk_held=true;p1._arena_walk_scheme=true;p2._arena_walk_held=true;p2._arena_walk_scheme=false
	var before1: Dictionary=resources.capture(p1);var before2: Dictionary=resources.capture(p2)
	party=load("res://party/competition.gd").new();party.main=main;main.party=party;main.add_child(party);party.set_physics_process(false)
	var config: Dictionary={"format":"practice","participants":[{"type":"human","id":"1"},{"type":"human","id":"local2"}]}
	check(party.start_round("soccer","unity",config),"real Competition borrows two Story/co-op riders")
	check([p1,p2].all(func(actor):return actor.stamina==1 and actor.stamina_rings==1 and not actor.sprint_exhausted and not actor._sprint_latch and actor.air_hops_used==0 and not actor._arena_walk_held and not actor._arena_walk_scheme),"round entry starts both riders with fresh equal resources and a fresh movement gesture")
	main.save.progression={"ridden_m":1250.0,"snacks":[],"festivals":[],"unlocked":[],"photo_club":{}}
	main.clock=10.0;progression.buffs={"endurance":{"name":"Trail snack","amount":25.0,"until":20.0}}
	var toast:=PanelContainer.new();life.add_child(toast);toast.show();progression._toast=toast;progression._toast_t=1.5
	progression._last_pos=p1.global_position;progression._save_t=30.0;progression._dirty=false
	var story_before: Dictionary=main.save.duplicate(true)
	progression._process(0.0)
	for index in 4:
		main.clock+=5.0;p1.mode="bike";p1.position.x+=40;progression._process(5.0)
	check(main.save==story_before and life.saves==0,"Party riding neither advances Story mileage nor writes progression saves")
	check(not progression._last_pos.is_finite() and progression.buffs.endurance.until==20.0,"Party suspends the Story odometer and snack clock")
	check(not toast.visible and is_equal_approx(float(progression._toast_t),1.5),"an active Story unlock toast hides during Party without consuming its display time")
	p1.stamina=.26;p2.stamina=.43;p1.air_hops_used=1
	for index in 5:party._prepare();apply_perks()
	check(is_equal_approx(p1.stamina,.26) and is_equal_approx(p2.stamina,.43) and p1.air_hops_used==1,"repeated preparation and live Story tickers never refill or reset a current round")
	check(party.start_round("manhunt","downtown",config,true),"the next live stage starts")
	check(p1.stamina==1 and p2.stamina==1 and p1.stamina_rings==1 and p2.stamina_rings==1 and p1.air_hops_used==0,"a new stage refreshes resources once")
	check(not p1.free_play and not p2.free_play,"non-CORE round rules remove inherited Story unlimited sprint")
	p2.stamina=.61;party._prepare()
	check(is_equal_approx(p2.stamina,.61),"an existing rider's subsequent snapshot preparation does not refill")
	party.stop_round()
	check(resources.capture(p1)==before1 and resources.capture(p2)==before2,"both original local riders regain their exact Story resources and movement context")
	p1.mode="bike";p1.position=Vector3(2,0,0);progression._tick=100;progression._slow=100
	progression._process(.1)
	check(toast.visible and is_equal_approx(float(progression._toast_t),1.6),"Story unlock toast resumes its remaining display time after return")
	check(is_equal_approx(float(progression.prog().ridden_m),1250.0),"returning from a Party teleport never adds Story travel")
	check(progression.buffs.has("endurance") and is_equal_approx(float(progression.buffs.endurance.until)-main.clock,10.0),"Story snacks retain their remaining duration across the match")
	p1.position.x+=1;main.clock+=.1;progression._process(.1)
	check(is_equal_approx(float(progression.prog().ridden_m),1251.0),"ordinary Story riding resumes the odometer after return")
	main.clock=41;progression._process(.1)
	check(progression.buffs.is_empty(),"Story snack expiry resumes normally after return")
	check(party.start_round("manhunt","downtown",config),"a fresh live match supports a replacement co-op rider")
	var old_actor: Node=p2;main.players.remove_child(old_actor)
	p2=new_player("Local2",2);p2.party_stats={};p2.stamina=.77;p2.stamina_rings=6;p2.air_hops_max=8;p2.air_hops_used=3
	coop.members[0].rider=p2
	var replacement_before: Dictionary=resources.capture(p2)
	party._prepare()
	check(p2.stamina==1 and p2.stamina_rings==1 and party.participants.local2.ref.get_ref()==p2,"replacement/rejoining actor receives an independent match lease")
	p2.stamina=.41;party._prepare()
	check(is_equal_approx(p2.stamina,.41),"rejoined actor is not repeatedly refilled")
	party.stop_round()
	check(resources.capture(p1)==before1 and p1.free_play,"stop restores the original host resources and Story Free Play flag exactly")
	check(resources.capture(p2)==replacement_before,"stop restores a replacement actor's own original resources")
	check(p1.party_stats.is_empty() and p2.party_stats.is_empty(),"Story actors leave with no competitive loadout")
	apply_perks()
	check(p1.air_hops_max==3 and p2.air_hops_max==8 and p1.stamina_rings==3 and p2.stamina_rings==6,"per-rider Story capacities resume correctly after the live match")
	old_actor.free()

func run():
	for node in root.get_children():node.process_mode=Node.PROCESS_MODE_DISABLED
	var audio: Node=root.get_node_or_null("Audio")
	if audio:audio.name="PerkFixtureAudio"
	player_script=load("res://player/player.gd");resources=load("res://party/round_resources.gd")
	load("res://player/feel_prefs.gd").set_sprint_toggle(false)
	var fixture: Script=load("res://../tools/story_perks_fixture.gd")
	main=fixture.Main.new();main.name="Main";root.add_child(main);current_scene=main
	var floor_body:=StaticBody3D.new();var floor_shape:=CollisionShape3D.new();floor_shape.shape=WorldBoundaryShape3D.new();floor_body.add_child(floor_shape);main.add_child(floor_body)
	p1=new_player("1",0);p2=new_player("Local2",2)
	coop=load("res://coop/coop.gd").new();coop.main=main;main.coop=coop;main.add_child(coop);coop.set_process(false);coop.set_physics_process(false)
	coop.members=[{"rider":p2,"index":2,"device":1,"slot":2,"save":{},"earned":0,"dirty":false,"appearance":p2.appearance}]
	var sec: Node=load("res://../tools/rabbit_powerups_fixture.gd").Secrets.new();sec.main=main;main.add_child(sec)
	for script_path: String in ["rabbit_ears","rabbit_tails","rabbit_legs"]:
		var perk: Node=load("res://explore/"+script_path+".gd").new();perk.main=main;perk.sec=sec;main.add_child(perk);perk.set_physics_process(false)
		if script_path=="rabbit_ears":ears=perk
		elif script_path=="rabbit_tails":tails=perk
		else:legs=perk
	perk_profiles();await player_parity()
	life=fixture.Life.new();life.main=main;main.lifestyle=life;main.add_child(life)
	progression=load("res://content/progression.gd").new();progression.life=life;life.progression=progression;life.add_child(progression);progression.set_process(false)
	resource_lifecycle()
	for action: String in ["sprint","move_forward"]:Input.action_release(action)
	coop.members.clear();main.queue_free();await process_frame
	if audio:audio.name="Audio"
	FileAccess.open("user://story-party-resources.json",FileAccess.WRITE).store_string(JSON.stringify({"checks":checks,"failures":failures,"movement":rows},"  "))
	print("PERK87_RESULT ",checks-failures,"/",checks);quit(int(failures>0))
