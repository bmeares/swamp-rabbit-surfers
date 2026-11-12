extends SceneTree
# The shared Party fixture (World / Rider stubs + HumanParty) that ~10 checks and renderers extend, plus a short
# self-test of the seven-kind circuit. b93: the old thirteen-game rotation assertions (bumper, ring race, jetpack,
# Quick Party of six) moved to tools/archive/check_party_legacy_circuit.gd; stub riders cannot play today's games,
# so real rounds are asserted by the per-game checks (check_b93_round_flow, check_greenville_cup, ...).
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
 var kinds: Array=["soccer","shootout","platform_climb","baseball","duck_derby","manhunt","greenville_race"]
 ok(PARTY.CIRCUIT==kinds and PARTY.PLAYLIST.KINDS==kinds,"the circuit is exactly the seven reachable kinds")
 var registry: Script=load("res://party/game_kinds.gd")
 for kind in kinds:
  var path: String=registry.module_path(kind)
  ok(path!="" and ResourceLoader.exists(path) and str(registry.title(kind))!="","%s has a registered module and lobby title" % kind)
 for retired in ["race","ctf","crown_chase","bulldog","hot_potato","delivery_disaster","cart_race","trail_sprint","market_relay","jetpack_race","jetpack_battle","balloon_pop","cornhole","rabbit_rally","bumper","invalid",""]:
  ok(registry.module_path(retired)=="" and not party.start_round(retired) and party.state.is_empty(),"retired/unknown round is rejected: "+retired)
 ok(a.position==Vector3(5,0,5) and a.air_hops_max==12 and a.mode=="walk" and a.party_stats.is_empty() and b.party_stats.is_empty(),"a rejected round leaves exploration position, mode and progression alone")
 ok(PARTY.normalized_config({"vehicle":"bmx","twist":"bad","circuit_rounds":999}).vehicle=="bmx" and PARTY.normalized_config({"duration":999}).duration==120 and PARTY.normalized_config({"circuit_rounds":999}).circuit_rounds==0,"unsafe vehicle/time/cup settings normalize")
 ok(PARTY.PLAYLIST.party_games(0).map(func(stage): return stage.kind)==kinds.slice(0,5) and PARTY.normalized_config({"format":"cup"}).playlist.size()==5,"Party Games is the five team events in authored order")
 ok(party.loadouts.get("2",{}).get("vehicle","")=="skates" and party.loadouts.get("2",{}).get("build","")=="nimble","the fixture's chosen loadout is stored per rider")
 w.free(); await process_frame
 print("PARTY CHECK ","PASS" if fails==0 else "FAIL"); quit(0 if fails==0 else 1)
