extends SceneTree
# b93 Greenville Cup lobby captures: 1/3/6 seats at 1280×800 and 1920×1080,
# Practice course picker, six private editors and mixed ready states.
# Render fixture only; profiles/settings live in a /tmp XDG_DATA_HOME.
var output:="/tmp/srs-b93-cup-lobby"
var host: Node
var panel: Control
var cards: RefCounted
var report: Dictionary={"captures":[]}
func _initialize():call_deferred("run")
func frames(n: int):
 for i in n:await process_frame
func settle():
 var started:=Time.get_ticks_msec()
 while (cards.portraits.busy or not cards.portraits.queue.is_empty() or cards.vehicle_previews.busy or not cards.vehicle_previews.queue.is_empty()) and Time.get_ticks_msec()-started<20000:await process_frame
func capture(label: String):
 await settle();await frames(8);await RenderingServer.frame_post_draw
 root.get_texture().get_image().save_png(output.path_join(label+".png"))
 var scroll: ScrollContainer=panel.find_child("LobbyScroll",true,false)
 report.captures.append({"label":label,"size":str(root.size),"scrolls":scroll.get_v_scroll_bar().visible if scroll else false})
func resize(size: Vector2i):
 root.size=size;await frames(10)
func dress():
 var wheels: Array=["bike","ebike","cart","bmx","scooter","skates"]
 var costumes: Array=cards.GEAR.PARTY_ITEMS.filter(func(item):return item.slot=="costume")
 for i in 6:
  if cards.cards[i].get("type","") not in ["human","bot"]:continue
  cards.cards[i].vehicle=wheels[i]
  cards.cards[i].appearance=cards.PLAYER.normalize({"outfit":costumes[i].outfit,"gear":{"costume":costumes[i].id,"head":costumes[i].hat}})
  cards.cards[i].appearance_edited=true
 cards.refresh()
func both(label: String):
 await resize(Vector2i(1280,800));await capture(label+"-1280")
 await resize(Vector2i(1920,1080));await capture(label+"-1920")
 await resize(Vector2i(1280,800))
func run():
 if not OS.get_environment("XDG_DATA_HOME").begins_with("/tmp/"):quit(2);return
 if DisplayServer.get_name()=="headless":quit(77);return
 for argument in OS.get_cmdline_user_args():
  if argument.begins_with("--out="):output=argument.trim_prefix("--out=")
 DirAccess.make_dir_recursive_absolute(output)
 load("res://world/env.gd").save_quality("Ultra")
 root.content_scale_mode=Window.CONTENT_SCALE_MODE_DISABLED;root.size=Vector2i(1280,800)
 host=load("res://main.tscn").instantiate();root.add_child(host);current_scene=host
 await frames(3);host.begin_party()
 var party: Node=host.competitive_party();panel=party.panel
 cards=panel.get_meta("participant_cards")
 var formats: VBoxContainer=panel.find_child("FormatCards",true,false)
 formats.cards[1].pressed.emit();await frames(4);dress()
 await both("cup-1seat")
 var coop: Node=host.local_coop()
 for device in [21,22]:coop.join(device,0)
 cards.refresh();dress();await both("cup-3seats")
 for device in [23,24,25]:coop.join(device,0)
 cards.refresh();dress();await both("cup-6seats")
 var seats: Node=cards.seat_controls
 for seat in [0,2,3]:seats.begin_edit(seat);seats.finish_edit(seat,true)
 seats.begin_edit(1);seats.fields[1]=2;seats.refresh_card(1)
 await both("cup-mixed-ready")
 seats.finish_edit(1,false)
 for seat in 6:seats.begin_edit(seat)
 seats.fields[1]=2;seats.refresh_card(1);seats.name_carets[4]=1;seats.refresh_card(4)
 await capture("cup-six-editors-1280")
 for seat in 6:seats.finish_edit(seat,false)
 await frames(4)
 formats.cards[2].pressed.emit();await frames(4)
 var picker: OptionButton=panel.find_child("GameChoice",true,false)
 var race_index:=-1
 for i in picker.item_count:
  if picker.get_item_text(i)=="Greenville Cup":race_index=i
 picker.select(race_index);picker.item_selected.emit(race_index);await frames(4)
 var strip: Control=panel.find_child("RacingLobby",true,false)
 strip.choose("falls");await frames(4)
 await both("practice-course")
 formats.cards[0].pressed.emit();await frames(6)
 await capture("party-games-1280")
 formats.cards[1].pressed.emit();await frames(6)
 await resize(Vector2i(390,844));await capture("cup-phone-390x844")
 await resize(Vector2i(1280,800))
 cards.edit(0);await frames(30);await capture("rider-editor-1280");cards.close_editor();await frames(4)
 FileAccess.open(output.path_join("report.json"),FileAccess.WRITE).store_string(JSON.stringify(report,"  "))
 paused=false
 host.party_session=false
 host._party_lobby_frame()
 for path in host.BOOT_SCRIPTS:
  while ResourceLoader.load_threaded_get_status(path)==ResourceLoader.THREAD_LOAD_IN_PROGRESS:await process_frame
 host.free();await frames(3);quit()
