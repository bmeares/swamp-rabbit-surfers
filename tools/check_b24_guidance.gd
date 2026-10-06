extends SceneTree
var failures:=0
func check(ok:bool,label:String):
	print("B24_GUIDANCE ","PASS " if ok else "FAIL ",label)
	if not ok:failures+=1
func _initialize():call_deferred("run")
func run():
	load("res://world/env.gd").save_quality("Basic")
	var host=load("res://main.tscn").instantiate();root.add_child(host);await process_frame
	host._offline();await process_frame;host.menus.hide_title();host.save.free_play=false
	var p=host.me();p.set_physics_process(false);host.content.set_physics_process(false)
	var life=host.lifestyle
	var guide=life.guide;guide.set_process(false)
	# b35 integration: the card is a non-interactive peek now (no minimize / dot): it fades in on a new mission or step,
	# holds PEEK_S, then fades out; peek() brings it back (Pause -> Show mission card).
	guide.peek();guide._process(.3)
	check(guide.panel.visible,"mission card peeks in")
	guide._process(9)
	check(not guide.panel.visible,"and fades out after its peek")
	guide.peek();guide._process(.3)
	check(guide.panel.visible,"peek() shows it again")
	guide._process(9)
	guide.objective_key="old objective";guide.timer=0;guide._process(.3);guide._process(.3)  # b36: the peek shows on the next tick
	check(guide.panel.visible,"a changed objective peeks the card")
	guide._process(9)
	host.save.quests={"q_mike_pizza":{"step":0,"n":0}}
	# Find an actual core delivery objective instead of assuming its identifier.
	var delivery:=""
	for id in host.content.data.quests:
		var q:Dictionary=host.content.data.quests[id]
		if q.get("story",false) and q.steps[0].type=="deliver":delivery=id;break
	host.save.quests.clear()
	if delivery!="":
		host.save.quests[delivery]={"step":0,"n":0}
		guide.timer=0;guide._process(.3);guide._process(9)
		guide.summary="changing distance";guide.timer=0;guide._process(.3)
		check(not guide.panel.visible,"a text refresh does not peek the card again")
		check("automatically" in guide.card.text,"delivery explains automatic pickup")
		host.save.quests[delivery].n=1;guide.timer=0;guide._process(.3);guide._process(.3)
		check(guide.panel.visible and "Bring" in guide.card.text,"pickup advances instructions and peeks once")
	host.world_missions.open_help();await process_frame
	check(host.lifestyle.panel!=null,"current mission Help opens from core story")
	host.lifestyle.close_panel();await process_frame
	host.save.quests.clear()
	# b36: arrows are placed along the route by _tick_arrows (b34: one MultiMesh slot per arrow for its whole life)
	guide.road.path=PackedVector2Array([Vector2(0,0),Vector2(0,-40),Vector2(40,-40),Vector2(80,-40)])
	guide.road.cum=PackedFloat32Array([0,40,80,120]);guide.road.version+=1;guide.road.progress=0.0
	guide.road.current_index=0;guide.road.ready=true;guide.target=Vector3(300,0,300)
	for i in 6: guide._tick_arrows(.5,Vector2.ZERO)
	var lit:int=guide.arrows.filter(func(a):return a.a>0.05).size()
	check(lit>=3 and guide.road_arrows.multimesh.visible_instance_count==guide.ARROW_MAX,"3D road arrows populate the route ahead (%d lit)"%lit)
	life.show_panel("Options","A blocking conversation");guide._process(.1)
	check(not guide.panel.visible and not guide.road_arrows.visible,"modal hides mission card and arrows")
	life.close_panel();await process_frame
	host.save.quests.q_steve_concert={"step":0,"n":0}
	life.start_story_concert("q_steve_concert");await process_frame
	var ui=life.panel;ui.set_process(false);life.set_process(false)
	# b36: the chart is the gentle one now (ui/concert_track.gd gentle_chart: one note at a time, >= MIN_NOTE_GAP apart)
	var gaps_ok:=true
	for i in range(1,ui.notes.size()): gaps_ok=gaps_ok and float(ui.notes[i].t)-float(ui.notes[i-1].t)>=ui.MIN_NOTE_GAP-1e-4
	check(ui.notes.size()>100 and gaps_ok,"gentle concert chart from the song beat map (%d notes, gaps >= %.1f s)"%[ui.notes.size(),ui.MIN_NOTE_GAP])
	var hold_index:=-1
	for i in ui.notes.size():
		if ui.notes[i].get("hold",0)>0:hold_index=i;break
	check(hold_index>=0,"concert includes sustains")
	if hold_index>=0:
		var note:Dictionary=ui.notes[hold_index];life.concert_time=note.t
		var before:int=life.hits.size();ui.strike(note.lane);ui.strike(note.lane)
		check(ui.held.size()==1 and life.hits.size()==before,"sustain press cannot double score")
		ui.release_lane(note.lane);check(life.hits.size()==before,"early release loses sustain")
		ui.judged.erase(hold_index);life.concert_time=note.t;ui.strike(note.lane);life.concert_time=note.t+note.hold;ui.release_lane(note.lane)
		check(life.hits.size()==before+1,"completed sustain scores once")
	ui.energy=100;ui.boost();check(ui.energy==0 and ui.encore_until>life.concert_time,"earned Encore consumes meter and activates boost")
	life.end_story_concert();life.close_panel();await process_frame
	host.save.quests.q_mary_parade={"step":0,"n":0}
	for mode in ["bike","skates"]:
		life.start_story_parade(mode);await process_frame
		ui=life.panel;ui.set_process(false)
		check(ui.cues.size()==48 and "hop" in ui.kinds,"varied 48 cue parade with hop: "+mode)
		var holds:=0
		for cue in ui.cues:
			ui.elapsed=cue.time;ui.strike(cue.kind)
			if cue.hold>0:holds+=1;ui.elapsed=cue.time+cue.hold;ui.release_trick(cue.kind)
		check(ui.hits==48 and holds>0 and ui.best_combo==48,"all timed actions and holds score with combo: "+mode)
		life.end_story_concert();life.close_panel();await process_frame
	var w=host.get_node("World")
	var tree:=Vector2(-27.2,-20.6)
	check(absf(w._plant_at(tree).y-w.surface_y(tree,true))<.01,"underpass tree uses lower bank")
	check(w.in_one_plaza(Vector2(205,-700)) and not w._free_spot(Vector2(205,-700)),"whole ONE plaza forecourt excludes grass")
	check(host.content.data.restaurants.methodical_downtown.name.contains("Methodical Coffee"),"Methodical Coffee named downtown cafe")
	print("B24_GUIDANCE COMPLETE failures=",failures)
	host.queue_free();await process_frame;quit(1 if failures else 0)
