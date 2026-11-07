extends "res://../tools/check_b81_launch_off.gd"
# Scoring uses actual module state/rigid bodies; the existing suite separately
# witnesses posed wrist contacts and complete native physics flights.
var clean_state: Dictionary={}
var game: RefCounted
var team_ids: Array=[]
func reset_rally():
 party.state.longball=clean_state.duplicate(true)
 party.state.phase="playing";party.state.elapsed=0;party.state.circuit_paused=false;paused=false
 for id in party.state.roster:
  var row: Dictionary=party.state.roster[id];row.swing_at=-99.0;row.swing_ready=0.0;row.swing_phase="rally"
  var actor: Node3D=party._riders()[id];actor.party_locked=false
 for team in 2:party.toybox().reset_prop(game.bag_id(team),game.anchor(team))
 game.shafts.clear()
func contact(id: String,at: float,animation_quality:=1.0):
 party.state.elapsed=at
 party.state.roster[id].swing_at=at-game.SWING.CONTACT_TIME
 game._contact(id,party.toybox().body(game.bag_id(game.team_of(id))),animation_quality,at)
func perfect_script(ids: Array) -> Array:
 var progression: Array=[]
 for beat in 16:
  contact(str(ids[posmod(beat,ids.size())]),(beat+.5)*game.BEAT_SECONDS)
  progression.append(float(game._team_row(game.team_of(ids[0])).power))
 return progression
