extends SceneTree
var checks:=0
var failures:=0
func _initialize():call_deferred("run")
func check(ok: bool,label: String):
	checks+=1;failures+=int(not ok)
	print("PIXELS97 ","PASS " if ok else "FAIL ",label)
func frames():
	await process_frame;await process_frame
func run():
	for child in root.get_children():child.process_mode=Node.PROCESS_MODE_DISABLED
	var fixture: Script=load("res://../tools/b97_resolution_fixture.gd")
	if not fixture.can_instantiate():quit(1);return
	var main: Node=fixture.Host.new();main.name="Main";root.add_child(main)
	main.env=fixture.RenderEnvironment.new();main.add_child(main.env)
	var coop: Node=fixture.Crew.new();coop.main=main;main.coop=coop;main.add_child(coop)
	coop._ensure_layer();coop._split=true;coop._layer.show()
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
	root.content_scale_size=Vector2i(1280,720)
	root.content_scale_aspect=Window.CONTENT_SCALE_ASPECT_EXPAND
	for count in range(2,7):
		coop._p1=coop._new_view(1)
		coop._p1.cam=Camera3D.new();coop._p1.vp.add_child(coop._p1.cam)
		for index in range(2,count+1):coop.members.append({"index":index,"view":coop._new_view(index)})
		for member in coop.members:
			member.view.cam=Camera3D.new();member.view.vp.add_child(member.view.cam)
		for pixels in [Vector2i(1280,800),Vector2i(1920,1080),Vector2i(2560,1440),Vector2i(3840,2160)]:
			for ui in [1.0,1.2,1.32]:
				root.size=pixels;root.content_scale_factor=ui;await frames()
				coop._layout();await frames()
				var rects: Array=coop._rects(count,root.get_visible_rect().size)
				var views: Array=[coop._p1]
				for member in coop.members:views.append(member.view)
				var native:=true;var aligned:=true;var logical:=true;var projections:=true
				for i in views.size():
					var view: Dictionary=views[i]
					var transform:=root.get_final_transform()
					var begin: Vector2=(transform*rects[i].position).round()
					var end: Vector2=(transform*rects[i].end).round()
					# Container truncation after fractional canvas transforms can
					# round an integer boundary down by one physical pixel.
					var difference: Vector2=(Vector2(view.vp.size)-(end-begin)).abs()
					native=native and difference.x<=1 and difference.y<=1
					var drawn: Transform2D=transform*view.box.get_global_transform_with_canvas()
					aligned=aligned and (drawn*Vector2.ZERO).distance_to(begin)<1.1 and (drawn*view.box.size).distance_to(end)<1.1
					logical=logical and view.box.scale==Vector2.ONE and view.box.position.distance_to(rects[i].position)<.01 and view.box.size.distance_to(rects[i].size)<.01
					var projected: Vector2=preload("res://ui/viewport_pixels.gd").project(view.cam,Vector3(0,0,-5),rects[i])
					projections=projections and projected.distance_to(rects[i].get_center())<.1
				check(native and aligned and logical and projections,"%d players at %s UI %.2f allocate real pixels and preserve HUD/projection layout"%[count,pixels,ui])
		for scale in [1.0,.75,1.5]:
			root.scaling_3d_scale=scale;coop._sync_views()
			check(coop._p1.vp.scaling_3d_scale==scale and coop.members.all(func(member):return member.view.vp.scaling_3d_scale==scale),"%d views retain selected render scale %.2f without another reduction"%[count,scale])
		coop._p1.box.free();coop._p1={}
		for member in coop.members:member.view.box.free()
		coop.members.clear()
	root.scaling_3d_scale=.7
	var scene: Node=load("res://ui/cutscene_player.gd").new();main.add_child(scene)
	main.env._sync_cinematic_resolution()
	check(is_equal_approx(root.scaling_3d_scale,1.0),"Auto cutscenes use native pixels even after adaptive resolution fell")
	main.env._adapt_scale(5.0)
	check(is_equal_approx(root.scaling_3d_scale,1.0),"adaptive rendering cannot reduce a running cutscene")
	var second: Node=load("res://ui/cutscene_player.gd").new();main.add_child(second)
	scene.free();main.env._sync_cinematic_resolution()
	check(root.scaling_3d_scale==1.0,"nested cinematic keeps native rendering until the last scene closes")
	second.free();main.env._sync_cinematic_resolution()
	check(is_equal_approx(root.scaling_3d_scale,.7),"closing the cinematic restores the prior gameplay scale")
	scene=load("res://ui/cutscene_player.gd").new();main.add_child(scene)
	main.env._sync_cinematic_resolution()
	main.env.render_resolution="720p";main.env._apply_viewport()
	var explicit_scale: float=720.0/root.size.y
	check(is_equal_approx(root.scaling_3d_scale,explicit_scale),"an explicit 720p choice applies during a cinematic")
	scene.free();main.env._sync_cinematic_resolution()
	check(is_equal_approx(root.scaling_3d_scale,explicit_scale),"closing the cinematic retains a newly selected resolution")
	check(is_equal_approx(load("res://ui/viewport_pixels.gd").cinematic_scale(root),explicit_scale),"replays and victory animations honor explicit resolution")
	main.env.render_resolution="Auto"
	check(load("res://ui/viewport_pixels.gd").cinematic_scale(root)==1.0,"Auto replays and victory animations use native 3D scale")
	root.scaling_3d_scale=.6;paused=true
	scene=load("res://ui/cutscene_player.gd").new();main.add_child(scene)
	check(is_equal_approx(root.scaling_3d_scale,1.0),"a cinematic entering a paused tree switches to native immediately")
	scene.free()
	check(is_equal_approx(root.scaling_3d_scale,.6),"a cinematic exiting a paused tree restores gameplay immediately")
	paused=false
	main.free();await frames()
	print("PIXELS97 RESULT checks=",checks," failures=",failures)
	quit(0 if failures==0 else 1)
