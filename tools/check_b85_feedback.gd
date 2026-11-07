extends "res://../tools/check_b81_party_ui.gd"
# Timing, physical recovery, real wrist-follow props, and bounded semantic audio.
func check(value: bool,label: String,detail: Variant=""):
 checks+=1;print("FEEDBACK85 ","PASS " if value else "FAIL ",label," "+str(detail) if not value else "")
 if not value:failures+=1
func audio_state(round_id:=1) -> Dictionary:
 return {"round":round_id,"kind":"greenville_race","phase":"playing","remaining":90.0,"countdown":0.0,"circuit_paused":false,"roster":{"1":{"ring":1,"points":0,"item":"","weapon":"foam"}},"racing":{"event_seq":0,"events":[]}}
func push_event(state: Dictionary,kind: String):
 state.racing.event_seq+=1;state.racing.events.append({"seq":state.racing.event_seq,"kind":kind,"rider":"1"})
 while state.racing.events.size()>8:state.racing.events.pop_front()
func run():
 for node in root.get_children():node.process_mode=Node.PROCESS_MODE_DISABLED
 fixture=load("res://../tools/party_bots_fixture.gd");await setup(2)
 var crew: Array=[{"type":"human","id":"1"},{"type":"human","id":"local2"}]
 check(party.start_round("platform_climb","unity",{"format":"practice","participants":crew}),"real Bounce round starts");freeze();party._prepare();await frames()
 var module: RefCounted=party._game_module();var rider: CharacterBody3D=main.me()
 check(is_equal_approx(party.state.remaining,90.0),"Bounce authored duration is exactly ninety seconds")
 party.state.phase="playing";party.state.roster["1"].points=200;party.state.roster["local2"].points=100
 check(not module.finished(),"even very high scores cannot end Bounce early")
 party._physics_process(.01);freeze()
 check(party.state.phase=="playing" and party.state.remaining>89.0,"production flow keeps playing after former target of twenty-four")
 var toy: Node3D=rider.get_node("PartyToy");toy.set_process(false)
 toy._process(0.0)
 var hand: int=rider.rider_skel.find_bone("hand.R")
 var wrist: Vector3=(rider.rider_skel.global_transform*rider.rider_skel.get_bone_global_pose(hand)).origin
 check(toy.visible and toy.global_position.distance_to(wrist)<.3,"real toy grip stays close to animated wrist")
 rider.velocity=Vector3(0,11,0);party.apply_effect("1","hit",Vector3.ZERO,Vector2(10,0),"")
 var pose: Node=rider.get_node("PartyBonkPose");pose.set_process(false);toy._process(0)
 check(is_equal_approx(pose.duration,.45) and rider.knock_t<=.42,"hit visual and control stun last under half a second")
 check(rider.velocity.y>=11 and rider._knock_vel.length()<=4.01,"hit preserves upward velocity and bounds horizontal shove")
 check(not toy.visible,"foam toy hides during floppy visual replacement")
 pose._process(.46);toy._process(0)
 check(rider.get_node_or_null("PartyBonkPose")==null and toy.visible and rider.visual.visible,"hit recovery immediately restores original rig and toy")
 rider.knock_t=0;rider.dive(Vector2(2,0));toy._process(0)
 check(rider.get_node_or_null("PartyDivePose")!=null and not toy.visible,"foam toy also hides during dive pose")
 rider.get_node("PartyDivePose").finish();rider._dive_t=0;toy._process(0)
 check(toy.visible,"foam toy returns after dive")
 party.state.remaining=.02;party._physics_process(.01);freeze()
 check(party.state.phase=="playing","high-scoring Bounce remains live until timer expires")
 party._physics_process(.02);freeze()
 check(party.state.phase=="results","production timer ends Bounce and calculates result")
 party.stop_round();await frames(1)
 var sound: Node=load("res://party/audio.gd").new();var state:=audio_state()
 check(sound.observe(state,["1"]).is_empty(),"late race join does not replay event history")
 var mappings: Dictionary={"pickup":"party_pickup","boost":"party_ring","hit":"party_bump","tag":"party_tag","confetti":"party_pop","guard":"party_pickup","bounce":"party_pop","recover":"party_trail_penalty","lap":"party_ring","finish":"party_finish"}
 for kind: String in mappings:
  push_event(state,kind)
  check(sound.observe(state,["1"])==[mappings[kind]],"semantic racing cue "+kind)
  check(sound.observe(state,["1"]).is_empty(),"identical "+kind+" snapshot is silent")
 check(state.racing.events.size()==8 and state.racing.events[0].seq==3,"real bounded eight-event ring wraps without counter reset")
 for index in 24:
  push_event(state,"boost")
  check(sound.observe(state,["1"])==["party_ring"],"wrapped event remains observable "+str(index))
 state.roster["1"].ring+=1
 check(sound.observe(state,["1"]).is_empty(),"raw race gate counter does not create duplicate ring cues")
 state.circuit_paused=true;push_event(state,"finish")
 check(sound.observe(state,["1"]).is_empty(),"paused race consumes semantic event silently")
 state.circuit_paused=false
 check(sound.observe(state,["1"]).is_empty(),"resume cannot replay a paused finish")
 var joiner: Node=load("res://party/audio.gd").new()
 check(joiner.observe(state,["1"]).is_empty(),"new observer ignores wrapped history")
 joiner.free()
 state=audio_state(2);push_event(state,"boost")
 check(sound.observe(state,["1"]).is_empty(),"new round resets event history without stale sounds")
 push_event(state,"lap")
 check(sound.observe(state,["1"])==["party_ring"],"new-round counter restarts safely")
 push_event(state,"pickup");push_event(state,"boost");push_event(state,"finish")
 check(sound.observe(state,["1"])==["party_finish","party_pickup"],"mixed pickup, boost and finish buffer keeps finish within two-cue limit")
 check(sound.observe(state,["1"]).is_empty(),"mixed prioritized buffer remains idempotent")
 state.racing.event_seq=999999;state.racing.events=[];sound.previous=sound._cue_snapshot(state)
 state.racing.event_seq=0;state.racing.events=[{"seq":999999,"kind":"pickup"},{"seq":0,"kind":"boost"}]
 check(sound.observe(state,["1"])==["party_ring"],"million-event sequence wrap emits only the new cue")
 check(sound.observe(state,["1"]).is_empty(),"sequence-wrapped snapshot is idempotent")
 state.phase="results";state.cup_complete=true
 check(sound.observe(state,["1"])==["party_cup"],"racing finale emits one prioritized Cup cue")
 check(sound.observe(state,["1"]).is_empty(),"final racing result is idempotent")
 check(sound.previous.racing.keys()==["event_seq"],"cue history copies no race route or event ledger")
 sound.free();await clear()
 var audio: Node=root.get_node("Audio")
 for voice in audio._pool2d+audio._pool3d:voice.stop();voice.stream=null
 for voice in audio.music.sp:voice.stop();voice.stream=null
 await create_timer(.15).timeout # Drain Dummy's audio thread after freeing playback.
 print("FEEDBACK85_RESULT checks=",checks," failures=",failures);quit(1 if failures else 0)