func run():
 for node in root.find_children("*","Node",true,false):node.process_mode=Node.PROCESS_MODE_DISABLED;node.set_process(false);node.set_physics_process(false)
 fx=load("res://../tools/party_bots_fixture.gd")
 await setup(6)
 game=party._game_module().baseball();clean_state=party.state.longball.duplicate(true)
 var team: int=game.team_of("1")
 for id in party.state.roster:
  if game.team_of(id)==team:team_ids.append(id)
 check(team_ids.size()==3,"three teammates share one scoring opportunity per beat")
 reset_rally()
 var solo:=perfect_script([team_ids[0]])
 check(solo[7]<100 and solo[11]<100,"clean early and middle rallies cannot fill an old100-percent meter")
 check(solo.back()>100 and int(game._team_row(team).combo)==16,"Drive and a solo streak both grow beyond the old caps")
 check(float(solo.back())-float(solo[11])>float(solo[3]),"the last four clean beats add more Drive than the first four")
 check(game.launch_speed(float(solo.back()),1)>game.launch_speed(float(solo[11]),1),"late-earned Drive still improves physical launch speed")
 var solo_drive: float=solo.back()
 reset_rally();var linked:=perfect_script([team_ids[0],team_ids[1]])
 check(float(linked.back())>solo_drive*1.08 and float(linked.back())<solo_drive*1.15,"well timed teammate links add a useful bounded bonus")
 check(int(game._team_row(team).combo)==16 and int(game._team_row(team).team_links)==15,"team links retain an uncapped16-beat streak without multiplying scoring slots")
 var linked_drive: float=linked.back()
 reset_rally()
 contact(team_ids[0],.10);var weak: float=game._team_row(team).power
 contact(team_ids[0],.45)
 check(game._team_row(team).power==weak,"repeated same-player contacts cannot repair or farm the same beat")
 contact(team_ids[1],.45)
 var rescued: float=game._team_row(team).power
 check(rescued>weak and absf(rescued-float(solo[0]))<.0001,"a teammate rescues weak timing by awarding only the missing best-hit credit")
 for index in 30:contact(team_ids[index%3],.46+index*.001)
 check(game._team_row(team).power==rescued and int(game._team_row(team).combo)==1,"thirty extra contacts cannot multiply one beat's Drive or streak")
 reset_rally()
 contact(team_ids[0],1.35);var newer: float=game._team_row(team).power
 contact(team_ids[1],.45);contact(team_ids[2],1.35)
 check(game._team_row(team).power==newer,"out-of-order older contact times cannot reopen and repay an old beat")
 reset_rally()
 for index in 22:
  var at: float=.1+index*game.SWING.LENGTH
  if at<game.RALLY_SECONDS:contact(team_ids[0],at)
 var mash: float=game._team_row(team).power
 check(solo_drive>mash*1.35,"fewer clean rhythmic swings beat a larger stream of recovery-speed button mashing")
 reset_rally()
 for index in 56:
  var at:=.02+index*.25
  if at<game.RALLY_SECONDS:contact(team_ids[index%3],at)
 var team_mash: float=game._team_row(team).power
 check(linked_drive>team_mash*1.10,"coordinated teammate timing beats three players spamming contacts")
 print("LAUNCH85_PROGRESS solo=",solo_drive," linked=",linked_drive," solo_mash=",mash," team_mash=",team_mash," per_beat=",solo)
 reset_rally()
 for beat in 16:contact(team_ids[0],(beat+.5)*game.BEAT_SECONDS, .45)
 check(absf(float(game._team_row(team).power)-solo_drive)<.0001,"outfit proportions and first-intersection physics ticks cannot change earned Drive")
 reset_rally();contact(team_ids[0],.45);contact(team_ids[0],1.35)
 var earned: float=game._team_row(team).power
 party.state.elapsed=3.0;game.tick(0,party._riders())
 check(game._team_row(team).combo==0 and game._team_row(team).power==earned,"missing beats drops the streak while preserving all earned Drive")
 contact(team_ids[0],3.15)
 check(game._team_row(team).combo==1 and game._team_row(team).power>earned,"a player can immediately rebuild after a missed beat")
 var body: RigidBody3D=party.toybox().body(game.bag_id(team))
 body.position+=Vector3.UP*10;var before_recovery: float=game._team_row(team).power
 game._tether_tick(team,0,party.state.elapsed)
 check(game._team_row(team).power==before_recovery,"physical bag recovery never destroys legitimate rally progress")
 reset_rally();party.state.elapsed=.10;var first: Dictionary=game.phase_info(team_ids[0]);party.state.elapsed=.28;var second: Dictionary=game.phase_info(team_ids[0])
 check(first.timing!=second.timing and first.phase=="rally","rally guidance predicts the strike's green beat instead of waiting until launch")
 reset_rally()
 var actor: Node3D=party._riders()[team_ids[0]];var row: Dictionary=party.state.roster[team_ids[0]]
 party.state.elapsed=13.85;game.action(team_ids[0],"use")
 party.state.longball.phase="launch";party.state.longball.phase_at=14;party.state.longball.next_at=19
 for target in party.state.longball.teams.values():target.phase="launch"
 for index in 20:party.state.elapsed=14+index*.01;game._bat_contacts(team_ids[0],actor,party.state.elapsed)
 check(int(party.state.longball.launch_seq)==0,"a rally swing crossing the countdown never accidentally spends the team's launch")
 row.swing_ready=0
 check(sweep_hit(game,team_ids[0],14.9) and int(party.state.longball.launch_seq)==1,"a fresh deliberate launch still requires and accepts the same physical bat contact")
 reset_rally();perfect_script([team_ids[0],team_ids[1]])
 var retained: Dictionary=party.state.longball.duplicate(true)
 paused=true;game.tick(20,party._riders());game.action(team_ids[0],"use");paused=false
 check(party.state.longball==retained,"pause preserves beat clocks, Drive, streak and event counters exactly")
 party.state.circuit_paused=true;game.tick(20,party._riders());party.state.circuit_paused=false
 check(party.state.longball==retained,"remote circuit pause also holds the complete progression")
 game._new_heat(30)
 check(game._team_row(team).power==0 and game._team_row(team).combo==0 and game._team_row(team).beat_hitters.is_empty() and game._team_row(team).clean_hits==0,"a new heat resets scoring opportunities and feedback without carrying an old streak")
 var minimum: float=game.launch_speed(0,.5);var prior: float=minimum;var increasing:=true
 for drive in range(1,210):
  var speed: float=game.launch_speed(drive,1);increasing=increasing and speed>prior;prior=speed
 check(increasing and prior<39,"all legitimately reachable Drive values produce increasing finite launch speed below the safety ceiling")
 check(game.launch_speed(140,.5)<game.launch_speed(140,1)*.9,"the final green launch timing meaningfully affects the payoff")
 check(game.RALLY_SECONDS==14 and game.HEATS*(game.RALLY_SECONDS+game.LAUNCH_SECONDS+game.FLIGHT_SECONDS+game.RESULT_SECONDS)<90,"the richer three-heat pacing remains inside the authored90-second event")
 await clear()
 print("LAUNCH85_RHYTHM_RESULT checks=",checks," failures=",failures);quit(failures)
