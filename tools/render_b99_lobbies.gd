extends SceneTree
# Software-rendered UI evidence with isolated userdata; no hardware FPS claim.
var output:="/tmp/srs-b99-lobbies"
var host: Node
func _initialize():call_deferred("run")
func frames(count: int):
 for n in count:await process_frame
func capture(label: String):
 await frames(12);await RenderingServer.frame_post_draw
 root.get_texture().get_image().save_png(output.path_join(label+".png"))
 print("CAPTURE99 ",label)
func run():
 if not OS.get_environment("XDG_DATA_HOME").begins_with("/tmp/"):quit(2);return
 for argument in OS.get_cmdline_user_args():
  if argument.begins_with("--out="):output=argument.trim_prefix("--out=")
 DirAccess.make_dir_recursive_absolute(output)
 root.content_scale_mode=Window.CONTENT_SCALE_MODE_DISABLED;root.size=Vector2i(1280,800)
 host=load("res://main.tscn").instantiate();root.add_child(host);current_scene=host
 await frames(4);host.begin_party();await frames(8)
 var party: Node=host.competitive_party();var cards: RefCounted=party.panel.get_meta("participant_cards")
 var coop: Node=host.local_coop();coop._claim_host(3)
 for device in [20,21]:coop.join(device,0)
 cards.refresh();await frames(90)
 var hands: Control=cards.seat_controls.hands
 for device in [3,20,21]:hands.ensure_hand(device)
 for pair in [[3,0],[20,1],[21,2]]:hands.point_to(pair[0],cards.buttons[pair[1]])
 await capture("party-three-hands")
 var formats: Node=party.panel.find_child("FormatCards",true,false)
 formats.cards[1].pressed.emit();await frames(50)
 await capture("cup-three-hands")
 for device in range(22,31):coop.join(device,0)
 cards.refresh();await frames(90)
 await capture("cup-twelve-hands")
 party._close_menu();host.party_session=false;await frames(4)
 host.menus.show_title();await frames(4);host.menus.show_play_here();await frames(40)
 await capture("coop-mini-twelve")
 for path in host.BOOT_SCRIPTS:
  while ResourceLoader.load_threaded_get_status(path)==ResourceLoader.THREAD_LOAD_IN_PROGRESS:await process_frame
 host.free();await frames(4);quit()
