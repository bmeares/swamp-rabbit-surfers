extends SceneTree
var failures:=0
var checks:=0
func _initialize():call_deferred("run")
func check(ok: bool,label: String):
 checks+=1;print("B89_QUICK ","PASS " if ok else "FAIL ",label)
 if not ok:failures+=1
func run():
 for node in root.find_children("*","Node",true,false):node.process_mode=Node.PROCESS_MODE_DISABLED;node.set_process(false);node.set_physics_process(false)
 var settings=load("res://party/session_config.gd")
 var profiles=load("res://party/profiles.gd")
 var quick=load("res://party/quick_start.gd")
 check(profiles.save("local2","River\nRider",{},"bmx","nimble"),"local profile writes selected ride")
 check(profiles.read_saved().local2.vehicle=="bmx","vehicle survives profile reload")
 profiles.save("local2","River Rider",{})
 check(profiles.read_saved().local2.vehicle=="bmx","legacy name/look write preserves ride")
 var config: Dictionary={"format":"racing","warmup":true,"participants":[{"type":"human","id":"1","vehicle":"cart"},{"type":"human","id":"local2","vehicle":"bmx"},{"type":"bot","id":"bot3","vehicle":"scooter","difficulty":"hard"},{"type":"human","id":"123456","vehicle":"ebike"}]}
 check(settings.write_saved("greenville_race","unity",config),"successful local setup remembers crew")
 var saved: Dictionary=settings.read_saved()
 check(saved.crew.size()==3 and not saved.config.has("participants") and not saved.config.has("warmup"),"session excludes remote IDs and transient warmup")
 var selection: Dictionary=quick.selection(["1","local2"],saved)
 var cards: Array=selection.config.participants
 check(cards.size()==3 and cards[0].vehicle=="cart" and cards[1].vehicle=="bmx" and cards[2].difficulty=="hard","crew restores local ride preferences and CPU difficulty")
 check(cards[1].name=="River Rider" and cards[1].build=="nimble","accepted personal profile overrides old crew options")
 selection=quick.selection(["1"],saved)
 check(selection.config.participants.size()==2 and selection.config.participants[1].type=="bot","missing controller cannot create unattended human")
 selection=quick.selection(["1","local2","local3","local4","local5","local6"],saved)
 check(selection.config.participants.size()==6 and selection.config.participants.all(func(row):return row.type=="human"),"connected friends replace all spare CPU seats")
 check(settings.clean_crew([null,{"type":"human","vehicle":"bad","difficulty":"bad"},{"type":"remote"}])==[{"type":"human","vehicle":"bike","build":"balanced","difficulty":"normal"}],"corrupt crew values are bounded and normalized")
 # Actual Main launch path, with its isolated flat-world fixture.
 var main: Node=load("res://../tools/b84_couch_main.gd").new();main.name="Main";root.add_child(main);current_scene=main
 main.SAVE="user://guard-story.json";main.save={"bucks":901,"free_play":false}
 FileAccess.open(main.SAVE,FileAccess.WRITE).store_string("story unchanged")
 # Use a short-footprint event to exercise the lifecycle without world fixtures.
 settings.write_saved("soccer","unity",{"format":"practice","participants":[{"type":"human","id":"1"},{"type":"bot","id":"bot2"}]})
 await main.begin_quick_party()
 var party: Node=main.competitive_party()
 check(main.world_ready and party.state.get("kind","")=="soccer" and party.state.get("phase","")=="countdown","direct title entry reaches prepared real Party round")
 check(not is_instance_valid(party.panel) and party.state.countdown==3,"quick path skips crew UI and retains fair countdown")
 check(party.state.roster.size()==2 and main.me()!=null,"solo quick start supplies an opponent and controllable rider")
 check(FileAccess.get_file_as_string(main.SAVE)=="story unchanged","Quick Party preserves real Story save path")
 main.queue_free()
 for frame in 4:await process_frame
 print("B89_QUICK RESULT ",checks," checks ",failures," failures")
 quit(1 if failures else 0)
