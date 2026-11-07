extends SceneTree
var failures:=0
func _initialize(): call_deferred("run")
func check(ok: bool,label: String):
 print("BATTING_ONLINE ","PASS " if ok else "FAIL ",label)
 if not ok: failures+=1
class RemotePresentation extends Node3D:
 var state: Dictionary={"elapsed":2.0,"phase":"playing","circuit_paused":false}
 func _authority() -> bool: return false
func run():
 for node in root.get_children(): node.set_process(false); node.set_physics_process(false)
 var fx=load("res://../tools/party_bots_fixture.gd")
 var world=fx.World.new(); world.name="Main"; root.add_child(world)
 for index in 2:
  var human=fx.Human.new(); human.name=str(index+1); world.players.add_child(human)
 var party=load("res://party/competition.gd").new(); party.main=world; world.party=party; world.add_child(party); party.set_physics_process(false)
 party.start_round("baseball","unity",{"participants":[{"type":"human","id":"1"},{"type":"human","id":"2"}]})
 party.state.phase="playing"; party._prepare()
 var module: RefCounted=party._game_module()
 var a: Node3D=world.players.get_node("1")
 party.state.elapsed=2.35; module.tick(.01,party._riders())
 a.set_meta("party_batting_at",2.1)
 party._action("1","use"); party._action("1","use")
 check(int(party.state.roster["1"].points)==3,"bounded delayed input preserves sweet spot and scores once")
 a.remove_meta("party_batting_at")
 party.state.elapsed=7.1; module.tick(.01,party._riders())
 a.set_meta("party_batting_at",2.1); party._action("1","use")
 check(int(party.state.roster["1"].points)==3,"old timestamp cannot replay previous home run")
 a.remove_meta("party_batting_at")
 var before: Vector3=module.zones["2"].position
 party.state.roster.erase("1")
 module.sync_visuals()
 var home: Vector3=module.plate(int(party.state.roster["2"].batting_seat))
 check(module.zones["2"].position.is_equal_approx(before) and module.bats["2"].position.distance_to(home)<2,"departure preserves surviving batter lane and ring alignment")
 var remote:=RemotePresentation.new(); root.add_child(remote)
 var drawing: RefCounted=load("res://party/arcade_games.gd").new(remote)
 var start: float=drawing.visual_time()
 var received:=Time.get_ticks_msec()
 while Time.get_ticks_msec()-received<120: await process_frame
 var predicted: float=drawing.visual_time()
 check(predicted>start+.06 and predicted<start+.31 and float(remote.state.elapsed)==2.0,"remote visuals progress smoothly between snapshots without changing score clock")
 remote.state.circuit_paused=true
 check(is_equal_approx(drawing.visual_time(),2.0),"host pause freezes batting presentation")
 remote.state.circuit_paused=false; remote.state.elapsed=2.2
 check(absf(drawing.visual_time()-2.2)<.03,"new snapshot rebases the short prediction")
 remote.free(); party.stop_round(); world.free(); await process_frame
 print("BATTING_ONLINE_RESULT failures=",failures)
 quit(failures)
