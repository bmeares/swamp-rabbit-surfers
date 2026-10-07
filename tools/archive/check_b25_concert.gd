extends SceneTree
var failures:=0
func check(ok:bool,label:String):
 print("B25 ","PASS " if ok else "FAIL ",label)
 if not ok:failures+=1
func _initialize():call_deferred("run")
func run():
 var track=load("res://ui/concert_track.gd")
 var source:Array=JSON.parse_string(FileAccess.get_file_as_string("res://data/concert_chart.json")).notes
 var chart:Array=track.gentle_chart(source)
 check(chart.size()<source.size()*.5 and chart.size()>100,"less than half as many notes; retains a full song")
 var spaced:=true;var synced:=true;var holds:=0
 for i in chart.size():
  if i>0 and chart[i].t-chart[i-1].t<1.2:spaced=false
  if not source.any(func(note):return float(note.t)==float(chart[i].t)):synced=false
  if chart[i].has("hold"):
   holds+=1
   check(chart[i].t+chart[i].hold<chart[i+1].t-.3,"hold releases before next note")
 check(spaced and synced,"no chords or fast bursts; authored music timing preserved")
 check(holds>0 and track.APPROACH_SECONDS==5 and track.PASS_RATIO==.4,"slow approach, occasional holds and 40 percent goal")
 load("res://world/env.gd").save_quality("Basic")
 var host=load("res://main.tscn").instantiate();root.add_child(host);await process_frame
 host._offline();await process_frame;host.menus.hide_title();host.save.free_play=false
 host.content.set_physics_process(false);host.me().set_physics_process(false)
 var life=host.lifestyle;life.set_process(false)
 host.save.quests={"q_steve_concert":{"step":0,"n":0}}
 life.start_story_concert("q_steve_concert");await process_frame
 var ui=life.panel;ui.set_process(false)
 check(ui.lane_buttons.size()==2 and ui.COLORS.size()==2 and ui.PAD_BUTTONS.size()==2,"b37: only the two used lanes remain")
 check(ui.notes.all(func(n):return int(n.lane) in [0,2]),"gentle chart uses source lanes 0 and 2 only")
 ui.notes=[{"t":10.,"lane":0},{"t":12.,"lane":2},{"t":14.,"lane":0},{"t":16.,"lane":2}]
 for lane in 4:
  life.concert_time=ui.notes[lane].t+.30
  var e:=InputEventJoypadButton.new();e.button_index=(track.PAD_BUTTONS if lane<2 else track.PAD_ALIASES)[lane%2];e.pressed=true
  root.push_input(e,true);await process_frame
  e=e.duplicate();e.pressed=false;root.push_input(e,true);await process_frame
  check(life.panel==ui and life.hits.size()==lane+1,"face button %d scores its lane without exiting at +300ms"%lane)
 ui.layout()
 for lane in 2:check(ui.lane_buttons[lane].text==track.PAD_LABELS[lane]+" · "+track.COLOR_NAMES[lane],"controller color label "+str(lane))
 check(ui.back.text=="Exit · Start","B is not advertised as Exit")
 ui.notes=[{"t":20.,"lane":0,"hold":1.0}];ui.judged.clear();ui.next_miss=0;life.hits=[]
 life.concert_time=20.;ui.strike(0);ui.strike(0);check(life.hits.is_empty(),"hold cannot double-score on press")
 life.concert_time=20.8;ui.release_lane(0);check(life.hits.size()==1,"forgiving hold release at minus 200ms")
 var start:=InputEventJoypadButton.new();start.button_index=JOY_BUTTON_START;start.pressed=true;root.push_input(start,true);await process_frame
 check(life.panel==null and life.concert_return.is_empty() and life.concert_time<0,"Start exits and restores the world")
 for pass_test in [false,true]:
  host.save.quests={"q_steve_concert":{"step":0,"n":0}};life.start_story_concert("q_steve_concert");await process_frame
  life.panel.set_process(false);var goal:int=ceili(life.panel.notes.size()*.4);life.hits=range(goal if pass_test else goal-1)
  life.finish_story_concert();await process_frame
  check((int(host.save.quests.q_steve_concert.step)==1)==pass_test,"40 percent threshold boundary "+str(pass_test))
  life.close_panel();await process_frame
 print("B25 COMPLETE failures=",failures," source_notes=",source.size()," gentle_notes=",chart.size())
 host.queue_free();await process_frame;quit(1 if failures else 0)
