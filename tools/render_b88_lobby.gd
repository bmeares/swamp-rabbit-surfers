extends SceneTree
# Actual lobby, cached animated portraits and controller-owned customization.
# This is a render fixture only; no real profiles/settings are read or changed.
var output:="/tmp/srs-b88-lobby"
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
 for i in range(1,6):cards.cards[i]=cards.random_cpu(i)
 cards.refresh()
 var started:=Time.get_ticks_msec()
 while (cards.portraits.busy or not cards.portraits.queue.is_empty()) and Time.get_ticks_msec()-started<15000:await process_frame
 await capture("party-games-1280")
 var formats: VBoxContainer=panel.find_child("FormatCards",true,false)
 formats.cards[1].pressed.emit();await frames(4)
 await capture("cup-1280")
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
 paused=false;host.free();await frames(3);quit()
