extends SceneTree
class Host extends Node:
 var menus:Node
 func me():return null
class Life extends Node:
 var main:Node
 var concert_time:=32.0
 var hits:Array=[]
 func end_story_concert():pass
 func close_panel():pass
func _initialize():call_deferred("run")
func run():
 var host:=Host.new();host.menus=load("res://ui/menus.gd").new()
 var life:=Life.new();life.main=host
 var pad=get_root().get_node("ControllerUI");pad.pad_active=true
 var ui=load("res://ui/concert_track.gd").new();ui.life=life;root.add_child(ui)
 var failed:=false
 for shape in [Vector2i(1280,800),Vector2i(720,1280)]:
  DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED);DisplayServer.window_set_size(shape);root.size=shape
  for i in 5:await process_frame
  ui.layout()
  for i in 5:await process_frame
  for b in ui.lane_buttons:
   var ok:bool=root.get_visible_rect().encloses(b.get_global_rect());failed=failed or not ok;print("B25_LAYOUT ","PASS " if ok else "FAIL ",b.text)
  await RenderingServer.frame_post_draw
  root.get_texture().get_image().save_png("res://../build/b25-qa/concert-%s-%dx%d.png"%[ui.device_style,shape.x,shape.y])
 ui.queue_free();host.menus.free();host.free();life.free();await process_frame;quit(1 if failed else 0)
