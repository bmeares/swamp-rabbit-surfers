extends "res://../tools/check_b81_party_ui.gd"
# Real Bounce rules, six live rigs and continuous 30 Hz ordinary inputs.
# Trace immediately before the helper's guard, rather than after its repair.
const RAG=preload("res://party/physical_ragdoll.gd")
class Driver extends Node:
 var audit
 func _physics_process(dt: float):audit.drive(dt)
class Observer extends Node:
 var audit
 func _physics_process(_dt: float):audit.observe()
var game: RefCounted
var driver: Driver
var observer: Observer
var seconds:=45.0
var variant:="baseline"
var camera_mode:="split"
var active:=false
var jump_timers: Dictionary={}
var traces: Dictionary={}
var previous: Dictionary={}
var events: Array=[]
var launches: Array=[]
var actions: Array[String]=[]
var peaks: Dictionary={}
var identities: Dictionary={}
var samples:=0
func _initialize():
 for arg in OS.get_cmdline_user_args():
  if arg.begins_with("--seconds="):seconds=float(arg.trim_prefix("--seconds="))
  if arg.begins_with("--variant="):variant=arg.trim_prefix("--variant=")
  if arg.begins_with("--camera="):camera_mode=arg.trim_prefix("--camera=")
 Engine.physics_ticks_per_second=30;physics_interpolation=true;call_deferred("run")
func drive(dt: float):
 if not active:return
 for actor: Node3D in main.local_riders():
  var identity: String=party._id(actor)
  var goal: Vector3=game.bot_goal(identity,actor)
  var delta: Vector3=goal-actor.global_position
  var desired:=atan2(-delta.x,-delta.z)
  var error:=wrapf(desired-actor.rotation.y,-PI,PI)
  var steer:=clampf(error*1.6,-1,1)
  var controls: Dictionary={"move_forward":.9*clampf(1.2-absf(error)*.5,.12,1.0) if delta.length()>1 else 0.0,"move_left":maxf(steer,0),"move_right":maxf(-steer,0)}
  if party._arena_camera.enabled():
   var direction: Vector3=delta.normalized()*.9
   controls={"move_right":maxf(direction.x,0),"move_left":maxf(-direction.x,0),"move_forward":maxf(-direction.z,0),"move_back":maxf(direction.z,0)}
  jump_timers[identity]=maxf(0,float(jump_timers.get(identity,0))-dt)
  if game.bot_jump_hint(actor) and float(jump_timers[identity])<=0:controls.jump=1.0;jump_timers[identity]=.55
  if game.bot_dive_hint(identity,actor):controls.bell=1.0
  for action in ["move_forward","move_back","move_left","move_right","jump","bell"]:
   var mapped: String=actor._act(action)
   if not InputMap.has_action(mapped):InputMap.add_action(mapped)
   if mapped not in actions:actions.append(mapped)
   var value:=float(controls.get(action,0))
   if value>.001:Input.action_press(mapped,value)
   else:Input.action_release(mapped)
  actor._physics_process_body(dt)
func observe():
 if not active:return
 samples+=1
 for identity: String in party._riders():
  var actor: Node3D=party._riders()[identity]
  var pose: Node=RAG.find_pose(actor)
  if not pose or pose.bodies.is_empty():continue
  if not identities.has(identity):identities[identity]=pose.bodies.map(func(b):return b.get_instance_id())
  var worst:=0.0;var bad:=1;var drift:=0.0;var average:=Vector3.ZERO;var mass:=0.0;var contacts:=0
  for i in pose.bodies.size():
   var body: RigidBody3D=pose.bodies[i]
   average+=body.linear_velocity*body.mass;mass+=body.mass
   drift=maxf(drift,body.global_position.distance_to(actor.global_position))
   contacts+=body.floor_contacts+body.wall_contacts
   if i>0:
    var record: Dictionary=pose.records[i]
    var error: float=(pose.bodies[record.parent].global_transform*record.anchor_a).distance_to(body.global_transform*record.anchor_b)
    if error>worst:worst=error;bad=i
  average/=mass
  var record: Dictionary=pose.records[bad];var body: RigidBody3D=pose.bodies[bad]
  var row: Dictionary={"tick":Engine.get_physics_frames(),"time":party.state.elapsed,"state":pose.state,"elapsed":pose.elapsed,"muscle":pose._muscle,"recover_left":pose._recover_left,"dive_t":actor._dive_t,"capsule_position":actor.global_position,"capsule_velocity":actor.velocity,"owner_velocity":pose._owner_velocity,"average_body_velocity":average,"joint_error":worst,"bone":record.bone,"body_position":body.global_position,"body_velocity":body.linear_velocity,"parent_position":pose.bodies[record.parent].global_position,"body_drift":drift,"contacts":contacts,"joint_resets":pose.joint_resets,"safety_resets":pose.safety_resets,"bounce_seq":party.state.roster[identity].get("bounce_seq",0),"bounce_pad":party.state.roster[identity].get("bounce_pad",-1),"ringouts":party.state.arcade.ringout_seq}
  row.teleport_resets=pose.teleport_resets;row.drift_resets=pose.drift_resets;row.momentum_transfers=pose.momentum_transfers
  row.grounded=actor.grounded()
  peaks[identity]=maxf(float(peaks.get(identity,0)),worst)
  if not traces.has(identity):traces[identity]=[]
  if previous.has(identity):
   var old: Dictionary=previous[identity]
   if row.bounce_seq>old.bounce_seq:launches.append({"rider":identity,"before":old,"launch":row})
   if row.safety_resets>old.safety_resets:
    events.append({"rider":identity,"joint_delta":row.joint_resets-old.joint_resets,"safety_delta":row.safety_resets-old.safety_resets,"trace":traces[identity].duplicate(true),"after":row})
  traces[identity].append(row)
  if traces[identity].size()>20:traces[identity].pop_front()
  previous[identity]=row
