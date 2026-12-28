extends SceneTree
## Exercise the ride card without streaming the whole city. Use a scratch profile.
const Arrow = preload("res://ui/arrow_button.gd")
var host
var controller
var errors := 0
var count := 0
var out := ""

func _initialize(): run.call_deferred()

func verify(ok: bool, reason: String):
	count+=1
	if not ok:
		printerr("RIDE MENU FAIL ",reason)
		errors+=1

func settle():
	for i in 5: await process_frame

func shot(name: String):
	if out.is_empty() or DisplayServer.get_name()=="headless": return
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(out.path_join(name+".png"))

func run():
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="): out = a.trim_prefix("--out=")
	if FileAccess.file_exists("user://slots.json"):
		quit(2)
		return
	for d in [Vector2i.LEFT,Vector2i.RIGHT,Vector2i.UP,Vector2i.DOWN]:
		var b := Button.new()
		Arrow.fit(b,d,"Previous")
		var shape := b.icon.get_image()
		var middle := shape.get_size()/2
		var dx:Vector2i = d
		var margin := Vector2i(-dx.y,dx.x)
		verify(b.custom_minimum_size.x>=44 and b.custom_minimum_size.y>=44,"usable arrow target")
		verify(b.text.is_empty() and b.accessibility_name=="Previous","named arrow control")
		verify(shape.get_pixelv(middle).a>.8 and shape.get_pixelv(middle-dx*6).a>.8,"solid arrow shaft")
		verify(shape.get_pixelv(middle+dx*4+margin*6).a>shape.get_pixelv(middle-dx*4+margin*6).a,"arrowhead points "+str(d))
		b.free()
	host=load("res://main.tscn").instantiate()
	root.add_child(host)
	current_scene=host
	controller=root.get_node("ControllerUI")
	await settle()
	host.menus.hide_title()
	if not host.env:
		host.env=load("res://world/env.gd").new()
		host.add_child(host.env)
	host.env.load_state({"season":"spring","hour":10.25,"frozen":true})
	await settle()
	if load("res://ui/touch_controls.gd").wanted():
		for mode in [true,false]:
			root.size = Vector2i(960,600)
			await settle()
			host.save.free_play = mode
			host.menus._open_pause_touch()
			await settle()
			var pause: Control = host.menus.pause_ui
			var safe := pause.get_node("SafeArea") as Control
			for page in host.menus.TOUCH_TABS:
				pause.find_child(page+"Tab",true,false).pressed.emit()
				for dims in [Vector2i(375,667),Vector2i(844,390),Vector2i(460,884),Vector2i(1280,800)]:
					root.size = dims
					await settle()
					verify(root.get_visible_rect().grow(1.).encloses(safe.get_global_rect()),
						"%s fits after rotating to %s" % [page,dims])
			host.menus.close_pause()
			await settle()
	for cfg in [[1280,800,true],[1280,800,false],[960,600,false],[460,884,true],[844,434,true]]:
		root.size=Vector2i(cfg[0],cfg[1])
		await settle()
		host.save.free_play=cfg[2]
		var tag := ("free" if cfg[2] else "story")+str(cfg[0])
		host.menus._open_pause_touch()
		root.get_node("Weather")._attach()
		await settle()
		var panel: Control=host.menus.pause_ui
		var header: GridContainer=panel.find_child("Header",true,false)
		var options:Button=header.get_node("Settings")
		var weather:Label=panel.find_child("WeatherLine",true,false)
		verify(controller.screen()==panel,"controller owns "+tag)
		verify(weather!=null and weather.is_visible_in_tree() and weather.get_parent().name=="Weather","weather on ride "+tag)
		verify(header.get_children().filter(func(c):return c.visible).size()==2 and options.visible and header.get_node("Resume").visible,"only two primary actions "+tag)
		verify(panel.find_child("ReedyRidesButton",true,false).is_visible_in_tree(),"shop shortcut "+tag)
		verify(root.gui_get_focus_owner()==header.get_node("Resume"),"initial focus "+tag)
		await shot(tag)
		options.grab_focus()
		options.pressed.emit()
		await settle()
		verify(panel.find_child("WorldPage",true,false).is_visible_in_tree() and not weather.is_visible_in_tree(),"gear opens settings "+tag)
		verify(root.gui_get_focus_owner()==header.get_node("WorldTab"),"settings focus "+tag)
		verify(controller.cycle_tab(panel,1) and panel.find_child("DisplayPage",true,false).visible,"RB to Display "+tag)
		await settle()
		verify(controller.back(),"leave settings "+tag)
		await settle()
		verify(host.menus.pause_ui==panel and root.gui_get_focus_owner()==options,"B returns to gear "+tag)
		verify(controller.cycle_tab(panel,-1),"LB shortcut "+tag)
		await settle()
		verify(panel.find_child("ControlsPage",true,false).visible,"LB to controls "+tag)
		verify(controller.cycle_tab(panel,1),"RB shortcut "+tag)
		await settle()
		verify(panel.find_child("WorldPage",true,false).visible,"RB stays among the settings "+tag)
		verify(controller.back(),"B leaves the settings "+tag)
		await settle()
		verify(panel.find_child("GamePage",true,false).visible and options.visible,"B is the way back to the ride "+tag)
		verify(controller.back() and host.menus.pause_ui==null,"second B resumes "+tag)
		await settle()
	print("RIDE MENU checks=",count," failures=",errors)
	quit(1 if errors else 0)
