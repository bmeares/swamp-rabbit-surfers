extends "res://../tools/check_b87_racing_progress.gd"
func scene():
 reset()
 for id: String in owner.actors:
  if id not in ["1","2"]:owner.actors[id].position=Vector3(500,0,500)
 owner.actors["1"].position=game.at_distance(0);owner.actors["1"].rotation.y=PI
 owner.actors["2"].position=game.at_distance(10)
func fire():
 owner.state.roster["1"].item="confetti";owner.state.roster["1"].ready=0;game.action("1","use")
func animate(seconds: float):
 for i in ceili(seconds/.025):
  owner._clock+=.025;owner.state.elapsed+=.025;game._shot_tick(.025,owner.actors)
func run():
 for node in root.get_children():node.process_mode=Node.PROCESS_MODE_DISABLED
 scene();owner.state.roster["2"].boost=1.8;fire()
 check(owner.state.racing.shots.size()==1 and owner.state.roster["2"].slow==0,"Trail Popper launches a visible traveling shot instead of an instant cone hit")
 var shot: Dictionary=owner.state.racing.shots[0]
 check(shot.owner=="1" and shot.target=="2" and shot.at.is_finite() and shot.forward.is_normalized() and shot.life==3,"authoritative pure shot state is finite and renderer-ready")
 var before: Vector3=shot.at;var heading: Vector3=shot.forward;animate(.025)
 check(owner.state.racing.shots.size()==1 and owner.state.racing.shots[0].at.distance_to(before)<.001 and not game.incoming("2").is_empty(),"a brief visible windup warns the rival before the shot moves")
 animate(game.POP_WINDUP)
 check(owner.state.racing.shots.size()==1 and owner.state.racing.shots[0].at.distance_to(before)>.5,"the warned shot then travels through the world")
 check(heading.angle_to(owner.state.racing.shots[0].forward)<=.95*.025+.001,"homing has a bounded turn rate")
 animate(1.0)
 check(owner.state.racing.shots.is_empty() and owner.state.roster["2"].slow==.85,"swept rider contact consumes one shot and applies only a short slowdown")
 check(owner.effects.is_empty() and owner.state.racing.events.filter(func(e):return e.kind=="tag").size()==1,"an offensive hit has one semantic cue and never a knock/teleport effect")
 check(owner.state.roster["2"].boost==0 and owner.state.roster["2"].race.feedback.kind=="tagged" and owner.state.roster["1"].race.feedback.kind=="hit","tag cancels victim boost and gives distinct attacker/victim notices")
 var event: Dictionary=owner.state.racing.events.back()
 check(event.kind=="tag" and event.rider=="2" and event.attacker=="1" and owner.state.roster["1"].race.poppers_hit==1,"hit event preserves owner, victim and one authoritative hit statistic")
 check(float(owner.state.roster["2"].race.feedback.until)>owner.state.elapsed and float(owner.state.roster["2"].race.feedback.until)<=owner.state.elapsed+1.2,"brief tag feedback has a bounded expiry")
 scene();owner.state.roster["2"].shield=2.0;fire();animate(1.0)
 check(owner.state.roster["2"].shield==0 and owner.state.roster["2"].slow==0 and owner.state.racing.shots.is_empty(),"Bubble absorbs and consumes a traveling shot")
 check(owner.state.racing.events.filter(func(e):return e.kind=="guard").size()==1,"shield interception has one bounded semantic cue")
 check(owner.state.roster["2"].race.feedback.kind=="block" and owner.state.roster["1"].race.feedback.kind=="blocked" and owner.state.roster["2"].race.blocks==1,"shield interception reports distinct block notices and one block")
 check(owner.state.racing.events.back().attacker=="1","guard cue retains attacker ownership")
 scene()
 var wall:=StaticBody3D.new();wall.collision_layer=16384;wall.collision_mask=0
 var shape:=BoxShape3D.new();shape.size=Vector3(6,3,.35);var collision:=CollisionShape3D.new();collision.shape=shape;wall.add_child(collision);owner.main.add_child(wall);wall.position=Vector3(20,1,4)
 await physics_frame;await physics_frame;fire();animate(1.0)
 check(owner.state.racing.shots.is_empty() and owner.state.roster["2"].slow==0,"dedicated physical track walls stop the projectile before its rival")
 check(owner.state.racing.events.filter(func(e):return e.kind=="impact").size()==1,"wall contact produces one bounded impact feedback event")
 check(owner.state.roster["1"].race.get("feedback",{}).is_empty() and owner.state.roster["2"].race.get("feedback",{}).is_empty(),"a wall miss cannot claim a hit or tag notice")
 scene()
 for i in 6:fire()
 var uses: int=owner.state.roster["1"].race.items_used;fire()
 check(owner.state.racing.shots.size()==6 and owner.state.roster["1"].item=="confetti" and owner.state.roster["1"].race.items_used==uses,"six-shot cap preserves a held item rather than spawning or losing a seventh")
 animate(3.2)
 check(owner.state.racing.shots.is_empty() and owner.state.racing.events.size()<=8,"shot lifetime and shared feedback history stay bounded")
 scene();fire();var paused: Array=owner.state.racing.shots.duplicate(true)
 owner.state.circuit_paused=true;animate(.5)
 check(owner.state.racing.shots==paused,"host pause freezes projectile positions and lifetimes")
 owner.state.circuit_paused=false;owner.preparing=true;animate(.5)
 check(owner.state.racing.shots==paused,"loading preparation cannot simulate offensive items")
 owner.preparing=false;owner.host=false;animate(.5)
 check(owner.state.racing.shots==paused,"clients only render authoritative shots")
 owner.host=true;owner.state.phase="results";animate(.5)
 check(owner.state.racing.shots==paused,"results freeze offensive item simulation")
 owner.main.free();await process_frame
 print("RACE87_ITEMS_RESULT ",checks," checks ",failures," failures");quit(1 if failures else 0)
