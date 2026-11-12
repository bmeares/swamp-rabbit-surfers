extends "res://../tools/check_b81_sports_audio.gd"
# ARCHIVED b93: differential audit of the legacy cue observer: ring / item / weapon / pickup cues, Crown Chase, Bulldog and Trail Sprint cues (removed from party/audio.gd in b93) and a greenville_routes.gd route payload (deleted); see check_party_audio, check_b93_party_audio
# Behavioral parity, detached cue history, and paired CPU/size proof. No voices or saves.
var reference: Node
var report: Array=[]
func state_for(kind: String,round_id:=1) -> Dictionary:
 var value:=snapshot(kind,round_id)
 for row in value.roster.values():row.merge({"searcher":false,"item":"","weapon":"foam","pickup":0.0})
 value.playground={"headstart":5.0,"holder":"","wave":1,"hazards":[]}
 return value
func compare(value: Dictionary,ids: Array,label: String) -> Array:
 var actual: Array=sound.observe(value,ids)
 if reference:
  var expected: Array=reference.observe(value,ids)
  check(actual==expected,label+" matches previous observer"+(" expected="+str(expected)+" actual="+str(actual) if actual!=expected else ""))
 return actual
func expect(value: Dictionary,ids: Array,wanted: Array,label: String):
 check(compare(value,ids,label)==wanted,label)
func heavy(kind: String,props:=0) -> Dictionary:
 var value:=state_for(kind)
 var route: Array=[]
 for point in load("res://party/greenville_routes.gd").sampled(load("res://party/greenville_routes.gd").TRAIL):route.append([point.x,0.0,point.y])
 value.greenville={"route":route,"launches":route.slice(0,6),"stops":route.slice(0,3),"baskets":{}}
 value.toybox={"props":{},"players":{},"events":[],"holds":{}}
 for index in props:value.toybox.props[str(index)]={"kind":"crate","at":[index,2.0,0.0],"rotation":[0.0,0.0,0.0],"velocity":[0.0,0.0,0.0],"angular":[0.0,0.0,0.0],"holder":"","broken":false,"damage":0.0,"data":{"team":index%2,"history":[1,2,3,4]}}
 for row in value.roster.values():row.appearance={"build":"male","outfit":"casual","gear":{"costume":"party_costume_hero","head":"party_hat_rabbit"}};row.last=[0.0,0.0,0.0]
 value.cup={"assignments":{},"events":[{"id":"1:trail_sprint","metrics":[3,2],"points":[3,0]}],"totals":[3,0]}
 return value
static func timed(observer: Node,value: Dictionary,ids: Array) -> Dictionary:
 for warmup in 8:observer.observe(value,ids)
 var samples: Array=[];var total:=0.0
 for index in 1200:
  var began:=Time.get_ticks_usec();observer.observe(value,ids);var elapsed:=Time.get_ticks_usec()-began;samples.append(elapsed);total+=elapsed
 samples.sort()
 return {"mean_us":total/samples.size(),"median_us":samples[samples.size()/2],"p95_us":samples[ceili(samples.size()*.95)],"history_bytes":JSON.stringify(observer.previous).length(),"state_bytes":JSON.stringify(value).length()}
