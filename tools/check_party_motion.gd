extends SceneTree
# Real imported rider rig, movement and collision cue; no simulated mesh stand-in.
var fails:=0
class CueRecorder extends Node:
 var cues: Array=[]
 func play_event(cue: String, _at=null, _db=0.0, _pitch=1.0): cues.append(cue)
func ok(value: bool, label: String):
 print("PARTY_MOTION ","PASS " if value else "FAIL ",label)
 if not value: fails+=1
func _initialize(): call_deferred("run")
func run():
 for node in root.get_children(): node.process_mode=Node.PROCESS_MODE_DISABLED
 var old_audio: Node=root.get_node_or_null("Audio")
 if old_audio: root.remove_child(old_audio)
 var audio:=CueRecorder.new()
 audio.name="Audio"
 root.add_child(audio)
 var floor:=StaticBody3D.new()
 var collider:=CollisionShape3D.new()
 collider.shape=WorldBoundaryShape3D.new()
 floor.add_child(collider)
 root.add_child(floor)
 var rider: Node3D=load("res://player/player.gd").new()
 rider.name="1"
 root.add_child(rider)
 rider.set_physics_process(false)
 rider.set_process(false)
 rider.mode="walk"
 rider.allowed=["walk","bike","skates"]
 rider.party_stats={"vehicles":true,"selected_vehicle":"skates","hops":2}
 rider.party_locked=false
 ok(rider.select_vehicle("skates") and rider.mode=="skates","team chooser mounts its chosen wheel")
 ok(not rider.select_vehicle("ebike") and not rider.select_vehicle("bike"),"exploration unlocks cannot bypass the chosen match vehicle")
 rider.free_play=true
 ok(not rider.select_vehicle("plane"),"team chooser cannot launch an exploration plane")
 rider.party_locked=true
 ok(not rider.select_vehicle("walk"),"countdown and results lock vehicle selection")
 rider.party_locked=false
 rider.mode="walk"
 rider.dive(Vector2(0,-30))
 # 2.56.0 (348e3bd) lengthened the dive from 1.05 s to player.DIVE_DURATION (1.65 s) with a landing slide; the
 # travel bound scales with that (measured 15.0 m from a 13 m/s push), still far below an unbounded slide.
 ok(is_equal_approx(rider._dive_t,rider.DIVE_DURATION) and rider._dive_push.length()<=13.01 and rider.velocity.y>=4.19,"dive starts a bounded forward hop")
 var before: Vector3=rider.position
 for step in ceili((rider.DIVE_DURATION+.1)*60): rider._drive(1.0/60.0)
 ok(rider.position.z<before.z-2.0 and rider.position.z>before.z-16.5 and is_zero_approx(rider._dive_t),"dive carries the rider forward and expires without runaway momentum")
 rider.knock(Vector2.RIGHT*5)
 ok(audio.cues==["party_bump"],"collision emits one bonk cue without the old fall chime")
 var pose: Node=rider.get_node("PartyBonkPose")
 pose.set_process(false)
 ok(is_equal_approx(pose.duration,rider.KNOCK_DUR) and not rider.visual.visible,"real imported rig stays hidden for full knock recovery")
 var captured: Array=[]
 for skeleton: Skeleton3D in pose.skeletons:
  captured.append(skeleton.get_bone_pose_rotation(0))
 pose._process(.45)
 rider._follow_cam(.016)
 ok(not rider.visual.visible and pose.copy.visible,"camera cannot reveal a second rider during ragdoll")
 # 2.56.0: the bonk is the physical ragdoll (party/physical_ragdoll.gd), not a rotated kinematic copy. This fixture
 # never runs the rider's physics tick (which drives the rig), so body placement is not meaningful here; the bounded
 # tumble under real ticks is asserted by check_b88_ragdoll ("... retains one bounded physical rig ...").
 ok(pose.state=="bonk" and pose==preload("res://party/physical_ragdoll.gd").find_pose(rider) and pose.bodies.size()==11,"knock reuses the one eleven-body physical rig in its bonk state")
 pose._process(rider.KNOCK_DUR-.451)
 var recovered:=true
 for index in pose.skeletons.size():
  recovered=recovered and pose.skeletons[index].get_bone_pose_rotation(0).is_equal_approx(captured[index])
 ok(recovered,"real rig returns to its captured skeleton pose")
 pose.finish()
 ok(rider.visual.visible and not pose.copy.visible and rider.get_node_or_null("PartyBonkPose")==null,"recovery restores one mesh and releases pose ownership")
 rider.knock_t=0.0
 rider.set_multiplayer_authority(2)
 var remote_velocity: Vector3=rider.velocity
 rider.dive(Vector2(0,-10))
 rider._physics_process_body(.275)
 ok(rider.velocity==remote_velocity and rider._dive_t>0.0 and rider.get_node_or_null("PartyDivePose")!=null and not rider.visual.visible,"remote dive shows the gesture without changing peer-owned movement")
 rider._physics_process_body(rider.DIVE_DURATION-.275+.1) # past the 2.56.0 dive length
 var remote_pose: Node=rider.get_node_or_null("PartyDivePose")
 if remote_pose: remote_pose._process(rider.DIVE_DURATION)
 ok(is_zero_approx(rider._dive_t),"remote dive gesture expires")
 rider.set_multiplayer_authority(1)
 rider.knock_t=0.0
 rider.mode="walk"
 rider.speed=0.0
 rider.velocity=Vector3.ZERO
 rider.rotation=Vector3.ZERO
 var feel=load("res://player/feel_prefs.gd")
 feel.set_first_person(true)
 before=rider.position
 Input.action_press("move_right")
 for step in 20: rider._drive(1.0/60.0)
 Input.action_release("move_right")
 ok(rider.position.x>before.x+.2 and absf(rider.rotation.y)<.01,"first-person right movement strafes without turning the player")
 feel.set_first_person(false)
 rider.free()
 floor.free()
 audio.free()
 if old_audio: old_audio.free()
 print("PARTY_MOTION failures=",fails)
 quit(1 if fails else 0)
