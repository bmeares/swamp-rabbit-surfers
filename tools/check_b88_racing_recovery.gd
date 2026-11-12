extends "res://../tools/check_b87_racing_items.gd"
func check(value: bool,label: String):
 checks+=1;print("RECOVERY88 ","PASS " if value else "FAIL ",label)
 if not value:failures+=1
func run():
 for node in root.get_children():node.process_mode=Node.PROCESS_MODE_DISABLED
 scene();fire();animate(.9) # the shot needs ~0.35 s windup + 0.33 s travel to reach a rider 10 m ahead
 var row: Dictionary=owner.state.roster["2"];var attacker: Dictionary=owner.state.roster["1"]
 var until: float=row.race.get("recovery_until",0);var hits: int=attacker.race.poppers_hit
 check(row.slow==.85 and until>owner.state.elapsed and until<=owner.state.elapsed+2.0,"first real swept hit grants bounded recovery protection")
 row.slow=0;row.boost=.4;fire();animate(.6)
 check(attacker.race.poppers_hit==hits and row.slow==0 and row.boost==.4,"a second traveling shot cannot chain-stun or remove a recovering rider's boost")
 check(row.race.recovery_until==until,"another shot cannot extend the recovery timer")
 owner.state.racing.shots=[];owner.state.elapsed=until+.05;fire();animate(.9)
 check(attacker.race.poppers_hit==hits+1 and row.slow==.85 and row.boost==0,"protection expires and an honest later projectile remains effective")
 check(owner.effects.is_empty() and row.race.recoveries==0,"offensive items never knock, teleport or manufacture course recovery")
 var venue: Script=load("res://party/racing_venue.gd")
 row.shield=3;row.race.bubble_until=0
 check(not venue.bubble_visible(row,float(owner.state.elapsed)),"automatic start and recovery immunity never draw a rider cage")
 row.item="bubble";row.ready=0;game.action("2","use")
 check(venue.bubble_visible(row,float(owner.state.elapsed)) and is_equal_approx(float(row.race.bubble_until),float(owner.state.elapsed)+3),"actually using a Bubble exposes its bounded authoritative visual lifetime")
 row.shield=0
 check(not venue.bubble_visible(row,float(owner.state.elapsed)),"an intercepted Bubble disappears even before its timer expires")
 row.shield=3
 check(not venue.bubble_visible(row,float(owner.state.elapsed)+3.01),"return protection never prolongs an expired earned Bubble visual")
 owner.main.free();await process_frame
 print("RECOVERY88_RESULT checks=",checks," failures=",failures);quit(1 if failures else 0)
