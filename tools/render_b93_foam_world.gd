extends "res://../tools/render_b88_competition.gd"
# Foam Tag in the actual Unity Park city world: Shared arena camera with riders
# on, under and between the decks; third-person views on the ground, a stair,
# a deck and under a deck. Output: SRS_RACING_SHOTS or build/b93/foam/world.
func pose(actor: Node3D,local: Vector3,yaw: float):
 var game: RefCounted=party._game_module()
 actor.global_position=game.arena.world(local)+Vector3.UP*.05;actor.rotation.y=yaw;actor.velocity=Vector3.ZERO
func settle():
 active()
 for i in 20:await physics_frame
 stop_motion()
func run():
 if DisplayServer.get_name()=="headless":quit(64);return
 shots=OS.get_environment("SRS_RACING_SHOTS")
 if shots=="":shots=ProjectSettings.globalize_path("res://../build/b93/foam/world")
 DirAccess.make_dir_recursive_absolute(shots)
 load("res://ui/display_prefs.gd").write("fullscreen",false);load("res://world/env.gd").save_quality("High")
 load("res://player/feel_prefs.gd").set_first_person(false);load("res://ui/input_prompts.gd").last_device="pad"
 host=load("res://main.tscn").instantiate();root.add_child(host);current_scene=host;await frames();host.begin_party()
 check(await host.launch_party("soccer","unity",{"format":"practice","participants":[{"type":"human","id":"1"},{"type":"bot"}]}),"native fast Party boot")
 if host.menus.title_ui:host.menus.hide_title()
 if host.cutscenes:host.cutscenes.set_process(false)
 root.content_scale_mode=Window.CONTENT_SCALE_MODE_DISABLED;root.size=Vector2i(1280,800);DisplayServer.window_set_size(root.size);root.disable_3d=false
 party=host.competitive_party()
 if not await venue("shootout","unity","shared",2):quit(1);return
 var game: RefCounted=party._game_module();var H: float=game.ARENA.DECK_H;var actors: Array=host.local_riders()
 print("FOAM_WORLD93 datum=",game.floor_y," low=",party.state.shootout.get("low")," spread=",game.floor_y-float(party.state.shootout.get("low",0)))
 party.state.phase="playing";party.state.elapsed=12
 for id: String in party.state.roster:party.state.roster[id].shield=0
 pose(actors[0],Vector3(-6,H,-10.3),PI*.1);pose(actors[1],Vector3(-4,0,-12),-PI*.5)
 var others: Array=party._bots.actors.values()
 var spots:=[[Vector3(0,H,3),PI],[Vector3(6,0,-2),PI*.5],[Vector3(12,0,6),PI*.5],[Vector3(8,H,12.5),PI*.6]]
 for i in mini(others.size(),spots.size()):pose(others[i],spots[i][0],spots[i][1])
 await settle();refresh_cameras();await frames(6)
 check(party._arena_camera.enabled(),"two local humans use the Shared arena camera")
 await capture("shared-deck-and-under-deck")
 print("FOAM_WORLD93 shared pitch=",party._arena_camera._pitch)
 var middle: Vector3=game.arena.world(Vector3.ZERO)
 await overview("overview-park",middle+Vector3(-40,38,46),middle+Vector3.UP*2)
 await overview("overview-gold-corner",middle+Vector3(44,22,-34),middle+Vector3.UP*2)
 party.set_camera_view("split");refresh_cameras();await frames(4)
 for view: Array in [["tp-ground",Vector3(-20,0,-6),-PI*.62],["tp-stair",Vector3(-14,1.3,-13.5),-PI*.5],["tp-deck",Vector3(-4,H,-10.2),PI*.92],["tp-under-deck",Vector3(-5,0,-12.4),PI*.6]]:
  pose(actors[0],view[1],view[2]);pose(actors[1],Vector3(-12,0,4),PI);await settle();refresh_cameras();await frames(4)
  await capture("split-"+view[0])
 FileAccess.open(shots.path_join("report.json"),FileAccess.WRITE).store_string(JSON.stringify(report,"  "))
 print("FOAM_WORLD93_RESULT failures=",failures);quit(1 if failures else 0)
