extends "res://../tools/render_b57_party_camera.gd"
# Run on the native review display. This renders actual Fluor Field and the
# actual wardrobe actors, not a proxy bat or editor-only pose.
func run():
 if DisplayServer.get_name()=="headless": quit(1); return
 shots=ProjectSettings.globalize_path("res://../build/b80-review/bats")
 for arg in OS.get_cmdline_user_args():
  if arg.begins_with("--shots="): shots=arg.trim_prefix("--shots=")
 DirAccess.make_dir_recursive_absolute(shots)
 load("res://ui/display_prefs.gd").write("fullscreen",false)
 load("res://world/env.gd").save_quality("High")
 host=load("res://main.tscn").instantiate(); root.add_child(host); current_scene=host
 await frames(); host._offline(); await frames()
 if host.menus.title_ui: host.menus.hide_title()
 if host.cutscenes: host.cutscenes.set_process(false)
 root.disable_3d=false; host.get_node("World").visible=true
 DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED); root.size=Vector2i(1280,800); DisplayServer.window_set_size(root.size)
 host.env.set_hour(14); host.env.frozen=true
 party=host.competitive_party(); start("baseball")
 var game: RefCounted=party._game_module().baseball(); var actor: Node3D=host.me()
 var world: Node=host.get_node("World")
 for i in 70:
  world.terrain.stream(Vector2(actor.position.x,actor.position.z)); world.stream([Vector2(actor.position.x,actor.position.z)],2)
  await frames(2)
 var camera:=Camera3D.new(); camera.fov=52; camera.far=3000; host.add_child(camera); camera.make_current()
 actor.rotation.y=atan2(-(-game.field.basis.z).x,-(-game.field.basis.z).z)
 actor.global_position=game.spawn("1",2)-Vector3.UP*1.2
 party.state.elapsed=10; party.state.roster["1"].swing_at=10; party._hud.hide()
 # Keep the other physical players and balls on the field for the establishing view.
 camera.position=actor.global_position+game.field.basis*Vector3(30,24,18); camera.look_at(actor.global_position-game.field.basis.z*23)
 await capture("fluor-field-physical-bat-chaos")
 var looks: Array=[]
 for gender in ["male","female"]:
  looks.append(actor.normalize({"build":gender}))
  for costume: Dictionary in load("res://player/gear_visuals.gd").PARTY_ITEMS:
   if costume.slot=="costume": looks.append(actor.normalize({"build":gender,"outfit":costume.outfit,"gear":{"costume":costume.id,"head":costume.hat}}))
 var evidence: Array=[]
 for look in looks:
  var old: Node=actor.get_node_or_null("PartyBatSwing")
  if old: old.finish()
  actor.appearance=look; actor._build_visual(); game.prepare_rider(actor)
  var pose: Node=actor.get_node("PartyBatSwing")
  camera.position=actor.global_position+game.field.basis*Vector3(3.6,2.8,-4.5); camera.look_at(actor.global_position+Vector3.UP*1.1)
  party.state.elapsed=10.20; party.state.roster["1"].swing_at=10; pose.sync(10.20); await frames(5)
  await capture(look.build+"-"+look.outfit+"-contact")
  var shaft: Array=pose.shaft(); var sk: Skeleton3D=pose.skeletons[0]
  var hand: Vector3=sk.to_global(sk.get_bone_global_pose(sk.find_bone("hand.L")).origin)
  check(hand.distance_to(pose.grips[0].global_position)<.03,"native bat stays wrist-attached: "+look.build+" "+look.outfit)
  evidence.append({"build":look.build,"outfit":look.outfit,"hand":hand,"grip":pose.grips[0].global_position,"shaft":shaft})
  if look.outfit=="casual":
   for phase in [.02,.36]:
    party.state.elapsed=10+phase; pose.sync(10+phase); await frames(4); await capture(look.build+"-swing-"+str(roundi(phase*100)))
 var file:=FileAccess.open(shots.path_join("native-rig-evidence.json"),FileAccess.WRITE); file.store_string(JSON.stringify(evidence,"  ")); file.close()
 print("B80_BATS_NATIVE_RESULT failures=",failures)
 party.stop_round(); host.queue_free(); await frames(3); quit(failures)
