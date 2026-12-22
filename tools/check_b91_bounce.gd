extends "res://../tools/check_b88_bounce_bump.gd"
# Real input/capsules, existing physical rigs and actual pooled audio. The old
# contact suite remains a scoring/return regression, not a synthetic mock.
const FEEL=preload("res://player/feel_prefs.gd")
var measurements: Dictionary={}

func release_inputs(actor: Node):
 for action in ["move_forward","move_back","move_left","move_right","jump","sprint"]:Input.action_release(actor._act(action))

func air_trial(actor: Node,brake: bool,steer_accel: float,steer:=false) -> Dictionary:
 release_inputs(actor);actor.reset_party_bounce();actor.parked=false;actor.party_locked=false;actor.knock_t=0
 actor.party_stats.bounce_bump=brake;actor.party_stats.bounce_steer_accel=steer_accel
 actor.global_position=game.pads[0].at+Vector3.UP*25;actor.rotation=Vector3.ZERO
 var target: Vector3=party._arena_camera.walk_direction(Vector2.RIGHT).normalized()
 var initial: Vector3=-target*10.5 if steer else Vector3(0,0,-10.5)
 actor.speed=10.5;actor.velocity=initial;actor._bounce_horizontal=Vector2(initial.x,initial.z);actor._bounce_air_control=true
 var start: Vector3=actor.global_position
 if steer:Input.action_press(actor._act("move_right"))
 for i in (18 if steer else 24):
  await physics_frame
  actor._drive(1.0/60.0)
 var velocity: Vector3=actor.velocity
 release_inputs(actor)
 return {"speed":actor.speed,"horizontal":Vector2(velocity.x,velocity.z).length(),"vertical":velocity.y,"travel":Vector2(actor.position.x-start.x,actor.position.z-start.z).length(),"toward":Vector3(velocity.x,0,velocity.z).dot(target)}

func extra_cases():
 check(party.start_round("platform_climb","unity",{"format":"practice","arena_camera":"shared","participants":[{"type":"human","id":"1"},{"type":"human","id":"local2"}]}),"feedback arena starts")
 freeze();party.state.phase="playing";party._clock=10;party.state.elapsed=10;party._prepare();freeze();game=party._game_module()
 var a: Node3D=main.me();var b: Node3D=main.players.get_node("local2")
 for actor in [a,b]:
  actor._build_visual();game.prepare_rider(actor,party.state.roster[party._id(actor)])
  load("res://party/physical_ragdoll.gd").sync(actor)
  actor.party_locked=false;actor.parked=false
 b.position=game.pads[1].at+Vector3.UP*15
 measurements.previous_release=await air_trial(a,false,17)
 measurements.current_release=await air_trial(a,true,28)
 check(measurements.previous_release.horizontal>9 and measurements.current_release.horizontal<.1,"releasing input brakes a real airborne Bounce capsule within 0.4 seconds",measurements)
 check(measurements.current_release.travel<measurements.previous_release.travel*.6,"release leaves room to line up the next pad or collision",measurements)
 check(absf(measurements.current_release.vertical-measurements.previous_release.vertical)<.001,"air braking leaves gravity and vertical launch motion unchanged")
 measurements.previous_turn=await air_trial(a,true,17,true)
 measurements.current_turn=await air_trial(a,true,28,true)
 check(measurements.current_turn.toward>measurements.previous_turn.toward+2,"ordinary shared-view directional input redirects the same airborne capsule sooner",measurements)
 a.party_stats.bounce_bump=false
 check(not a.party_stats.bounce_bump and measurements.previous_release.horizontal>9,"non-Bounce airborne movement retains its existing launch momentum")
 a.party_stats.bounce_bump=true
 var pose: Node=load("res://party/physical_ragdoll.gd").find_pose(a)
 a.reset_party_bounce();a.position=game.pads[0].at+Vector3(20,-2,0);a.velocity=Vector3(4,-10,0)
 var before_at:=a.position;var before_velocity: Vector3=a.velocity;var before_points: int=party.state.roster["1"].points
 game._bumps.reset();clock_step(.02)
 check(pose.state=="fall" and pose.bodies.size()==11,"crossing the edge loosens the existing eleven-body physical rider")
 check(a.position==before_at and a.velocity==before_velocity and party.state.roster["1"].points==before_points and not a.party_locked,"fall presentation changes no capsule momentum, points or control")
 var initial_elapsed: float=pose.elapsed;pose.elapsed=.2;clock_step(.02)
 check(pose.elapsed==.2,"the same fall cannot restart the ragdoll every host tick",initial_elapsed)
 var impact: Node=game._impact;var count:=impact.get_child_count()
 a.position.y=game.floor_y-8;clock_step(.1)
 check(a.position.y>game.floor_y and pose.state=="upright" and not party.state.roster["1"].bounce_falling,"the immediate protected return clears the falling pose and marker")
 check(impact.slots.any(func(slot):return slot.root.visible and slot.fall) and party.state.arcade.ringout_direction[1]<0,"one confirmed fall leaves a downward team-colored burst at the edge")
 var observed: int=impact.cursor;game.sync_visuals();game.sync_visuals()
 check(impact.cursor==observed,"repeated snapshots cannot repeat a ring-out burst")
 for i in 20:impact.burst(game.pads[0].at,Vector3.RIGHT,Color.WHITE,i%2==0)
 check(impact.get_child_count()==count and count==3 and impact.slots.all(func(slot):return slot.root.get_child_count()==6),"dense contacts reuse exactly three bursts and eighteen meshes")
 impact._process(1)
 check(not impact.is_processing() and impact.slots.all(func(slot):return not slot.root.visible),"every burst expires and the idle helper stops processing")
 FEEL.set_reduce_motion(true);impact.burst(game.pads[0].at,Vector3.DOWN,Color.WHITE,true)
 var calm: Dictionary=impact.slots[(impact.cursor+2)%3];var calm_transform: Transform3D=calm.pieces[0].transform
 impact._process(.15)
 check(calm.pieces[0].transform==calm_transform and calm.pieces.slice(1).all(func(piece):return not piece.visible),"Reduced Motion uses a stationary fading ring with no flying streaks")
 FEEL.set_reduce_motion(false)
 audio_cases()
 # Reliable fall presentation must also be safe on a non-owning replica.
 a.set_multiplayer_authority(999);a.velocity=Vector3(0,-10,0);before_at=a.position;before_velocity=a.velocity
 party.apply_effect("1","bounce_fall",a.position,Vector2.RIGHT,"")
 check(pose.state=="fall" and a.position==before_at and a.velocity==before_velocity,"remote fall effect animates the real rig without simulating its capsule")
 party.apply_effect("1","rescue",Vector3.ZERO,Vector2.ZERO,"")
 check(pose.state=="upright" and a.position==before_at and a.velocity==before_velocity,"remote return clears presentation while the owning peer retains movement authority")
 a.set_multiplayer_authority(1);a.reset_party_bounce()
 party.stop_round();await frames(3)
 check(not is_instance_valid(impact) and a.party_stats.is_empty(),"round exit frees the complete effect pool and restores ordinary movement")

