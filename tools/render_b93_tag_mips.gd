extends SceneTree
# b93: BCycle place-sign legibility at 6/10/14/20 m: the sign plate (top row, content.gd sign_tag) vs the old one-line name tag (bottom row).
var out:="/tmp/srs-b93-tags"
func _initialize():call_deferred("run")
func run():
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):out=a.trim_prefix("--out=")
	root.size=Vector2i(1280,800);root.content_scale_mode=Window.CONTENT_SCALE_MODE_DISABLED
	var C=load("res://content/content.gd")
	var w:=Node3D.new();root.add_child(w)
	var env:=WorldEnvironment.new();env.environment=Environment.new();env.environment.background_mode=Environment.BG_COLOR;env.environment.background_color=Color("8fb7d6");w.add_child(env)
	var cam:=Camera3D.new();cam.fov=60;w.add_child(cam);cam.position=Vector3(0,1.7,0);cam.make_current()
	var i:=0
	for d in [6.0,10.0,14.0,20.0]:
		for row in 2:
			var l:=Label3D.new();l.text="BCycle: Unity Park · Rent a bike";w.add_child(l)
			if row==0:C.sign_tag(l,24.0)
			else:C.floating_tag(l,24.0)
			C.tag_alpha(l,1.0)
			l.position=Vector3((i-1.5)*d*.28,1.7+(0.9 if row==0 else -0.9)*d*.1,-d)
		i+=1
	for f in 10:await process_frame
	await RenderingServer.frame_post_draw
	DirAccess.make_dir_recursive_absolute(out)
	root.get_texture().get_image().save_png(out.path_join("tags.png"));quit()
