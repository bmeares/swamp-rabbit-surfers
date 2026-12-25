extends SceneTree
var checks:=0
var failures:=0
class FallRider extends Node3D:
 var knock_t:=0.0
func ok(on: bool, detail: String):
 checks+=1
 if not on: failures+=1
 print("TOY_AUDIO ","PASS " if on else "FAIL ",detail)
func _initialize(): call_deferred("run")
func run():
 for child in root.get_children(): child.process_mode=Node.PROCESS_MODE_DISABLED
 var audio: Node=root.get_node("Audio")
 var shot_paths: Dictionary={}
 for weapon in ["foam","paint","pickleball"]:
  var voice: Node=audio.play_toy_shot(weapon,Vector3.ZERO)
  shot_paths[voice.stream.resource_path]=true
  ok(voice.bus=="SFX" and voice.pitch_scale==1.0 and voice.volume_db<=-2.0,"soft toy shot respects SFX slider without pitch-only reuse: "+weapon)
 ok(shot_paths.size()==3,"each toy uses a distinct synthesized sound")
 var fall:=FallRider.new(); root.add_child(fall)
 ok(audio.rider_fall(fall,5.0)==null,"ordinary hop landing has no quick-fall cue")
 fall.knock_t=1.0
 ok(audio.rider_fall(fall,12.0)==null,"bonk landing has no actual-fall cue")
 fall.knock_t=0.0
 ok(audio.rider_fall(fall,12.0)!=null,"hard actual landing gets quick-fall cue")
 ok(audio.rider_fall(fall,12.0)==null,"fall cue debounces per rider")
 fall.set_meta("fall_sound_at",-1000.0)
 ok(audio.rider_fall(fall,0.0,true)!=null,"real traffic tumble gets quick-fall cue")
 fall.free()
 var toys=load("res://toys/freeplay_toys.gd").new()
 toys.inventory={"1":{"item":"bubble"},"remote":{"item":"confetti"}}
 ok(toys.pickup_cue(["1"]),"local Free Play pickup confirms collection")
 ok(not toys.pickup_cue(["1"]),"held or repeated inventory snapshots remain quiet")
 toys.inventory["1"].item=""; toys.pickup_cue(["1"])
 toys.inventory["1"].item="spring"
 ok(toys.pickup_cue(["1"]),"new pickup after use confirms again")
 ok(not toys.pickup_cue(["1"]),"remote player's inventory never produces a local pickup cue")
 toys.free()
 var spec={"mode":"longboard","speed":6.0,"top":11.0,"throttle":1.0,"floor":true,"surface":"brick","sprinting":false,"stamina":1.0}
 var roll: Dictionary=audio.rider_state(spec)
 ok(roll.tire=="tire_brick" and not roll.pedal and roll.step=="","longboard rolls instead of footsteps or chain")
 spec.mode="bmx"
 var pedal: Dictionary=audio.rider_state(spec)
 ok(pedal.pedal and pedal.cadence>0,"BMX has pedal cadence")
 spec.floor=false
 ok(audio.rider_state(spec).tire=="" and not audio.rider_state(spec).pedal,"airborne BMX wheels remain silent")
 print("TOY_AUDIO_CHECK ","PASS" if failures==0 else "FAIL"," ",checks," checks")
 quit(0 if failures==0 else 1)
