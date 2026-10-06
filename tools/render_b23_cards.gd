extends SceneTree
var failures:=0
func check(ok:bool,label:String):
 print("B23_LAYOUT ","PASS " if ok else "FAIL ",label)
 if not ok:failures+=1
func _initialize():call_deferred("run")
func run():
 load("res://world/env.gd").save_quality("Basic")
 var host=load("res://main.tscn").instantiate();root.add_child(host);await process_frame
 host._offline();await process_frame;host.menus.hide_title();host.save.free_play=true;host.save.quests={};host.econ[1]=host.save
 host.me().set_physics_process(false);host.content.set_physics_process(false)
 root.disable_3d=true
 var cards=host.get_node("InfoCards");cards.set_process(false);cards.state().hidden=false
 for shape in [Vector2i(720,1280),Vector2i(1280,720),Vector2i(1280,800)]:
  DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED);DisplayServer.window_set_size(shape);root.size=shape
  cards.remember("layout","Welcome to the neighborhood","Follow the Reedy River through Greenville’s parks, discover local stories, and meet the neighbors who bring these places to life.","",false);cards.layout();cards._process(.1)
  for i in 5:await process_frame
  check(root.get_visible_rect().encloses(cards.panel.get_global_rect()),"information card fits "+str(shape))
  await RenderingServer.frame_post_draw;root.get_texture().get_image().save_png("res://../build/b23-qa/info-%dx%d.png"%[shape.x,shape.y])
  cards.dismiss();host.save.free_play=false;var guide=host.lifestyle.guide;guide.summary="";guide.timer=0;guide._process(.3)
  for i in 5:await process_frame
  check(root.get_visible_rect().encloses(guide.panel.get_global_rect()),"mission card fits "+str(shape))
  await RenderingServer.frame_post_draw;root.get_texture().get_image().save_png("res://../build/b23-qa/guide-%dx%d.png"%[shape.x,shape.y])
  host.save.free_play=true
 DisplayServer.window_set_size(Vector2i(720,1280));root.size=Vector2i(720,1280)
 host.save.free_play=false;host.save["story_completed"]=["q_mike_pizza"];host.save.done=["q_mike_pizza"]
 host.world_missions.open_board()
 for i in 5:await process_frame
 await RenderingServer.frame_post_draw;root.get_texture().get_image().save_png("res://../build/b23-qa/world-board-portrait.png")
 for spec in [["q_world_unity_welcome",0,"plan"],["q_world_west_end_print",2,"stencil"],["q_world_furman_echoes",1,"echo"]]:
  host.save.quests[spec[0]]={"step":spec[1],"n":0}
  host.world_missions._open_activity(spec[0],spec[1])
  for i in 5:await process_frame
  await RenderingServer.frame_post_draw;root.get_texture().get_image().save_png("res://../build/b23-qa/activity-"+spec[2]+"-portrait.png")
 host.lifestyle.close_panel()
 host.queue_free();await process_frame;quit(1 if failures else 0)
