extends SceneTree
# ARCHIVED b93: starts the unreachable ctf kind; see check_b88_soccer_surface, check_b81_soccer_cpu
# Actual map terrain/flag meshes/competition dispatch; deterministic rider paths.
var failures:=0
func _initialize(): call_deferred("run")
func check(ok: bool,label: String):
 print("B61_TEAM_WORLD ","PASS " if ok else "FAIL ",label)
 if not ok: failures+=1
func run():
 load("res://world/env.gd").save_quality("Basic")
 var host=load("res://main.tscn").instantiate(); root.add_child(host); host._offline()
 if host.menus.title_ui: host.menus.hide_title()
 host.set_free_play(true)
 var party: Node=host.competitive_party()
 check(host.world_ready,"actual map loads")
 check(party.start_round("ctf","falls",{"participants":[{"type":"human","id":"1"},{"type":"bot"}],"score_target":9,"course_vote":false}),"actual CTF dispatch")
 party.set_physics_process(false); party.state.phase="playing"
 var module=party._game_module(); var game: Dictionary=party.state.team_game
 var a: Node=party._riders()["1"]; var b: Node=party._bots.actors.values()[0]
 a.set_physics_process(false); b.set_physics_process(false)
 for index in 12:
  host.get_node("World").stream([module.CENTER],2.0)
  await physics_frame
 check(module.flags.size()==2 and module.flags[1].is_inside_tree(),"real opposing flag mesh exists")
 a.global_position=module._base(1); b.global_position=module._base(0)
 module.tick(.1,party._riders())
 check(game.flags[1].carrier=="1" and game.flags[0].carrier==b.name,"both flags stolen in real world")
 a.global_position=party._ground(module.CENTER+Vector2(-21,12))
 b.global_position=party._ground(module.CENTER+Vector2(5,-10))
 module.tick(.1,party._riders())
 check(game.scores[0]==1 and game.flags[0].home and game.flags[1].home,"terrain-height corner capture scores despite stolen own flag")
 game.reset=0; a.global_position=module._base(1); b.global_position=module._base(0)+Vector3(0,0,-8)
 module.tick(.1,party._riders())
 a.global_position=party._ground(module.CENTER+Vector2(-16,12)); module.tick(.1,party._riders())
 check(game.scores[0]==1,"outside home strip stays unscored")
 a.global_position=party._ground(module.CENTER+Vector2(-30,12)); module.tick(.1,party._riders())
 check(game.scores[0]==2,"fast swept crossing scores before boundary recovery")
 game.reset=0; a.global_position=module._base(1); module.tick(.1,party._riders())
 a.global_position=party._ground(module.CENTER+Vector2(-21,0))+Vector3.UP*8
 module.tick(.1,party._riders())
 check(game.scores[0]==2,"high flight cannot deliver to lawn")
 game.flags[1]=module._flag(1); a.global_position=module._base(1); module.tick(.1,party._riders())
 party.state.roster["1"].ready=0; module.action("1","rescue"); module.tick(.1,party._riders())
 check(game.scores[0]==2 and game.flags[1].carrier=="","rescue drops flag before teleport; no free score")
 party.stop_round()
 check(party.start_round("soccer","falls",{"participants":[{"type":"human","id":"1"},{"type":"bot"}],"course_vote":false}),"actual soccer dispatch")
 party.set_physics_process(false); party.state.phase="playing"
 module=party._game_module(); game=party.state.team_game
 a.global_position=party._ground(module.CENTER+Vector2(-2.8,0)); a.rotation.y=PI/2
 party.state.roster["1"].ready=0; module.action("1","use")
 check(float(game.ball_velocity[0])>18,"3m reachable kick aims at opposing goal while rider faces backwards")
 var kicked: Array=game.ball_velocity.duplicate()
 module._ball_tick(.01,{"1":a})
 check(float(game.ball_velocity[0])>18,"contact does not overwrite fresh assisted shot")
 var ground: Vector3=party._ground(module.CENTER+Vector2(22,4.7))
 game.ball=[ground.x,ground.y-.75,ground.z]; game.ball_velocity=[20.0,0.0]
 module._ball_tick(.2,{})
 check(game.scores[0]==1,"wider real goal admits shot at 4.7m from center")
 party.stop_round(); host.queue_free(); await process_frame
 print("B61_TEAM_WORLD failures=",failures); quit(1 if failures else 0)
