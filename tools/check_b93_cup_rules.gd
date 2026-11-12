extends "res://../tools/check_b87_racing_progress.gd"
# b93 review, Scope A host rules on the progress fixture (a 125.7 m circle, 12 m
# wide, fake riders): late position samples (A1), pickups need tracking (A3),
# the per-rider pace bound (A4) and the cheap notes (Reset vs Popper, a victim's
# own dropped stack).
#   tools/run_check.sh check_b93_cup_rules
const TICK:=1.0/60
func check(value: bool,label: String):
 checks+=1;print("CUP93_RULES ","PASS " if value else "FAIL ",label)
 if not value:failures+=1
func fixture(laps:=2):
 # The fixture's riders belong to this peer, so only simulated steps size their
 # credit however fast or slow this check runs; remote() makes one a guest's.
 reset()
 if laps!=2:
  owner.state.racing.laps=laps;game=RACE.new(owner);game._ensure()
func remote(id: String):owner.actors[id].set_multiplayer_authority(2)
## A4 fixtures ride a bare road: the circle's pads and orbs would (honestly) raise the bound.
func bare():game.features.clear();game.orbs.clear();owner.state.config.items=false
## Ride the centreline at `speed` m/s for `seconds`, starting at `from`. Returns the end station.
func ride(id: String,from: float,speed: float,seconds: float) -> float:
 var distance:=from
 for i in roundi(seconds/TICK):
  distance+=speed*TICK;step(id,game.at_distance(distance),TICK)
 return distance
func hold(id: String,seconds: float):
 var at: Vector3=owner.actors[id].position
 for i in roundi(seconds/TICK):step(id,at,TICK)
func run():
 for node in root.get_children():node.process_mode=Node.PROCESS_MODE_DISABLED
 await late_samples()
 await pickups()
 await notes()
 await pace()
 owner.main.free();await process_frame
 print("CUP93_RULES_RESULT ",checks," checks ",failures," failures");quit(1 if failures else 0)

