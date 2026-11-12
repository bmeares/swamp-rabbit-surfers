extends "res://../tools/check_b81_party_ui.gd"
# Local CPU microbenchmark; real widget/theme calls, no world/GPU/Deck conclusions.
var timings: Array=[]
func measure(label: String,callback: Callable,iterations:=240):
 for warmup in 4:callback.call()
 var samples: Array=[]
 for index in iterations:
  var began:=Time.get_ticks_usec();callback.call();samples.append(Time.get_ticks_usec()-began)
 samples.sort()
 var total:=0.0
 for value in samples:total+=float(value)
 var row: Dictionary={"label":label,"iterations":iterations,"mean_us":total/iterations,"median_us":samples[iterations/2],"p95_us":samples[mini(iterations-1,ceili(iterations*.95))]}
 timings.append(row);print("PARTY_HUD_PERF ",JSON.stringify(row))
func run():
 for node in root.get_children():node.process_mode=Node.PROCESS_MODE_DISABLED
 root.content_scale_mode=Window.CONTENT_SCALE_MODE_DISABLED;root.size=Vector2i(1280,800)
 fixture=load("res://../tools/party_bots_fixture.gd")
 var baseline: bool="--baseline" in OS.get_cmdline_user_args()
 for count in [1,6]:
  await setup(count)
  for kind in ["soccer","baseball"]: # b93: trail_sprint is unreachable (dropped from this loop)
   var crew: Array=[]
   for rider in main.local_riders():crew.append({"type":"human","id":party._id(rider)})
   check(party.start_round(kind,"unity",{"format":"practice","participants":crew}),"performance fixture starts "+kind+" "+str(count))
   freeze();party.state.phase="playing";party._prepare();await frames(3)
   var prefix: String=kind+"/"+str(count)
   measure(prefix+"/theme",func():party._party_theme(1.0),120)
   measure(prefix+"/hud",func():party._hud_text())
   measure(prefix+"/match_layout",func():party._layout_match_hud(1.0))
   measure(prefix+"/prepare",func():party._prepare())
   var seen: Dictionary={}
   for frame in 20:party._hud_text();seen[party._label.theme.get_instance_id()]=true
   print("PARTY_HUD_PERF themes20 ",prefix," ",seen.size())
   if not baseline:check(seen.size()==1,"unchanged "+prefix+" HUD retains one theme")
   party.stop_round();await frames(2)
  await clear()
 var path:=ProjectSettings.globalize_path("res://../build/checks/b82-party-hud-"+("before" if baseline else "after")+("-touch" if "--touch" in OS.get_cmdline_user_args() else "")+".json")
 FileAccess.open(path,FileAccess.WRITE).store_string(JSON.stringify(timings,"  "))
 print("PARTY_HUD_PERF_RESULT failures=",failures);quit(failures)