func audio_cases():
 var observer: Node=load("res://party/audio.gd").new();observer.party=party;party.add_child(observer);observer.set_process(false)
 var au: Node=root.get_node("Audio")
 for voice in au._pool2d+au._pool3d:voice.stop()
 var ids: Array=party.state.roster.keys()
 observer.observe(party.state,ids)
 party.state.arcade.bump_seq+=1;party.state.arcade.ringout_seq+=1;party.state.arcade.ringout_fall=true;party.state.arcade.landing_seq+=1
 var cues: Array=observer.observe(party.state,ids)
 check(cues==["party_fall","party_bump"],"a simultaneous landing cannot mask the actual collision and fall cues",cues)
 check(observer.observe(party.state,ids).is_empty(),"unchanged authoritative counters are silent")
 party.state.arcade.bump_seq+=1;party.state.arcade.ringout_seq+=1
 observer._process(0)
 var voices: Array=au._pool2d.filter(func(voice):return voice.playing and voice.get_meta("event_name","") in ["party_bump","party_fall"])
 check(voices.size()==2 and au._pool3d.all(func(voice):return not voice.playing),"actual bump and fall use pooled listener voices, independent of camera distance",voices.size())
 check(voices.all(func(voice):return voice.volume_db>=3 and voice.stream.get_length()<.5),"both distinct authored sounds are brief and clearly above their former quiet mix")
 var played: Array=au.played.duplicate();party.state.arcade.ringout_seq+=1;party.state.arcade.ringout_fall=false;observer._process(0)
 check(au.played==played,"a voluntary Return cannot announce a false fall")
 for i in 20:party.state.arcade.bump_seq+=1;observer._process(0)
 check(au._pool2d.size()==4 and au._pool3d.size()==6,"repeated events keep the existing finite audio pool")
 for voice in au._pool2d+au._pool3d:voice.stop();voice.stream=null
 observer.free()

func run():
 # The sound regression plays the actual listener pool. Disabling Audio
 # also disables those players and makes both events reuse a paused voice.
 for node in root.get_children():
  if node.name!="Audio":node.process_mode=Node.PROCESS_MODE_DISABLED
 FEEL.set_reduce_motion(false);FEEL.set_first_person(false);FEEL.set_sprint_toggle(false)
 fixture=load("res://../tools/party_bots_fixture.gd");await setup(2);party.name="Party"
 await controlled_cases("unity")
 await extra_cases()
 await clear();game=null
 var out:="res://../build/checks/b91-bounce.json"
 FileAccess.open(out,FileAccess.WRITE).store_string(JSON.stringify({"checks":checks,"failures":failures,"measurements":measurements,"evidence":evidence},"  "))
 print("BOUNCE91_RESULT checks=",checks," failures=",failures," measurements=",JSON.stringify(measurements));quit(int(failures>0))