func late_samples():
 # A1: the reviewer's reproduction. 38 m/s, one 0.25 s gap, then ordinary riding.
 fixture();drive("1",0,20)
 var row: Dictionary=owner.state.roster["1"]
 step("1",game.at_distance(29.5),.25)
 check(bool(row.race.tracked) and absf(float(row.race.cursor)-29.5)<.2,"A1: one 0.25 s late sample at 38 m/s is accepted (cursor %.1f, tracked %s)"%[float(row.race.cursor),str(row.race.tracked)])
 var at:=ride("1",29.5,27.0,2.0)
 check(bool(row.race.tracked) and absf(float(row.race.cursor)-at)<.5 and int(row.race.recoveries)==0,"A1: progress keeps counting after the late sample (cursor %.1f, rider %.1f)"%[float(row.race.cursor),at])
 check(int(row.race.get("rejects",0))==0,"A1: an honest rider with one late sample is never rejected")
 # The same gap as held-then-jump host ticks (packets arriving in a burst).
 fixture();drive("1",0,20);row=owner.state.roster["1"]
 hold("1",.25);step("1",game.at_distance(29.5),TICK)
 check(bool(row.race.tracked) and absf(float(row.race.cursor)-29.5)<.2,"A1: a 0.25 s stall followed by one catch-up sample is accepted")
 # A long host frame: the simulated step is 1/60 s but 0.25 s really passed.
 fixture();remote("1");drive("1",0,20);row=owner.state.roster["1"]
 OS.delay_msec(250);step("1",game.at_distance(29.5),TICK)
 check(bool(row.race.tracked) and absf(float(row.race.cursor)-29.5)<.2,"A1: a 0.25 s host frame followed by a guest's delayed sample is accepted (wall clock)")
 # The host's own riders are simulated, so the same host frame gives them nothing.
 fixture();drive("1",0,20);row=owner.state.roster["1"]
 OS.delay_msec(250);step("1",game.at_distance(29.5),TICK)
 check(not bool(row.race.tracked) and float(row.race.cursor)<20.5,"A1: a rider this peer simulates gets no wall-clock credit (deterministic fixtures)")
 # A hitching host cannot bank credit: ten 0.7 s frames in a row hand a guest
 # at most SAMPLE_GAP_CAP each, and a resumed pause starts from the simulated step.
 fixture();remote("1");drive("1",0,20);row=owner.state.roster["1"]
 OS.delay_msec(700);step("1",game.at_distance(20.0+46.0*.7),TICK)
 check(not bool(row.race.tracked) and float(row.race.cursor)<20.5,"A1: a 0.7 s host frame does not credit a 32 m jump (one sample covers at most %.1f s)"%float(game.SAMPLE_GAP_CAP))
 fixture();remote("1");drive("1",0,20);row=owner.state.roster["1"]
 owner.state.circuit_paused=true;game.tick(TICK,owner.actors);OS.delay_msec(300);owner.state.circuit_paused=false
 step("1",game.at_distance(29.5),TICK)
 check(not bool(row.race.tracked) and float(row.race.cursor)<20.5,"A1: time spent paused is never credited on resume")
 # A 30 fps host runs two physics ticks per frame: credit follows the wall clock, not 1.5x it.
 fixture();remote("1");row=owner.state.roster["1"]
 var credited:=0.0
 for frame in 12:
  OS.delay_msec(33)
  for n in 2:credited+=float(game._real_step(TICK))
 check(credited<.033*12*1.25,"A1: two ticks per 33 ms frame credit the time that passed (%.3f s for %.3f s)"%[credited,.033*12])
 # A 1 s stall is beyond the per-sample credit but the rider is on the road and
 # the distance fits the time since its last accepted sample: tracked at once.
 fixture();drive("1",0,20);row=owner.state.roster["1"]
 hold("1",1.0);step("1",game.at_distance(52.0),TICK)
 check(bool(row.race.tracked) and absf(float(row.race.cursor)-52.0)<.2,"A1: a 1 s stall then a 32 m catch-up sample is re-acquired at once (cursor %.1f)"%float(row.race.cursor))
 at=ride("1",52.0,26.0,.5)
 check(bool(row.race.tracked) and absf(float(row.race.cursor)-at)<.5 and int(row.race.recoveries)==0 and owner.effects.is_empty(),"A1: riding on after it keeps counting, with no teleport")
 # A forward teleport cannot beat the bound by waiting: it is only accepted
 # once enough time has passed to have ridden it.
 fixture();drive("1",0,20);row=owner.state.roster["1"]
 var earned:=float(row.race.cursor)
 step("1",game.at_distance(44.0),TICK);hold("1",.4)
 check(not bool(row.race.tracked) and float(row.race.cursor)==earned,"A1: a 24 m forward teleport is not credited before it could have been ridden")
 hold("1",.5)
 check(bool(row.race.tracked) and absf(float(row.race.cursor)-44.0)<.5,"A1: ...and is re-acquired once that time has passed")
 # A stall too long to make up (2 s, 60 m): untracked while the rider rides on,
 # then returned to the last accepted road position after about 3 s. No longer permanent.
 fixture();drive("1",0,20);row=owner.state.roster["1"];earned=float(row.race.cursor)
 hold("1",2.0);step("1",game.at_distance(80.0),TICK);ride("1",80.0,2.0,2.5)
 check(float(row.race.cursor)==earned and int(row.race.recoveries)==0 and not bool(row.race.tracked),"A1: a 2 s stall is not credited and the rider is left alone for 2.5 s")
 hold("1",.8)
 check(int(row.race.recoveries)==1 and not owner.effects.is_empty() and owner.effects.back().kind=="rescue" and owner.effects.back().at.distance_to(game.at_distance(earned)+Vector3.UP*.45)<.3,"A1: about 3 s untracked returns the rider to the last accepted road position (recoveries %d)"%int(row.race.recoveries))
 check(float(row.race.cursor)==earned and bool(row.race.tracked),"A1: the automatic return awards no progress and resumes tracking")
 at=ride("1",earned,20.0,1.0)
 check(bool(row.race.tracked) and absf(float(row.race.cursor)-at)<.5,"A1: progress counts again after the automatic return (cursor %.1f)"%float(row.race.cursor))
 # Off the road entirely: the same automatic return.
 fixture();drive("1",0,20);row=owner.state.roster["1"];earned=float(row.race.cursor)
 step("1",Vector3.ZERO,TICK);hold("1",3.3)
 check(int(row.race.recoveries)==1 and float(row.race.cursor)==earned,"A1: a rider left off the road for 3 s is returned to it")

func pickups():
 # A3: an untracked (teleported) rider collects nothing.
 fixture();var two: Dictionary=owner.state.roster["2"]
 step("2",game.at_distance(2),TICK);step("2",game.at_distance(3),TICK)
 var crate: Vector3=game.supply_position(0)
 step("2",crate,TICK)
 check(not bool(two.race.tracked) and str(two.item)=="" and int(two.race.pickups)==0,"A3: a teleport to a crate is untracked and collects no supply (item '%s')"%str(two.item))
 fixture();two=owner.state.roster["2"]
 two.race.power={"speed":0,"sprint":0,"jump":0}
 step("2",game.at_distance(2),TICK);step("2",game.at_distance(3),TICK)
 var orb: Vector3=game.orb_position(0)-Vector3.UP*.9
 step("2",orb,TICK)
 check(not bool(two.race.tracked) and int(two.race.orbs)==0,"A3: a teleport to a power orb grants no stack (orbs %d)"%int(two.race.orbs))
 # The honest path still works.
 var station: float=float(game._supply_fractions[0])*float(game.length)
 fixture();two=owner.state.roster["2"];drive("2",0,station-6.0)
 check(str(two.item)=="","A3: no supply before the crate row")
 drive("2",station-6.0,station+1.0)
 check(bool(two.race.tracked) and str(two.item)!="" and int(two.race.pickups)==1,"A3: riding through the crate row still collects one supply")

