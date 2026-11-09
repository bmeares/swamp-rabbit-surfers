extends SceneTree
# Actual lobby, cached animated portraits and controller-owned customization.
# This is a render fixture only; no real profiles/settings are read or changed.
var output:="/tmp/srs-b91-lobby"
var host: Node
func _initialize():call_deferred("run")
func frames(n: int):
 for i in n:await process_frame
func capture(name: String):
 await frames(8);await RenderingServer.frame_post_draw
 root.get_texture().get_image().save_png(output.path_join(name+".png"))
func run():
 var profile:=OS.get_environment("XDG_DATA_HOME")
 if not profile.begins_with("/tmp/"):quit(2);return
 if DisplayServer.get_name()=="headless":quit(77);return
 for argument in OS.get_cmdline_user_args():
  if argument.begins_with("--out="):output=argument.trim_prefix("--out=")
 DirAccess.make_dir_recursive_absolute(output)
 load("res://world/env.gd").save_quality("Ultra")
 root.content_scale_mode=Window.CONTENT_SCALE_MODE_DISABLED;root.size=Vector2i(1280,800)
 host=load("res://main.tscn").instantiate();root.add_child(host);current_scene=host
 await frames(3);host.begin_party()
 var party: Node=host.competitive_party();var panel: Control=party.panel
 var cards=panel.get_meta("participant_cards")
 var coop: Node=host.local_coop()
 for device in [21,22,23,24,25]:coop.join(device,0)
 cards.refresh()
 var wheels: Array=["bike","ebike","cart","bmx","scooter","skates"]
 for i in 6:
  cards.cards[i].vehicle=wheels[i]
  var costume: Dictionary=cards.GEAR.PARTY_ITEMS.filter(func(item):return item.slot=="costume")[i]
  cards.cards[i].appearance=cards.PLAYER.normalize({"outfit":costume.outfit,"gear":{"costume":costume.id,"head":costume.hat}})
  cards.cards[i].appearance_edited=true
 cards.refresh()
 var started:=Time.get_ticks_msec()
 while (cards.portraits.busy or not cards.portraits.queue.is_empty()) and Time.get_ticks_msec()-started<15000:await process_frame
 await capture("party-games-1280")
 var formats: VBoxContainer=panel.find_child("FormatCards",true,false)
 formats.cards[1].pressed.emit();await frames(4)
 var model_started:=Time.get_ticks_msec()
 while (cards.vehicle_previews.busy or not cards.vehicle_previews.queue.is_empty()) and Time.get_ticks_msec()-model_started<20000:await process_frame
 await capture("cup-1280")
 for seat in [0,1,2,3,4,5]:cards.seat_controls.begin_edit(seat)
 cards.seat_controls.fields[1]=2;cards.seat_controls.refresh_card(1)
 await capture("cup-six-editors-1280")
 for seat in [0,1,2,3,4,5]:cards.seat_controls.finish_edit(seat,false)
 cards.edit(0);await frames(30)
 started=Time.get_ticks_msec()
 while (cards.portraits.busy or not cards.portraits.queue.is_empty()) and Time.get_ticks_msec()-started<10000:await process_frame
 await capture("rider-editor-1280")
 cards.close_editor();await frames(4)
 root.size=Vector2i(1920,1080);await frames(10)
 await capture("cup-1920")
 var controls: Array=[]
 for control in panel.find_children("*","Control",true,false):
  if control.is_visible_in_tree() and control is Button:controls.append({"name":str(control.name),"text":control.text,"rect":[control.global_position.x,control.global_position.y,control.size.x,control.size.y]})
 FileAccess.open(output.path_join("report.json"),FileAccess.WRITE).store_string(JSON.stringify({"portraits_rendered":cards.portraits.rendered,"cached_outfits":cards.portraits.cache.size(),"controls":controls},"  "))
 paused=false
 host.party_session=false
 host._party_lobby_frame()
 for path in host.BOOT_SCRIPTS:
  while ResourceLoader.load_threaded_get_status(path)==ResourceLoader.THREAD_LOAD_IN_PROGRESS:await process_frame
 host.free();await frames(3);quit()
