extends "res://../tools/check_b81_party_ui.gd"
# Ordinary CPU controls and actual rigid bodies must follow the moving target.
# No authored character positions, bat contacts or distance awards in this run.
func check(value: bool,label: String,detail: Variant=""):
 checks+=1;print("RALLY88 ","PASS " if value else "FAIL ",label," "+str(detail) if not value else "")
 if not value:failures+=1
func run():
 for node in root.get_children():node.process_mode=Node.PROCESS_MODE_DISABLED
 fixture=load("res://../tools/party_bots_fixture.gd");await setup(1)
 main.lmx.fluor_field=Transform3D(Basis(Vector3.UP,-PI/4),Vector3(-637,0,349.2))
 var crew: Array=[{"type":"human","id":"1"}]
 for n in 5:crew.append({"type":"bot","difficulty":"normal"})
 check(party.start_round("baseball","unity",{"format":"practice","participants":crew}),"one local player and five actual CPU batters start the moving rally")
 freeze();party.state.phase="playing";party._prepare();freeze()
 var game: RefCounted=party._game_module().baseball()
 var origins: Dictionary={};var travel: Dictionary={};var last: Dictionary={}
 for id: String in party._bots.actors:origins[id]=party._bots.actors[id].position;travel[id]=0.0;last[id]=origins[id]
 var bounds: Array=[AABB(game.anchor(0),Vector3.ZERO),AABB(game.anchor(1),Vector3.ZERO)]
 var samples: Array=[0,0];var follow_hits:=0;var all_finite:=true;var worst_step:=0.0;var previous: Array=[game.anchor(0),game.anchor(1)]
 var hit_seq:=0;var heat:=1;var prior_phase:="rally"
 Engine.time_scale=4.0;Engine.physics_ticks_per_second=240;Engine.max_physics_steps_per_frame=24
 var dt:=1.0/60
 for frame in 5700:
  for bot in party._bots.actors.values():bot._physics_process(dt)
  party._physics_process(dt)
  for id: String in party._bots.actors:
   var at: Vector3=party._bots.actors[id].position
   travel[id]+=at.distance_to(last[id]);last[id]=at
   all_finite=all_finite and at.is_finite()
  for team in 2:
   var body: RigidBody3D=party.toybox().body(game.bag_id(team))
   all_finite=all_finite and body.position.is_finite() and body.linear_velocity.is_finite()
   if party.state.longball.phase=="rally":
    bounds[team]=bounds[team].expand(body.position);samples[team]+=1
    if heat==party.state.longball.heat and prior_phase=="rally":worst_step=maxf(worst_step,body.position.distance_to(previous[team]))
   previous[team]=body.position
  if party.state.longball.hit_seq>hit_seq and party.state.longball.phase=="rally":
   for team in 2:
    var target: Dictionary=game._team_row(team)
    if absf(float(target.last_hit_at)-float(party.state.elapsed))<.04:
     var bag: RigidBody3D=party.toybox().body(game.bag_id(team))
     if Vector2(bag.position.x-game.anchor(team).x,bag.position.z-game.anchor(team).z).length()>2.0:follow_hits+=1
  hit_seq=party.state.longball.hit_seq;heat=party.state.longball.heat;prior_phase=party.state.longball.phase
  if game.finished() or party.state.phase=="results":break
  await physics_frame
 freeze();Engine.time_scale=1.0;Engine.physics_ticks_per_second=60
 print("RALLY88_SIM elapsed=",party.state.elapsed," hits=",hit_seq," following_hits=",follow_hits," launches=",party.state.longball.launch_seq," landings=",party.state.longball.land_seq," totals=",party.state.longball.totals," travel=",travel," sweep=",bounds," max_step=",worst_step)
 check(game.finished() and party.state.longball.heat==3,"ordinary motion completes all three heats")
 check(samples.min()>900 and bounds.all(func(box):return maxf(box.size.x,box.size.z)>4.0),"both physical bags travel several metres during their rally")
 check(worst_step<.7 and all_finite,"spring movement and contact impulses remain continuous and finite")
 check(follow_hits>=6 and travel.values().all(func(distance):return distance>35),"CPU batters move to make real contact away from the starting bag position")
 check(party.state.longball.launch_seq==6 and party.state.longball.land_seq==6,"both teams physically launch and land once per heat")
 check(game._team_row(0).history.size()==3 and game._team_row(1).history.size()==3 and game.team_score(0)>35 and game.team_score(1)>35,"team totals retain three measured physical flights")
 check(party._bots.actors.keys().size()==5 and party._bots.actors.keys().all(func(id):return party.state.roster[str(id)].bat_hits>2),"all five CPU teammates earn real wrist contacts")
 check(party.state.toybox.props.size()==2,"one shared target per team remains the whole match")
 await clear()
 print("RALLY88_RESULT checks=",checks," failures=",failures);quit(1 if failures else 0)