func pace():
 # A4: the bound follows what the host knows about the ride.
 # (elapsed 10 s: past the start-turbo window, which allows a little more)
 fixture(5);owner.state.elapsed=10.0;var row: Dictionary=owner.state.roster["1"]
 var early: float=game._pace_bound({"race":{},"tuning":{"vehicle":"bike"}},TICK)
 var plain: float=game._pace_bound(row,TICK)
 check(plain>27.0 and plain<33.0,"A4: a lap-1 City bike with no stacks is bounded near its own ceiling (%.1f m/s, was 46)"%plain)
 owner.state.elapsed=1.0
 early=game._pace_bound({"race":{},"tuning":{"vehicle":"bike"}},TICK);owner.state.elapsed=10.0
 check(early>plain+3.0 and early<40.0,"A4: the first seconds after GO allow for a rocket start (%.1f m/s)"%early)
 bare();ride("1",0,27.0,12.0)
 check(int(row.race.get("rejects",0))==0 and bool(row.race.tracked) and float(row.race.cursor)>320,"A4: an honest 27 m/s lap-1 ride is never rejected (rejects %d)"%int(row.race.get("rejects",0)))
 fixture(5);bare();owner.state.elapsed=10.0;row=owner.state.roster["1"]
 var end:=ride("1",0,44.0,12.0)
 var allowed: float=plain*12.0+plain*float(game.PACE_WINDOW)+5.0
 check(int(row.race.get("rejects",0))>0 and float(row.race.cursor)<allowed,"A4: a lap-1 bike held at 44 m/s is rejected and cannot outrun its bound (cursor %.0f of %.0f ridden, allowed %.0f, rejects %d)"%[float(row.race.cursor),end,allowed,int(row.race.get("rejects",0))])
 # The same speed is honest for a fully stacked, boosted ride.
 fixture(5);owner.state.elapsed=10.0;row=owner.state.roster["1"]
 row.race.power={"speed":3,"sprint":3,"jump":3};row.boost=60.0
 var stacked: float=game._pace_bound(row,TICK)
 ride("1",0,40.0,12.0)
 check(stacked>44.0 and stacked<=46.01 and int(row.race.get("rejects",0))==0 and float(row.race.cursor)>470,"A4: a maxed, boosted ride at the 40 m/s model cap is never rejected (bound %.1f, rejects %d)"%[stacked,int(row.race.get("rejects",0))])
 # A boost that just ended still covers the coasting speed.
 row.boost=0.0
 var after: float=game._pace_bound(row,TICK)
 check(after>stacked-.1 and after<=stacked,"A4: the bound eases down after a boost instead of dropping under a coasting rider (%.2f -> %.2f)"%[stacked,after])
 # The corridor is the drivable road at that station plus a margin.
 check(absf(float(game._corridor(10.0))-(game.width*.5+game.CORRIDOR_MARGIN))<.01,"A4: the corridor follows the road's half width (%.2f m)"%float(game._corridor(10.0)))

func notes():
 # Manual Reset must not hand out a Popper-proof window; an automatic rescue still does.
 fixture();drive("1",0,20);var row: Dictionary=owner.state.roster["1"]
 owner._clock+=3;row.shield=0.0;game.action("1","interact")
 check(int(row.race.recoveries)==1 and float(row.race.get("recovery_until",0))<=float(owner.state.elapsed) and float(row.shield)<=0.0,"note: a manual Reset grants no shot immunity or shield (until %.2f, now %.2f, shield %.2f)"%[float(row.race.get("recovery_until",0)),float(owner.state.elapsed),float(row.shield)])
 owner._clock+=3;game._recover("1")
 check(float(row.race.get("recovery_until",0))>float(owner.state.elapsed)+1.0 and float(row.shield)>0.0,"note: an automatic rescue keeps its brief protection")
 # A knocked-loose stack cannot be picked up again by the rider who lost it.
 fixture();drive("1",0,20);drive("2",0,10);row=owner.state.roster["1"]
 var two: Dictionary=owner.state.roster["2"]
 row.race.power={"speed":2,"sprint":0,"jump":0};two.race.power={"speed":0,"sprint":0,"jump":0}
 var where: Vector3=owner.actors["1"].position
 game._knock_loose("1",where)
 check(int(row.race.power.speed)==1 and owner.state.racing.get("drops",[]).size()==1,"note: a Popper hit knocks one stack loose as a drop")
 owner.state.elapsed+=1.0;game._drop_tick()
 check(int(row.race.power.speed)==1 and owner.state.racing.drops.size()==1,"note: the victim standing on its own drop cannot re-grab it (speed tier %d)"%int(row.race.power.speed))
 owner.actors["2"].position=where;game._drop_tick()
 check(int(two.race.power.speed)==1 and owner.state.racing.drops.is_empty(),"note: a rival still collects the dropped stack")
