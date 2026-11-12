extends "res://../tools/check_b87_racing_progress.gd"
const SUPPLIES=preload("res://party/racing_items.gd")
func check(ok: bool,label: String):
 checks+=1;failures+=int(not ok);print("CUP_ITEMS ","PASS " if ok else "FAIL ",label)
func arrange():
 reset();owner.state.elapsed=1;owner._clock=1
 var progress: Array=[200,180,160,130,100,60]
 for i in 6:
  var id:=str(i+1);game._sync_progress(owner.state.roster[id],float(progress[i]));owner.actors[id].position=game.at_distance(progress[i])
func run():
 for node in root.get_children():node.process_mode=Node.PROCESS_MODE_DISABLED
 arrange()
 var pool: Array=SUPPLIES.pool(owner.state.roster,"6",game.length,1)
 check(pool.count("jetpack")==1 and pool.count("confetti")>pool.count("bubble") and not pool.has("snack") and not pool.has("tailwind"),"b93: a genuine last-half trailer draws mostly Poppers with one Jetpack chance (speed now comes from power stacks)")
 check(not SUPPLIES.pool(owner.state.roster,"1",game.length,1).has("jetpack") and not SUPPLIES.pool(owner.state.roster,"3",game.length,1).has("jetpack"),"leaders and the front half cannot roll automatic catch-up")
 var roster: Dictionary=owner.state.roster.duplicate(true)
 roster["6"].race.furthest=90
 check(not SUPPLIES.eligible(roster,"6",game.length,1),"reversing far behind earned progress cannot create Jetpack eligibility")
 roster=owner.state.roster.duplicate(true);roster["6"].race.jetpacks_used=2
 check(not SUPPLIES.eligible(roster,"6",game.length,1),"a rider cannot obtain more than two guided packs per race")
 roster=owner.state.roster.duplicate(true);roster["6"].race.jetpack_ready=23
 check(not SUPPLIES.eligible(roster,"6",game.length,22),"a twenty-two second cooldown prevents consecutive guided packs")
 roster={"1":owner.state.roster["1"],"6":owner.state.roster["6"]}
 check(not SUPPLIES.eligible(roster,"6",game.length,1),"solo and two-racer rooms do not award automatic catch-up")
 roster=owner.state.roster.duplicate(true);roster["6"].race.progress=game.length*2-100;roster["6"].race.furthest=roster["6"].race.progress
 check(not SUPPLIES.eligible(roster,"6",game.length,1),"final approach never rolls a guided finish bypass")
 var row: Dictionary=owner.state.roster["6"];var at: Vector3=owner.actors["6"].position;var progress:=float(row.race.progress)
 row.item="jetpack";game.action("6","use")
 check(row.item=="" and row.race.jetpack_until==5.0 and row.race.jetpack_start==1.0 and row.race.jetpacks_used==1,"host activation issues one bounded four-second interval and consumes one item")
 check(owner.actors["6"].position==at and row.race.progress==progress and owner.effects.is_empty(),"activating the pack neither moves the rider nor awards distance")
 check(row.shield==4 and row.boost==4 and row.slow==0 and owner.state.racing.events.back().kind=="jetpack","guided thrust advertises bounded protection and a semantic ignition cue")
 row.item="bubble";row.ready=0;game.action("6","use")
 check(row.item=="bubble" and row.race.items_used==1,"active guidance cannot consume a second overlapping item")
 owner.state.elapsed=1.5
 for other: Dictionary in owner.state.roster.values():other.race.progress=progress+8
 row.race.progress=progress;game._jetpack_tick("6",row,owner.actors["6"])
 check(row.race.jetpack_until<=2.051 and row.race.jetpack_until>2,"catching the leader starts a smooth handoff instead of an automatic pass")
 arrange();row=owner.state.roster["1"];row.item="jetpack";game.action("1","use")
 check(not SUPPLIES.active(row,1) and row.boost==1.8 and row.race.feedback.kind=="jetpack_burst","a held pack used after taking the lead becomes a normal controllable burst")
 arrange();row=owner.state.roster["6"];row.item="jetpack";owner.actors["6"].position.y+=3;game.action("6","use")
 check(row.item=="jetpack" and not row.race.has("jetpack_until") and row.race.feedback.kind=="jetpack_wait","airborne activation keeps the held item until there is a safe road line")
 arrange();row=owner.state.roster["6"];row.race.power={"speed":2,"sprint":1,"jump":0};game._knock_loose("6",Vector3(1,0,1))
 check(int(row.race.power.speed)==1 and owner.state.racing.drops.size()>=1 and str(owner.state.racing.drops.back().kind)=="speed","b93: a Popper hit knocks the highest power stack loose as a grabbable orb")
 for condition: String in ["client","paused","preparing","results"]:
  arrange();row=owner.state.roster["6"];row.item="jetpack"
  if condition=="client":owner.host=false
  elif condition=="paused":owner.state.circuit_paused=true
  elif condition=="preparing":owner.preparing=true
  else:owner.state.phase="results"
  game.action("6","use")
  check(row.item=="jetpack" and not row.race.has("jetpack_until"),condition+" cannot author a guided interval")
 owner.main.free();await process_frame
 print("CUP_ITEMS_RESULT ",checks," checks ",failures," failures");quit(int(failures>0))
