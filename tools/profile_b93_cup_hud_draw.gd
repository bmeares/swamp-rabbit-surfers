extends "res://../tools/check_b81_party_ui.gd"
# Draw-cost probe: the b93 dashboard (optionally vs a baseline) on the same frozen
# six-seat Cup, real redraw cycles, headless CPU. Relative numbers only.
#   tools/run_check.sh --timeout=400 profile_b93_cup_hud_draw
func measure(script_path: String,label: String,views: int) -> Dictionary:
 var source:=GDScript.new()
 source.source_code='extends "%s"\nvar probe_draw:=0\nvar probe_draws:=0\nvar probe_process:=0\nfunc _draw():\n\tvar b:=Time.get_ticks_usec()\n\tsuper()\n\tprobe_draw+=Time.get_ticks_usec()-b\n\tprobe_draws+=1\nfunc _process(dt):\n\tvar b:=Time.get_ticks_usec()\n\tsuper(dt)\n\tprobe_process+=Time.get_ticks_usec()-b\n'%script_path
 source.reload()
 var dash: Control=source.new();dash.party=party;dash.name="Probe";root.add_child(dash);dash.set_process(false)
 var boxes: Array=[main.coop._p1.box]
 for member in main.coop.members:boxes.append(member.view.box)
 var rects: Array=main.coop._rects(views,Vector2(1280,800)) if views>1 else [Rect2(0,0,1280,800)]
 for i in boxes.size():boxes[i].position=rects[mini(i,rects.size()-1)].position;boxes[i].size=rects[mini(i,rects.size()-1)].size
 var total:=0;var samples:=0;var redraws:=0
 for i in 90:
  party.state.elapsed=31.0+i/30.0;party._clock=party.state.elapsed
  for actor in main.local_riders():actor.speed=12.0+sin(i*.2)*3.0;actor.position+=Vector3(.3,0,0)
  var before:=Time.get_ticks_usec();dash._process(1.0/30)
  var queued:=dash.is_visible_in_tree()
  await process_frame
  total+=Time.get_ticks_usec()-before;samples+=1
 var out:={"label":label,"views":views,"frames":samples,"redraws":dash.probe_draws,"draw_usec_per_frame":dash.probe_draw/samples,"draw_usec_per_redraw":dash.probe_draw/maxi(1,dash.probe_draws),"process_usec_per_frame":dash.probe_process/samples,"live_redraws":dash.live.draw_count if dash.get("live") else 0,"live_usec_per_frame":dash.live.draw_usec_total/samples if dash.get("live") else 0}
 dash.free()
 print("B93_DRAW ",JSON.stringify(out));return out
# Optional comparison: --baseline=<res path of an older racing_dashboard.gd>, e.g.
# git show 2.60.0:game/party/racing_dashboard.gd > /tmp/... then copy under res://.
var baseline:=""
var seats:=6
func run():
 for arg: String in OS.get_cmdline_user_args():
  if arg.begins_with("--baseline="):baseline=arg.trim_prefix("--baseline=")
  if arg.begins_with("--seats="):seats=clampi(int(arg.trim_prefix("--seats=")),2,6)
 for node in root.get_children():node.process_mode=Node.PROCESS_MODE_DISABLED
 fixture=load("res://../tools/party_bots_fixture.gd");await setup(seats)
 var crew: Array=[]
 for actor in main.local_riders():crew.append({"type":"human","id":party._id(actor),"vehicle":"bmx"})
 party.start_round("greenville_race","unity",{"format":"racing","arena_camera":"split","participants":crew})
 freeze();party.state.phase="playing";party._hud.get_node("RaceDashboard").queue_free()
 var layer:=CanvasLayer.new();main.add_child(layer)
 for i in seats:
  var box:=Control.new();layer.add_child(box)
  if i==0:main.coop._p1={"box":box}
  else:main.coop.members[i-1].view={"box":box}
 main.coop.set_party_view(0)
 var game: RefCounted=party._game_module();var index:=0
 for actor in main.local_riders():
  var row: Dictionary=party.state.roster[party._id(actor)];game._sync_progress(row,200.0-index*5);row.race.place=index+1;row.item=["confetti","","bubble"][index%3];index+=1
 var results: Array=[]
 for views in [1,4,6]:
  # Only the first `views` seats matter for one/four views; extra boxes overlap.
  if baseline!="":results.append(await measure(baseline,"baseline",views))
  results.append(await measure("res://party/racing_dashboard.gd","b93",views))
 # Per-step cost of the b93 per-frame work (200 repetitions each).
 var dash: Control=load("res://party/racing_dashboard.gd").new();dash.party=party;root.add_child(dash);dash.set_process(false);dash._process(0)
 var steps: Dictionary={}
 for step in ["views","begin_frame","track_ages","needs_redraw","update_maps","live_observe","process"]:
  var began:=Time.get_ticks_usec()
  for i in 200:
   match step:
    "views":dash.views()
    "begin_frame":dash._begin_frame()
    "track_ages":dash._track_ages(.016)
    "needs_redraw":dash._last_signature.clear();dash._needs_redraw()
    "update_maps":dash._update_maps()
    "live_observe":dash.live._last.clear();dash.live.observe()
    "process":dash._process(.016)
  steps[step]=(Time.get_ticks_usec()-began)/200.0
 print("B93_STEPS ",JSON.stringify(steps));results.append(steps)
 # Shared (couch) view: the full rebuild (shared_model: every seat's model, an
 # all-rider map snapshot and supply scan, which painting used per redraw
 # before the review fix) against the cached per-frame shared_frame().
 main.coop.set_party_view(1);dash._process(0)
 var shared: Dictionary={"seats":seats}
 for step in ["shared_model_rebuild","shared_frame_cached","process_shared"]:
  var began:=Time.get_ticks_usec()
  for i in 200:
   match step:
    "shared_model_rebuild":dash.shared_model()
    "shared_frame_cached":dash.shared_frame()
    "process_shared":
     party.state.elapsed=40.0+i/30.0
     for actor in main.local_riders():actor.speed=12.0+sin(i*.2)*3.0
     dash._process(.016)
  shared[step]=(Time.get_ticks_usec()-began)/200.0
 var live_before: int=dash.live.draw_usec_total;var live_draws: int=dash.live.draw_count
 for i in 60:
  party.state.elapsed=50.0+i/30.0
  for actor in main.local_riders():actor.speed=12.0+sin(i*.3)*3.0
  dash._process(1.0/30);await process_frame
 shared.live_redraws=dash.live.draw_count-live_draws;shared.live_usec_per_redraw=(dash.live.draw_usec_total-live_before)/maxi(1,dash.live.draw_count-live_draws)
 print("B93_SHARED ",JSON.stringify(shared));results.append(shared);dash.free()
 main.coop._p1={}
 FileAccess.open("res://../build/b93/cup-ui/draw-profile.json",FileAccess.WRITE).store_string(JSON.stringify(results,"\t"))
 await clear();quit(0)
