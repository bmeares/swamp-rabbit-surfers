extends "res://../tools/check_b81_party_ui.gd"
# b93 per-kind Party tick cost (method of profile_b93_fort_tick.gd: Time.get_ticks_usec around the
# real calls on real fixed physics frames, headless CPU, relative numbers only). Six riders (one idle
# seat + five normal CPUs) play each of the seven kinds from a real countdown; after WARM s of play it
# samples SAMPLE s of: the hub tick (competition._physics_process: prepare, HUD text, module.tick,
# toybox, moments, snapshot bookkeeping), the bots node (party_bots._physics_process: ground
# patches; each CPU thinks inside its own rider tick, not measured here), whole-frame wall time,
# and counts nodes/bodies. It also asserts the b93 riders-snapshot contract: the hub builds the merged riders
# dictionary at most MAX_RIDER_BUILDS times per physics tick, whatever the modules do.
#   tools/run_check.sh --fps --timeout=900 profile_b93_party_tick -- --label=after [--kinds=soccer,baseball]
# On real hardware (frame time with the real renderer; flat fixture world, not the city):
#   cd game && godot --path . --fixed-fps 60 --resolution 1280x800 -s res://../tools/profile_b93_party_tick.gd -- --label=gpu
# Output: build/b93/party-night/tick-profile-<label>.json
const PLAYLIST=preload("res://party/playlist.gd")
const DT:=1.0/60.0
const WARM:=3.0
const SAMPLE:=20.0
const MAX_RIDER_BUILDS:=2
var label:="run"
var rows: Array=[]

func check(value: bool,text: String,detail: Variant=""):
 checks+=1;failures+=int(not value)
 print("TICK93 ","PASS " if value else "FAIL ",text,"" if value else " "+str(detail))

func stat(samples: Array) -> Dictionary:
 if samples.is_empty():return {"median_ms":0.0,"p95_ms":0.0,"max_ms":0.0}
 samples.sort()
 return {"median_ms":snappedf(samples[samples.size()/2],.001),"p95_ms":snappedf(samples[int(samples.size()*.95)],.001),"max_ms":snappedf(samples.back(),.001)}

func census(node: Node,out: Dictionary):
 out.nodes+=1
 if node is RigidBody3D:
  out.rigid+=1
  if not node.freeze:out.rigid_live+=1
 elif node is CharacterBody3D:out.character+=1
 elif node is StaticBody3D:out.static_body+=1
 elif node is Area3D:out.area+=1
 elif node is Joint3D:out.joint+=1
 elif node is MeshInstance3D or node is MultiMeshInstance3D:out.mesh+=1
 elif node is Label3D:out.label3d+=1
 for child in node.get_children():census(child,out)

func profile(kind: String):
 var course:="downtown" if kind=="manhunt" else "falls" if kind=="duck_derby" else "unity"
 var crew: Array=[{"type":"human","id":"1"}]
 for index in 5:crew.append({"type":"bot","difficulty":"normal","vehicle":["bike","skates","cart","bmx","scooter"][index]})
 check(party.start_round(kind,course,{"format":"practice","participants":crew}),kind+" starts with six riders")
 var human: Node=main.me()
 # The hub and the CPU brains are stepped by hand so each call can be timed; rider bodies and
 # rigid props keep running on the engine's own physics frames.
 party.set_physics_process(false);party._bots.set_physics_process(false)
 var hub: Array=[];var brains: Array=[];var builds: Array=[];var frames_ms: Array=[];var last_frame:=0
 var played:=0.0;var guard:=0
 var game: RefCounted=party._game_module()
 while guard<roundi(200/DT) and party.state.get("phase","") in ["countdown","playing"] and hub.size()<roundi(SAMPLE/DT):
  await physics_frame;guard+=1
  human._physics_process_body(DT)
  var before:=int(party.get("riders_built")) if party.get("riders_built")!=null else 0
  var t0:=Time.get_ticks_usec()
  party._bots._physics_process(DT)
  var t1:=Time.get_ticks_usec()
  party._physics_process(DT)
  var t2:=Time.get_ticks_usec()
  if party.state.get("phase","")!="playing":continue
  if kind=="duck_derby" and game.phase()!="race":continue
  played+=DT
  if played<WARM:continue
  brains.append((t1-t0)/1000.0);hub.append((t2-t1)/1000.0)
  # Whole-frame wall time (physics + render + everything): meaningful with a real renderer and
  # --fixed-fps (frames run back to back); headless it is CPU simulation cost only.
  if last_frame>0:frames_ms.append((t0-last_frame)/1000.0)
  last_frame=t0
  if party.get("riders_built")!=null:builds.append(int(party.riders_built)-before)
 var counts:={"nodes":0,"rigid":0,"rigid_live":0,"character":0,"static_body":0,"area":0,"joint":0,"mesh":0,"label3d":0}
 census(main,counts)
 var world_counts:={"nodes":0,"rigid":0,"rigid_live":0,"character":0,"static_body":0,"area":0,"joint":0,"mesh":0,"label3d":0}
 if is_instance_valid(party._world):census(party._world,world_counts)
 builds.sort()
 var row:={"kind":kind,"riders":party.state.roster.size(),"ticks":hub.size(),"hub":stat(hub),"bots_node":stat(brains),"frame":stat(frames_ms),"renderer":DisplayServer.get_name(),"riders_builds_per_tick_max":builds.back() if not builds.is_empty() else -1,"riders_builds_per_tick_median":builds[builds.size()/2] if not builds.is_empty() else -1,"scene":counts,"course":world_counts}
 rows.append(row);print("TICK93_ROW ",JSON.stringify(row))
 check(hub.size()>=roundi(SAMPLE/DT)*.9,kind+" sampled a full play window",hub.size())
 if not builds.is_empty():check(int(builds.back())<=MAX_RIDER_BUILDS,kind+" builds the riders snapshot at most %d times per tick" % MAX_RIDER_BUILDS,builds.back())
 party.stop_round();await frames(3)

func run():
 for node in root.get_children():node.process_mode=Node.PROCESS_MODE_DISABLED
 var kinds: Array=PLAYLIST.KINDS.duplicate()
 for arg: String in OS.get_cmdline_user_args():
  if arg.begins_with("--label="):label=arg.trim_prefix("--label=")
  if arg.begins_with("--kinds="):kinds=Array(arg.trim_prefix("--kinds=").split(","))
 fixture=load("res://../tools/party_bots_fixture.gd");await setup(1);party.name="Party"
 main.me()._build_visual()
 for kind: String in kinds:await profile(kind)
 DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://../build/b93/party-night"))
 FileAccess.open("res://../build/b93/party-night/tick-profile-%s.json" % label,FileAccess.WRITE).store_string(JSON.stringify({"label":label,"dt":DT,"rows":rows},"  "))
 await clear();print("TICK93_RESULT ",checks," checks ",failures," failures");quit(1 if failures else 0)