func run():
 for node in root.get_children():node.process_mode=Node.PROCESS_MODE_DISABLED
 SOUND=load("res://party/audio.gd");sound=SOUND.new()
 for arg in OS.get_cmdline_user_args():
  if arg.begins_with("--reference="):reference=load(arg.trim_prefix("--reference=")).new()
 var ids: Array=["1","local2","local3","local4","local5","local6"]
 var value:=state_for("race");value.phase="countdown";value.countdown=3.0
 expect(value,ids,["party_tick"],"first countdown tick")
 expect(value,ids,[],"duplicate countdown silent")
 value.countdown=1.0;expect(value,ids,["party_tick"],"late countdown current tick only")
 value.phase="playing";expect(value,ids,["party_go"],"authoritative GO")
 for row in value.roster.values():row.ring+=1;row.item="tailwind"
 expect(value,ids,["party_ring"],"six checkpoints deduplicate and take pickup priority")
 value.roster["1"].item="";compare(value,ids,"item consumed");value.roster["1"].item="bubble";expect(value,ids,["party_pickup"],"legacy item pickup")
 value.roster["1"].weapon="paint";expect(value,ids,["party_pickup"],"legacy weapon change")
 value.roster["1"].pickup=4.0;expect(value,ids,["party_pickup"],"legacy station pickup counter")
 for seconds in [10.0,6.8,3.0,0.0]:
  value.remaining=seconds;expect(value,ids,[] if seconds==0 else ["party_countdown_urgent" if seconds<=3 else "party_countdown"],"remaining boundary "+str(seconds))
 value.phase="results";value.cup_complete=true;expect(value,ids,["party_cup"],"Cup fanfare keeps priority and two-cue cap")
 expect({},ids,[],"stop clears cue history")
 expect(value,ids,["party_cup"],"fresh Cup results preserve finale")
 for kind in ["manhunt","crown_chase","bulldog","shootout","platform_climb"]:
  value=state_for(kind,int(value.round)+1);expect(value,ids,[],"join "+kind+" does not replay history")
  if kind=="manhunt":
   value.playground.headstart=0;expect(value,ids,["party_seek"],"Manhunt headstart expiry")
   for row in value.roster.values():row.searcher=true
   expect(value,ids,["party_seek"],"six local search-team joins deduplicate")
  elif kind=="crown_chase":
   value.playground.holder="1";expect(value,ids,["party_crown"],"crown pickup")
   value.playground.holder="local2";expect(value,ids,["party_crown"],"crown transfer")
  elif kind=="bulldog":value.playground.wave=2;expect(value,ids,["party_wave"],"Bulldog wave increment")
  else:value.roster["1"].points+=1;expect(value,ids,[] if kind=="shootout" else ["party_tag"],kind+" score increment"+(" (Foam Tag hits sound once via its own zap/flop events)" if kind=="shootout" else ""))
  expect(value,ids,[],kind+" held snapshot stays silent")
 value=state_for("soccer",30);compare(value,["1"],"local-seat history baseline")
 value.roster.local2.ring=1;expect(value,["1","local2"],["party_ring"],"newly local seat retains previously observed remote history")
 value.roster.erase("local2");compare(value,ids,"removed seat")
 value.roster.local2={"ring":20};expect(value,ids,[],"rejoined seat does not replay missing history")
 value.roster.local3={};compare(value,ids,"empty seat row")
 value.roster.local3={"ring":10};expect(value,ids,[],"first nonempty seat row does not invent a pickup")
 value=state_for("soccer",31);compare(value,ids,"pause baseline");value.circuit_paused=true;value.team_game.goal_seq+=1;expect(value,ids,[],"host pause consumes event counters silently")
 value.circuit_paused=false;expect(value,ids,[],"resume does not replay paused goal")
 # Snapshot containers are detached, including an unexpected nested cue value.
 value=heavy("trail_sprint",32);sound.observe(value,ids)
 var saved: Dictionary=sound.previous.duplicate(true)
 value.roster["1"].ring=100;value.playground.headstart=0;value.team_game.goal_seq=9;value.longball.land_seq=9;value.greenville.route[0][0]=999;value.toybox.props["0"].data.team=7
 check(sound.previous==saved,"in-place source changes cannot mutate cue history")
 check(not sound.previous.has("greenville") and not sound.previous.has("toybox") and not sound.previous.has("cup") and not sound.previous.roster["1"].has("appearance"),"history excludes routes, props, Cup ledgers and outfits")
 var odd:=state_for("race");odd.roster["1"].item={"nested":[1,2]};var remembered: Dictionary=SOUND._cue_snapshot(odd);odd.roster["1"].item.nested[0]=99
 check(remembered.roster["1"].item.nested[0]==1,"unexpected mutable cue values are also detached")
 var sparse:=state_for("manhunt",32);sparse.playground={"unused":true};compare(sparse,ids,"nonempty playground without cue fields");sparse.playground.headstart=5.0;compare(sparse,ids,"sparse headstart begins");sparse.playground.headstart=0.0;expect(sparse,ids,["party_seek"],"nonempty-section semantics survive field projection")
 # Differential fuzz covers valid mixed cue increments and same-round changes.
 if reference:
  var random:=RandomNumberGenerator.new();random.seed=8207;value=state_for("race",40)
  for step in 500:
   var row: Dictionary=value.roster[ids[random.randi_range(0,5)]]
   match random.randi_range(0,12):
    0:value.round+=1
    1:value.phase=["countdown","playing","results"][random.randi_range(0,2)]
    2:value.kind=["soccer","baseball","trail_sprint","race","manhunt","crown_chase","bulldog","shootout","platform_climb"][random.randi_range(0,8)]
    3:value.remaining=maxf(0,float(value.remaining)-random.randf_range(.1,7));value.countdown=maxf(0,float(value.countdown)-.2)
    4:row.ring+=1;row.item="bubble" if row.item=="" else ""
    5:row.weapon="foam" if row.weapon!="foam" else "paint";row.pickup+=1
    6:row.searcher=not row.searcher;row.points+=1
    7:value.playground.holder=ids[random.randi_range(0,5)];value.playground.wave+=1;value.playground.headstart=0 if float(value.playground.headstart)>0 else 5
    8:value.team_game.goal_seq+=1;value.team_game.kick_seq+=1;value.team_game.bounce_seq+=1
    9:value.longball.launch_seq+=1;value.longball.land_seq+=1;value.longball.hit_seq+=1
    10:row.swing_seq+=1;row.kick_seq+=1
    11:row.trail_off_time=2.1 if float(row.trail_off_time)<2 else 0;row.trail_off_returns+=1
    12:value.circuit_paused=not bool(value.circuit_paused)
   compare(value,ids,"mixed snapshot "+str(step))
 for entry in [["trail_sprint",0],["soccer",1],["baseball",2],["platform_climb",32]]:
  value=heavy(str(entry[0]),int(entry[1]));var after:=timed(sound,value,ids);var result: Dictionary={"kind":entry[0],"props":entry[1],"after":after}
  if reference:result.before=timed(reference,value,ids);check(float(after.mean_us)<float(result.before.mean_us) and int(after.history_bytes)<int(result.before.history_bytes)/2,str(entry[0])+" cue history is smaller and faster than full-state copy")
  report.append(result);print("PARTY_AUDIO82_PERF ",JSON.stringify(result))
 FileAccess.open(ProjectSettings.globalize_path("res://../build/checks/b82-party-audio.json"),FileAccess.WRITE).store_string(JSON.stringify(report,"  "))
 sound.free()
 if reference:reference.free()
 print("PARTY_AUDIO82_RESULT checks=",checks," failures=",failures);quit(failures)
