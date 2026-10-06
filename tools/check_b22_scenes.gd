extends SceneTree
var failures:=0
func check(value:bool,label:String):
	print("B22_SCENES ","PASS " if value else "FAIL ",label)
	if not value:failures+=1
func _initialize():call_deferred("run")
func run():
	root.size=Vector2i(720,1280)
	load("res://world/env.gd").save_quality("Basic")
	var host=load("res://main.tscn").instantiate();root.add_child(host)
	await process_frame
	host._offline()
	await process_frame
	host.menus.hide_title()
	var life=host.lifestyle
	var p=host.me()
	p.set_physics_process(false)
	host.content.set_physics_process(false)
	host.save.free_play=false
	host.save.quests={"q_mary_parade":{"step":0,"n":0.0}}
	host.save.flags=[]
	life.choose_story_parade()
	await process_frame
	check(life.panel.size.x>=root.size.x*.85,"mobile question uses screen width")
	for i in 20:life.button("Long option with enough words to wrap safely on a small mobile phone without widening the panel",func():pass)
	await process_frame
	await process_frame
	print("PANEL_BOUNDS window=",root.size," view=",root.get_visible_rect()," panel=",life.panel.get_global_rect()," close=",life.panel.close.get_global_rect())
	check(root.get_visible_rect().encloses(life.panel.get_global_rect()),"question stays within portrait viewport")
	check(life.panel.column.size.x<=life.panel.scroll.size.x,"no horizontal question overflow")
	var sc=life.panel.scroll
	var start:Vector2=sc.global_position+Vector2(80,140)
	sc._press(0,start);sc._move(0,start-Vector2(0,100));sc._release(0)
	check(sc.scroll_vertical>0,"long choices scroll by finger drag")
	check(life.panel.close.get_global_rect().end.y<=root.get_visible_rect().end.y,"close stays reachable outside scrolling content")
	var before:Transform3D=p.global_transform
	var mode:String=p.mode
	life.start_story_parade("skates")
	await process_frame
	check(life.panel.name=="ParadeTrack" and life.outdoor_stage.audience.size()==72,"dedicated parade and cheering audience")
	check(not host.get_node("World").visible and p.mode=="skates" and p.parked,"outdoor world suspended during parade")
	var ui=life.panel
	for i in 10:
		ui.elapsed=ui.cues[i].time
		ui.strike(ui.cues[i].kind)
		ui.strike(ui.cues[i].kind)
		if ui.cues[i].hold>0:
			ui.elapsed=ui.cues[i].time+ui.cues[i].hold
			ui.release_trick(ui.cues[i].kind)
		p.stop_trick()
	check(ui.hits==10,"correct cues score once even on repeated presses")
	ui.elapsed=ui.cues[10].time;ui.strike("wheelie")
	check(ui.hits==10,"wrong trick does not score")
	check(not life.actions.tricks_unlocked(),"world tricks locked before passing")
	life.finish_story_parade(ui.hits)
	await process_frame
	print("RESTORE before=",before," after=",p.global_transform," mode=",p.mode," oldmode=",mode," world=",host.get_node("World").visible)
	check(life.concert_return.is_empty() and p.global_transform.is_equal_approx(before) and p.mode==mode and host.get_node("World").visible,"pass restores world, mode and exact outside position")
	check(int(host.save.quests.q_mary_parade.step)==3 and life.actions.tricks_unlocked(),"pass advances legacy steps to Mary and permanently unlocks tricks")
	life.close_panel()
	await process_frame
	p.mode="bike"
	check(p.start_trick("wheelie"),"unlocked wheelie can start")
	p._animate(.7)
	check(p.visual.rotation.x>.1,"wheelie lifts front of bike")
	p.stop_trick()
	check(absf(p.visual.rotation.x)<.01,"wheelie cleanup restores visual pose")
	p.mode="skates"
	check(p.start_trick("backwards"),"backwards trick starts on skates")
	p._animate(.7)
	check(absf(p.visual.rotation.y)>2,"backward skating turns rider around")
	p.stop_trick()
	check(p.start_trick("twirl"),"twirl starts on skates")
	p._animate(.7)
	check(absf(p.visual.rotation.y)>.5,"twirl rotates the skater")
	p.stop_trick()
	host.save.quests.q_mary_parade.step=1
	host.save.flags=[]
	life.start_story_parade("bike")
	life.finish_story_parade(9)
	await process_frame
	check(int(host.save.quests.q_mary_parade.step)==1 and not life.actions.tricks_unlocked(),"failed rehearsal preserves mission and keeps tricks locked")
	life.close_panel()
	await process_frame
	life.start_story_parade("bike")
	root.get_node("ControllerUI").back()
	await process_frame
	check(life.concert_return.is_empty() and life.panel==null and host.get_node("World").visible,"Back cancels parade and restores gameplay")
	var baseline: int = Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)
	for repeat in 2:
		life.start_story_parade("bike")
		await process_frame
		life.end_story_concert();life.close_panel()
		for frame in 4: await process_frame
	var after: int = Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)
	print("PARADE_ORPHANS before=",baseline," after=",after)
	check(after <= baseline+4,"repeated rehearsals do not leak detached nodes")
	host.save.story_completed=["q_mary_parade"]
	host.save.quests.erase("q_mary_parade")
	life.start_story_parade("skates")
	check(not life.concert_return.is_empty(),"completed saves can replay the parade")
	life.end_story_concert();life.close_panel()
	print("B22_SCENES COMPLETE failures=",failures)
	host.queue_free();await process_frame;quit(1 if failures else 0)