func run():
 for node in root.get_children():node.process_mode=Node.PROCESS_MODE_DISABLED
 var au:=root.get_node_or_null("Audio")
 if au:au.name="BounceMutedAudio"
 fixture=load("res://../tools/party_bots_fixture.gd");await setup(4);party.name="Party"
 var crew: Array=[]
 for actor in main.local_riders():crew.append({"type":"human","id":party._id(actor)})
 for i in 2:crew.append({"type":"bot","difficulty":"normal"})
 check(party.start_round("platform_climb","unity",{"format":"practice","participants":crew,"arena_camera":camera_mode}),"real six-player Bounce round starts")
 freeze();party.state.phase="playing";party._clock=10;party.state.elapsed=0;party._prepare();game=party._game_module()
 for actor in main.local_riders():actor._build_visual();game.prepare_rider(actor,party.state.roster[party._id(actor)])
 driver=Driver.new();driver.audit=self;driver.process_physics_priority=-1;main.add_child(driver)
 observer=Observer.new();observer.audit=self;observer.process_physics_priority=99;main.add_child(observer)
 party.set_physics_process(true)
 party._bots.set_physics_process(true)
 for actor in party._bots.actors.values():actor.set_physics_process(true)
 active=true
 for i in int(seconds*30):await physics_frame;await create_timer(0).timeout
 active=false;freeze()
 for action in actions:Input.action_release(action)
 var joints:=0;var safety:=0;var contacts:=0;var reused:=true;var teleports:=0;var drifts:=0;var transfers:=0
 for identity: String in previous:
  joints+=int(previous[identity].joint_resets);safety+=int(previous[identity].safety_resets);contacts+=int(previous[identity].contacts)
  teleports+=int(previous[identity].teleport_resets);drifts+=int(previous[identity].drift_resets);transfers+=int(previous[identity].momentum_transfers)
  reused=reused and identities[identity]==RAG.find_pose(party._riders()[identity]).bodies.map(func(b):return b.get_instance_id())
 check(previous.size()==6 and reused,"all six actual eleven-body rigs remain live and reused",previous.keys())
 check(launches.size()>=12 and contacts>0 and party.state.arcade.bump_seq>0,"ordinary six-player controls reach real launches and rival contacts",{"launches":launches.size(),"contacts":contacts,"bumps":party.state.arcade.bump_seq})
 check(joints==0,"actual Bounce jumps, dives, bumps and returns never separate joints",joints)
 check(drifts==0 and safety==teleports and teleports==int(party.state.arcade.ringout_seq),"only actual ring-out teleports reset the rig; launches never exhaust its moving-frame bound",{"drift":drifts,"teleport":teleports,"safety":safety,"ringouts":party.state.arcade.ringout_seq})
 check(transfers>0,"loose bodies receive bounded shared support momentum on genuine vertical changes",transfers)
 var report: Dictionary={"variant":variant,"seconds":seconds,"camera":camera_mode,"checks":checks,"failures":failures,"samples":samples,"joint_resets":joints,"safety_resets":safety,"teleport_resets":teleports,"drift_resets":drifts,"momentum_transfers":transfers,"ringouts":party.state.arcade.ringout_seq,"bumps":party.state.arcade.bump_seq,"launches":launches,"events":events,"peaks":peaks,"last":previous}
 FileAccess.open("res://../build/b88/ragdoll/bounce-"+variant+".json",FileAccess.WRITE).store_string(JSON.stringify(report,"  "))
 print("BOUNCE_RAG88_RESULT checks=",checks," failures=",failures," joints=",joints," safety=",safety," ringouts=",report.ringouts," launches=",launches.size())
 await clear();game=null;quit(int(failures>0))
