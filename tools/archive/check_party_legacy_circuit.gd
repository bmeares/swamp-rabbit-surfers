extends SceneTree
# ARCHIVED b93: the pre-2.56 thirteen-game rotation assertions split out of check_party.gd (bumper, ring race, jetpack, six-stage Quick Party; all unreachable); check_party.gd keeps the fixture plus a seven-kind self-test, real rounds: check_b93_round_flow, check_greenville_cup
# b93 note: kept as the shared Party fixture (World/Rider/HumanParty) for ~10 checks; its own run() still asserts the
# legacy thirteen-game circuit (bumper, race, retired shootout) and is stale beyond that.
# b93: competition.gd names autoloads (PerfTelemetry since 2.56), so it cannot be compiled while this -s script
# parses; both the script and the staged-human subclass resolve at runtime instead.
var PARTY: GDScript:
 get: return load("res://party/competition.gd")
var HumanParty: GDScript:
 get: return load("res://../tools/party_check_human.gd")
var fails := 0
class Rider extends CharacterBody3D:
 var coop_index := 0
 var mode := "walk"
 var allowed := ["walk"]
 var air_hops_max := 12
 var speed_mult := 1.8
 var gear_speed := 1.7
 var gear_jump := 1.5
 var party_stats := {}
 var party_locked := false
 var speed := 0.0
 var knock_t := 0.0
 var free_play := false
 var fuel := 1.0
 var cam: Camera3D
 var _cam_fresh := false
 var _knock_vel := Vector2.ZERO
 func knock(push: Vector2): knock_t=2; _knock_vel=push
class World extends Node3D:
 var players := Node3D.new()
 func _ready(): add_child(players)
 func local_riders() -> Array: return players.get_children()
 func me() -> Node: return players.get_node_or_null("1")
 func ground(v: Vector2) -> Vector3: return Vector3(v.x,0,v.y)
func ok(c: bool, label: String):
 print(("PASS " if c else "FAIL ")+label)
 if not c: fails+=1
