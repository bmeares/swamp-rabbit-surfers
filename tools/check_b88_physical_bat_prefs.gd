extends SceneTree
# Real 30 Hz solving must preserve the scoring wrist when a presentation
# preference changes. Replay the same grounded and landing swings twice.
const RAG=preload("res://party/physical_ragdoll.gd")
const SWING=preload("res://party/baseball_swing.gd")
const FEEL=preload("res://player/feel_prefs.gd")
class Round extends Node3D:
 var state: Dictionary={"kind":"baseball","phase":"playing","round":1,"elapsed":0.0,"roster":{"1":{"swing_at":-99.0,"swing_seq":0,"swing_ready":0.0}},"longball":{"phase":"rally","heat":1}}
 func _game_module():return self
 func visual_time() -> float:return float(state.elapsed)
class Driver extends Node:
 var actor: CharacterBody3D
 var party: Node3D
 var swing: Node
 var frame:=0
 func _physics_process(dt: float):
  if not is_instance_valid(actor):return
  party.state.elapsed+=dt
  if frame>=60 and (frame-60)%24==0:
   party.state.roster["1"].swing_at=party.state.elapsed
   party.state.roster["1"].swing_seq+=1
  if frame==90:actor.velocity.y=9.0
  swing.sync(party.state.elapsed)
  actor._physics_process_body(dt)
  frame+=1
var checks:=0
var failures:=0
var evidence: Array=[]
func _initialize():
 Engine.physics_ticks_per_second=30
 call_deferred("run")
func check(ok: bool,label: String,detail: Variant=""):
 checks+=1;failures+=int(not ok);evidence.append({"ok":ok,"label":label,"detail":detail})
 print("BAT_PREFS88 ","PASS " if ok else "FAIL ",label," ",detail)
func replay(quiet: bool) -> Dictionary:
 FEEL.set_reduce_motion(quiet)
 var party:=Round.new();root.add_child(party)
 var actor: CharacterBody3D=load("res://player/player.gd").new();actor.name="1";root.add_child(actor)
 actor.set_physics_process(false);actor.position=Vector3(0,.03,0);actor.party_stats={"speed":6.6,"hops":1,"vehicles":false}
 var swing:=SWING.new();swing.name="PartyBatSwing";actor.add_child(swing);swing.setup(party,actor,"1");swing.set_process(false)
 RAG.sync(actor)
 var driver:=Driver.new();driver.actor=actor;driver.party=party;driver.swing=swing;root.add_child(driver)
 var samples: Array=[];var airborne:=0;var landed:=false;var invalid:=0
 var physical: Node=RAG.find_pose(actor)
 while driver.frame<180:
  await physics_frame
  await create_timer(0).timeout
  if driver.frame<=60:continue
  var shaft: Array=swing.shaft()
  if shaft.size()!=2:invalid+=1;continue
  var up: bool=not actor.grounded()
  if up:airborne+=1
  elif airborne>0:landed=true
  samples.append({"frame":driver.frame,"tip":shaft[1],"base":shaft[0],"root":actor.position,"scale":actor.visual.scale,"state":physical.state,"goals":physical.targets.map(func(t):return t.origin),"damping":physical.bodies.map(func(b):return b.angular_damp),"muscle":physical._muscle})
 var result:={"quiet":quiet,"samples":samples,"airborne":airborne,"landed":landed,"invalid":invalid,"resets":physical.safety_resets}
 driver.free();swing.finish();actor.party_stats={};RAG.sync(actor);actor.free();party.free()
 await physics_frame;await create_timer(0).timeout
 return result
func compare(a_run: Dictionary,b_run: Dictionary) -> Dictionary:
 var result:={"tip_m":0.0,"base_m":0.0,"root_m":0.0,"scale":0.0,"goal_m":0.0,"same_frames":true,"same_parameters":true}
 for i in mini(a_run.samples.size(),b_run.samples.size()):
  var a: Dictionary=a_run.samples[i];var b: Dictionary=b_run.samples[i]
  result.same_frames=result.same_frames and a.frame==b.frame
  result.same_parameters=result.same_parameters and a.damping==b.damping and a.muscle==b.muscle and a.state==b.state
  for field in ["tip","base","root"]:result[field+"_m"]=maxf(result[field+"_m"],a[field].distance_to(b[field]))
  result.scale=maxf(result.scale,a.scale.distance_to(b.scale))
  for j in a.goals.size():result.goal_m=maxf(result.goal_m,a.goals[j].distance_to(b.goals[j]))
 return result
func run():
 for node in root.get_children():node.process_mode=Node.PROCESS_MODE_DISABLED
 var audio:=root.get_node_or_null("Audio")
 if audio:audio.name="PrefsMutedAudio"
 var floor:=StaticBody3D.new();var shape:=CollisionShape3D.new();shape.shape=BoxShape3D.new();shape.shape.size=Vector3(40,1,40);floor.position.y=-.5;floor.add_child(shape);root.add_child(floor)
 var normal: Dictionary=await replay(false)
 var repeat: Dictionary=await replay(false)
 var quiet: Dictionary=await replay(true)
 for run in [normal,repeat,quiet]:
  check(run.airborne>8 and run.landed,"preference "+str(run.quiet)+" executes actual airborne and landing swings",run.airborne)
  check(run.invalid==0 and run.resets==0,"preference "+str(run.quiet)+" keeps valid connected physical contacts",[run.invalid,run.resets])
 check(normal.samples.size()==quiet.samples.size() and normal.samples.size()>=119,"both replays sample the same physics ticks",[normal.samples.size(),quiet.samples.size()])
 var baseline:=compare(normal,repeat);var changed:=compare(normal,quiet)
 check(changed.same_frames and changed.root_m<.001,"identical input preserves capsule movement",changed.root_m)
 check(changed.same_parameters and changed.goal_m<.001,"Reduced Motion preserves all sampled muscle goals, strength, damping and recovery states",changed.goal_m)
 # A soft-contact solver is not bitwise deterministic between freshly created
 # rigid-body worlds. Measure an unchanged-preference replay as the control.
 # The three-centimeter output allowance stays well below the barrel's
 # 11.5-centimeter radius; larger differences still fail the check.
 check(baseline.tip_m<.03 and baseline.base_m<.01,"unchanged-preference replay establishes a bounded solver-noise baseline",baseline)
 check(changed.tip_m<.03 and changed.base_m<.01 and changed.tip_m<=maxf(.015,baseline.tip_m*2+.005),"Reduced Motion adds no material wrist difference through swings and landings",changed)
 check(changed.scale<.001,"physical character muscles do not inherit preference-dependent squash",changed.scale)
 floor.free()
 FileAccess.open("res://../build/b88/ragdoll/bat-preferences.json",FileAccess.WRITE).store_string(JSON.stringify({"checks":checks,"failures":failures,"evidence":evidence},"  "))
 print("BAT_PREFS88_RESULT ",checks-failures,"/",checks)
 quit(int(failures>0))
