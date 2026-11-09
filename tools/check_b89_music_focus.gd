extends SceneTree
var failures:=0
var checks:=0
func _initialize():call_deferred("run")
func check(ok: bool,label: String):
 checks+=1;print("B89_MIX ","PASS " if ok else "FAIL ",label)
 if not ok:failures+=1
func run():
 for node in root.find_children("*","Node",true,false):node.process_mode=Node.PROCESS_MODE_DISABLED;node.set_process(false);node.set_physics_process(false)
 var audio: Node=root.get_node("Audio")
 var music: Node=audio.music
 music._stack.clear();music._duck_until=0;music._event_duck_db=0
 var path: String=load("res://party/audio.gd").BEN_TRACKS[0]
 check(music.play(path,{"priority":45,"fade":.1,"db":0,"event_duck":true}),"Party loop requests informative event mix")
 music._story_tick(1,false)
 var normal: float=music.sp[music.scur].volume_db
 music.fanfare("party_soccer_goal",.6);music._story_tick(.2,false)
 check(is_equal_approx(music.sp[music.scur].volume_db,normal-6),"goal lowers the actual selected Party music by six dB")
 music.fanfare("party_bag_launch",.2);music._story_tick(.1,false)
 check(is_equal_approx(music.sp[music.scur].volume_db,normal-6),"weaker overlapping feedback does not cancel a goal's clarity")
 music._duck_until=0;music._story_tick(1,false)
 check(is_equal_approx(music.sp[music.scur].volume_db,normal),"music returns to user-selected level after cue")
 check(not music.FANFARE.has("party_blaster_pew") and not music.FANFARE.has("party_spring"),"volleys and automatic bouncing do not pump music loudness")
 var story: String="res://assets/v3/audio/missions/pizza_pedal.ogg"
 music.play(story,{"priority":80,"fade":.1,"db":-3})
 music._story_tick(1,false);music.fanfare("party_cup",.5);music._story_tick(.3,false)
 check(is_equal_approx(music.sp[music.scur].volume_db,-3),"ordinary Story tracks retain their own mix policy")
 music.stop(story);music.stop(path)
 print("B89_MIX RESULT ",checks," checks ",failures," failures")
 quit(1 if failures else 0)
