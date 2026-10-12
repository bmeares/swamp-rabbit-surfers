extends "res://../tools/render_party_ui.gd"
func capture_run():
 out="/tmp/srs-b61-staging"
 DirAccess.make_dir_recursive_absolute(out)
 for child in root.get_children(): child.process_mode=Node.PROCESS_MODE_DISABLED
 root.content_scale_mode=Window.CONTENT_SCALE_MODE_DISABLED
 DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
 DisplayServer.window_set_size(Vector2i(1280,800)); root.size=Vector2i(1280,800)
 var host:=Fixture.new(); root.add_child(host)
 host.menus=load("res://ui/menus.gd").new()
 var rider:=Rider.new(); rider.name="1"; host.players.add_child(rider)
 var party:=PARTY.new(); party.main=host; host.add_child(party); party.set_physics_process(false)
 load("res://ui/input_prompts.gd").last_device="pad"
 party.open_menu(); await settle()
 var picker: OptionButton=party.panel.find_child("GameChoice",true,false)
 for kind in party.FAIRGROUND:
  var index: int=party.CIRCUIT.find(kind)
  picker.selected=index; picker.item_selected.emit(index); await settle()
  var preview: TextureRect=party.panel.find_child("GameplayPreview",true,false)
  ok(preview.texture!=null,kind+" actual gameplay preview loads")
  await capture(kind+"-menu")
 party._close_menu(); host.menus.free(); host.queue_free(); await settle()
 print("B61_STAGING failures=",fails); quit(1 if fails else 0)
