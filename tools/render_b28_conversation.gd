extends SceneTree
func _initialize():call_deferred("run")
func run():
 load("res://ui/hud.gd").theme_everything()
 var vp:=SubViewport.new();vp.render_target_update_mode=SubViewport.UPDATE_ALWAYS;root.add_child(vp)
 var ui:=Control.new();vp.add_child(ui)
 var bg:=ColorRect.new();bg.color=Color("1b2633");ui.add_child(bg)
 var talk=load("res://ui/conversation.gd").new();talk.theme=load("res://ui/menus.gd").make_theme();ui.add_child(talk)
 await process_frame
 var l:=Label.new();l.text="Nell Calder: Welcome to Greenville! The Reedy connects our parks and neighborhoods. Take time to explore the riverbanks, enjoy a quiet picnic and look for birds beside the trail.\n\nYour wildlife album is ready. Photograph the animals near the marked park habitats. Keep your subject in the frame, then press the shutter. The journal tracks each photo and gives you directions to the next place.";l.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART;talk.add_child(l)
 for text in ["Help me start my wildlife photo album.","Tell me more about the park habitats and taking a clear photo.","I’d like to keep exploring. See you later!"]:
  var b:=Button.new();b.text=text;talk.add_child(b)
 for screen in [Vector2i(390,844),Vector2i(844,390),Vector2i(1280,800)]:
  root.size=screen;vp.size=screen;bg.size=screen;talk.layout()
  for i in 5:await process_frame
  talk.layout()
  for i in 3:await process_frame
  await RenderingServer.frame_post_draw
  vp.get_texture().get_image().save_png("res://../build/b28-qa/conversation-%dx%d.png"%[screen.x,screen.y])
 quit()