func _initialize(): call_deferred("run")
func run():
 for child in root.get_children(): child.process_mode=Node.PROCESS_MODE_DISABLED
 var w:=World.new(); w.name="PartyFixture"; root.add_child(w)
 var a:=Rider.new(); a.name="1"; var b:=Rider.new(); b.name="2"; w.players.add_child(a); w.players.add_child(b)
 a.position=Vector3(5,0,5); b.position=Vector3(8,0,5)
 var party: Node=HumanParty.new(); party.main=w; w.add_child(party); party.set_physics_process(false)
 party.choose_loadout(b,{"build":"nimble","vehicle":"skates"})
 for retired in ["race","shootout","ctf","jetpack_battle","bulldog","cornhole","balloon_pop","invalid"]: ok(not party.start_round(retired),"retired/unknown round is rejected: "+retired)
 ok(party.start_round("bumper"),"bumper starts with chosen wheels")
 ok(b.mode=="skates" and b.air_hops_max==3 and a.air_hops_max==2,"individual balanced builds replace exploration progression")
 ok(party.drive_config(a,load("res://player/player.gd").MODES.bike).speed==14,"balanced build preserves chosen wheel speed")
 party.state.phase="playing"
 var origin: Vector3=party.bumper_origin(); a.position=origin+Vector3(6,0,6); b.position=a.position+Vector3.RIGHT
 for row in party.state.roster.values(): row.shield=0
 party._bumper_tick(party._riders())
 ok(a.knock_t>0 and b.knock_t>0 and a._knock_vel.length()>=15,"bumper applies bilateral physical recoil")
 b.position=origin-Vector3.UP*5; party._physics_process(.1)
 ok(party.state.phase=="results" and party.scores.size()==2,"fall ends round and awards both match scores")
 ok(party.rematch() and party.state.phase=="countdown","rematch starts fresh countdown")
 party.stop_round()
 ok(a.position==Vector3(5,0,5) and a.air_hops_max==12 and a.mode=="walk" and a.party_stats.is_empty(),"exit restores exploration position, mode and progression")
 a.knock_t=0; b.knock_t=0
 ok(party.start_round("platform_climb"),"Bounce Brawl starts")
 party.state.phase="playing"; party._prepare()
 var bounce: RefCounted=party._game_module(); var center:=Vector3(bounce.center().x,bounce.floor_y+4,bounce.center().y)
 a.position=center; a.rotation=Vector3.ZERO; b.position=center+Vector3(0,0,-2)
 for row in party.state.roster.values(): row.shield=0; row.ready=0
 party._action("1","use"); party._projectile_tick(.1,party._riders())
 ok(party.state.roster["1"].points==1 and b.knock_t>0,"airborne foam tags and physically tumbles rival")
 party._action("1","use"); ok(party.projectiles.is_empty(),"shot recovery prevents repeated same-frame fire")
 var wall:=StaticBody3D.new(); var col:=CollisionShape3D.new(); col.shape=BoxShape3D.new(); col.shape.size=Vector3(5,4,.2); wall.position=center+Vector3(0,1,-1); wall.add_child(col); w.add_child(wall)
 await physics_frame; await physics_frame
 party.state.roster["1"].ready=0; party.state.roster["2"].shield=0; party._action("1","use"); party._projectile_tick(.1,party._riders())
 ok(party.state.roster["1"].points==1,"solid wall blocks foam tags")
 wall.queue_free()
 var feel=load("res://player/feel_prefs.gd"); feel.set_first_person(true); a.cam=Camera3D.new(); a.add_child(a.cam); a.cam.rotation.x=.35
 party.state.roster["1"].ready=0; party.rider_action(a,"use")
 ok(party.projectiles.size()==1 and absf(party.projectiles[0].vel.y)>1,"first-person foam action follows camera pitch")
 party.projectiles.clear(); feel.set_first_person(false); party._action("missing","use"); party._respawn("2")
 ok(party.state.roster["2"].shield==3,"rescue grants spawn protection")
 party.projectiles.append({"owner":"departed","at":Vector3.ZERO,"vel":Vector3.FORWARD,"life":2.0,"weapon":"foam"}); party._projectile_tick(.1,party._riders())
 ok(party.projectiles.is_empty(),"orphaned shot is discarded without scoring")
 party.stop_round(); a.knock_t=0; b.knock_t=0
 # Current games rotate through their normal stage handoff, preserving exploration.
 ok(party.start_round(PARTY.CIRCUIT[0],"unity",{"practice":false}),"continuous current-game rotation starts")
 for kind in PARTY.CIRCUIT:
  ok(party.state.kind==kind,"rotation includes "+kind)
  party.state.phase="playing"; party._finish()
  ok(party.state.next_in==4 and not paused,"short results do not pause the game")
  party.open_menu(); party._physics_process(8); ok(party.state.next_in==4,"menu pause holds results clock"); party._close_menu()
  party._physics_process(4.1)
 ok(party.state.kind==PARTY.CIRCUIT[0] and party.state.remaining==45,"rotation returns to opening game with short default timer")
 ok(party.exploration_position(a)==Vector3(5,0,5),"rotation preserves initial exploration snapshot")
 party.state.phase="playing"; party.state.remaining=.01; party._physics_process(.1)
 ok(party.state.phase=="results","timer fallback completes round")
 party.stop_round()
 for kind in ["bumper","platform_climb","baseball"]:
  party.start_round(kind); party.state.phase="playing"
  if kind=="bumper":
   for row in party.state.roster.values(): row.eliminated=true; row.finish=1.0
  var before: Dictionary=party.scores.duplicate(); party._finish()
  ok(party._place(0)==1 and party._place(1)==1 and party.scores["1"]-before["1"]==party.scores["2"]-before["2"],kind+" shared placement awards equal match points")
  party.stop_round()
 party.start_round("bumper"); party.state.phase="playing"; party._disconnected(2); await process_frame
 ok(party.state.phase=="results" and party.state.ranking==["1"],"disconnect promptly awards last bumper rider")
 party.stop_round(); party.start_round("platform_climb"); party.state.phase="playing"; party.projectiles.append({"owner":"2"}); party._disconnected(2); await process_frame
 ok(party.projectiles.is_empty(),"departing player shots are removed")
 party.stop_round()
 var local:=Rider.new(); local.name="LocalRider"; local.coop_index=2; w.players.add_child(local); party.start_round("bumper")
 ok(party.state.roster.size()==3 and party.state.roster.has("local2"),"local rider keeps consistent roster identity")
 party.state.phase="playing"; party.state.roster["2"].eliminated=true; local.queue_free(); await process_frame; party._physics_process(.1)
 ok(party.state.phase=="results" and party.state.roster.size()==2 and party.state.ranking[0]=="1","local controller departure removes ghost participant")
 party.stop_round()
 ok(PARTY.normalized_config({"vehicle":"bmx","twist":"bad","circuit_rounds":999}).vehicle=="bmx" and PARTY.normalized_config({"duration":999}).duration==120 and PARTY.normalized_config({"circuit_rounds":999}).circuit_rounds==0,"unsafe vehicle/time/cup settings normalize")
 var quick: Array=PARTY.PLAYLIST.quick_mix(); party.start_round("crown_chase","unity",{"playlist":quick,"practice":false,"twist":"extra_hop"})
 ok(party.scores.is_empty() and party.state.config.circuit_rounds==6,"Quick Party resets cumulative standings and schedules six rounds")
 for stage in range(1,7):
  ok(party.state.stage_number==stage and party.state.kind==quick[stage-1].kind,"Quick Party stage %d follows authored order" % stage)
  party.state.phase="playing"
  var winner: String="2" if stage in [2,5] else "1"; var loser: String="1" if winner=="2" else "2"
  if party.state.kind=="crown_chase": party.state.roster[winner].hold_time=10
  elif party.state.kind=="cart_race": party.state.roster[winner].ring=5
  elif party.state.kind=="bumper": party.state.roster[loser].eliminated=true; party.state.roster[loser].finish=1
  else: party.state.roster[winner].points=10
  party._finish()
  if stage<6: party._physics_process(4.1)
 ok(party.state.cup_complete and party.scores["1"]==10 and party.scores["2"]==8 and party._result_ranking()[0]=="1","six-round cup ranks cumulative winner rather than last round winner")
 var cup_round: int=party.state.round; party._physics_process(30)
 ok(party.state.round==cup_round and not party.advance_stage(),"final podium waits for host choice")
 ok(party.rematch() and party.state.stage_number==1 and party.scores.is_empty() and party.state.kind=="crown_chase","restart resets authored cup opening and standings")
 for stage in range(1,7):
  party.state.phase="playing"
  if party.state.kind=="cart_race": b.global_position=a.global_position
  party._finish()
  if stage<6: party._physics_process(4.1)
 ok(party.result_headline()=="Cup tie · 2 champions" and party._result_place(1)==1,"cumulative tie shares final podium")
 party._remove_rider("2"); party._hud_text(); ok(party._result_ranking()==["1"],"final podium remains valid when player leaves")
 party.stop_round(); ok(a.air_hops_max==12 and b.air_hops_max==12,"cup exit restores exploration hop allowances")
 var extras: Array=[]
 for id in range(3,8):
  var r:=Rider.new(); r.name=str(id); w.players.add_child(r); extras.append(r)
 party.start_round("bumper")
 ok(party.state.roster.size()==6 and party.state.spectators==["7"] and extras[4].party_stats.is_empty(),"six players compete while seventh watches")
 extras[0].queue_free(); await process_frame; party._finish(); party._physics_process(4.1)
 ok(party.state.roster.size()==6 and party.state.roster.has("7"),"spectator fills empty seat next round")
 party.stop_round()
 for r in extras:
  if is_instance_valid(r): r.queue_free()
 await process_frame
 var replaced:=Rider.new(); replaced.name="3"; replaced.position=Vector3(20,0,20); w.players.add_child(replaced); party.start_round("bumper"); replaced.queue_free(); await process_frame
 var replacement:=Rider.new(); replacement.name="3"; replacement.position=Vector3(30,0,30); w.players.add_child(replacement); party._prepare()
 ok(party.exploration_position(replacement)==Vector3(30,0,30),"same-id replacement captures its own exploration snapshot")
 party.stop_round(); ok(replacement.position==Vector3(30,0,30),"same-id replacement restores fresh position"); replacement.queue_free(); await process_frame
 party.open_menu(); ok(paused,"Party menu pauses play"); party.open_menu(); await process_frame
 ok(party.get_children().filter(func(n): return n is CanvasLayer).size()==2,"reopening replaces menu layer")
 party._close_menu(); await process_frame; ok(not paused and party.get_children().filter(func(n): return n is CanvasLayer).size()==1,"closing menu removes overlay and restores pause state")
 w.free(); await process_frame
 print("PARTY CHECK ","PASS" if fails==0 else "FAIL"); quit(0 if fails==0 else 1)
