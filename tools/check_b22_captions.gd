extends SceneTree
var failures:=0
func check(value:bool,label:String):
	print("B22 ","PASS " if value else "FAIL ",label)
	if not value:failures+=1
func _initialize():call_deferred("run")
func run():
	load("res://world/env.gd").save_quality("Basic")
	var host=load("res://main.tscn").instantiate();root.add_child(host)
	await process_frame
	host._offline();await process_frame
	host.menus.hide_title()
	var p=host.me();p.set_physics_process(false);host.content.set_physics_process(false)
	if DisplayServer.get_name()!="headless":root.disable_3d=false
	var director=host.lifestyle.director
	director.set_process(false)
	for shape in [Vector2i(720,1280),Vector2i(1280,720),Vector2i(1280,800)]:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
		DisplayServer.window_set_size(shape)
		root.size=shape
		director.enqueue("Welcoming Greenville’s visitors · Chapter complete", "Your work made a difference. Safe play space, trained carers and clear pickup arrangements help every family. A new ride and a stronger friendship await.")
		director._process(.1)
		for i in 6:await process_frame
		check(root.get_visible_rect().encloses(director.lower.get_global_rect()),"footer stays inside "+str(shape))
		check(director.subtitle.get_global_rect().end.y<=director.skip.global_position.y,"caption never overlaps Continue "+str(shape))
		check(director.subtitle.size.x<=root.get_visible_rect().size.x,"caption wraps "+str(shape))
		check(director.lower.size.x==root.get_visible_rect().size.x,"footer uses viewport width "+str(shape))
		check(director.caption.get_global_rect().end.y<=director.upper.size.y+1,"title fits top matte "+str(shape))
		if DisplayServer.get_name()!="headless":
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png("../build/b22-qa/cutscene-%dx%d.png" % [shape.x,shape.y])
		director.finish()
		await process_frame
	print("B22 COMPLETE failures=",failures)
	host.queue_free();await process_frame;quit(1 if failures else 0)
