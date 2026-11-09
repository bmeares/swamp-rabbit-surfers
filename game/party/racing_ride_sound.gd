extends Node
# Short motion cues, owned by the local rider's race-pose lease. At most two
# voices across a couch; no remote/bot chorus, file generation or music changes.
const RATE:=11025
static var _clips: Dictionary={}
static var _voices: Array[WeakRef]=[]
var voice: AudioStreamPlayer
var played: Dictionary={"brake":0,"scrub":0,"lift":0,"land":0}
var _cooldown:=0.0
var _last:=Vector3.INF
var _heading:=0.0
var _air:=false
var _fall:=0.0
var _braking:=false
var _corner_time:=0.0
static func clip(kind: String) -> AudioStreamWAV:
 if _clips.has(kind):return _clips[kind]
 var duration:=.24 if kind in ["brake","scrub"] else .18
 var data:=PackedByteArray();data.resize(roundi(duration*RATE)*2)
 var rng:=RandomNumberGenerator.new();rng.seed=18831+kind.hash()
 var low:=0.0;var phase:=0.0
 for i in data.size()/2:
  var t:=float(i)/RATE;var fraction:=t/duration;var noise:=rng.randf_range(-1,1)
  low=lerpf(low,noise,.18)
  var envelope:=pow(sin(PI*fraction),1.3)
  var sample:=0.0
  if kind=="land":
   phase+=TAU*lerpf(105.0,48.0,fraction)/RATE
   sample=(sin(phase)*.50+low*.30)*envelope*exp(-fraction*2.8)
  elif kind=="lift":sample=(noise-low)*envelope*.20
  else:
   phase+=TAU*lerpf(670.0,330.0,fraction)/RATE
   sample=((noise-low)*.35+sin(phase)*.075)*envelope
  data.encode_s16(i*2,roundi(clampf(sample,-.6,.6)*32767))
 var stream:=AudioStreamWAV.new();stream.format=AudioStreamWAV.FORMAT_16_BITS;stream.mix_rate=RATE;stream.stereo=false;stream.data=data;_clips[kind]=stream
 return stream
func _cue(kind: String,rider: Node3D,strength:=1.0):
 _voices=_voices.filter(func(ref):return is_instance_valid(ref.get_ref()))
 var active:=0
 for ref: WeakRef in _voices:
  if ref.get_ref().playing:active+=1
 if active>=2 or (is_instance_valid(voice) and voice.playing):return
 if not is_instance_valid(voice):
  # Owned feedback belongs at the listener, including when a Shared camera
  # rises above the pack. World-distance attenuation must not mute controls.
  voice=AudioStreamPlayer.new();voice.name="BoundedRaceMotionCue";voice.bus="SFX";rider.add_child(voice);_voices.append(weakref(voice))
 voice.stream=clip(kind);voice.volume_db=-20.0+linear_to_db(clampf(strength,.2,1));voice.pitch_scale=.92 if str(rider.party_stats.get("race_vehicle","")) in ["cart","cargo_bike","trishaw"] else 1.08 if rider.mode in ["skates","scooter"] else 1.0
 voice.play();played[kind]+=1
func sync(dt: float,game: RefCounted,rider: Node3D):
 if rider.get_meta("party_bot",false) or not rider.is_multiplayer_authority():return
 var moving: bool=game.party.state.get("phase","")=="playing" and not game.party.state.get("circuit_paused",false) and not get_tree().paused
 if not moving:
  if is_instance_valid(voice):voice.stop()
  _last=Vector3.INF;_air=false;_fall=0;_braking=false;_corner_time=0;return
 dt=clampf(dt,.001,.1);_cooldown=maxf(0,_cooldown-dt)
 var floor_y: float=game.surface_y(Vector2(rider.global_position.x,rider.global_position.z))
 var above:=rider.global_position.y-floor_y if is_finite(floor_y) else 0.0
 var airborne: bool=above>.5 or rider.velocity.y>1.0 or (_air and above>.14)
 var actual_speed:=0.0;var yaw:=0.0
 if _last.is_finite():
  actual_speed=Vector2(rider.global_position.x-_last.x,rider.global_position.z-_last.z).length()/dt
  yaw=wrapf(rider.rotation.y-_heading,-PI,PI)/dt
 var genuine:=actual_speed<42.0 and actual_speed>.5
 var braking: bool=genuine and not airborne and rider.throttle<-.1 and absf(rider.speed)>4.5
 if genuine and _cooldown<=0:
  if airborne and not _air:_cue("lift",rider,.6);_cooldown=.18
  elif not airborne and _air and _fall<-2.5:_cue("land",rider,clampf(-_fall/11.0,.3,.85));_cooldown=.45
  elif braking and not _braking:_cue("brake",rider,.75);_cooldown=.7
  elif _corner_time>.18:_cue("scrub",rider,.45);_cooldown=1.5;_corner_time=0
 _corner_time=_corner_time+dt if genuine and not airborne and absf(yaw)*actual_speed>13.0 else maxf(0,_corner_time-dt*3)
 _fall=minf(_fall,rider.velocity.y) if airborne else 0.0
 _last=rider.global_position;_heading=rider.rotation.y;_air=airborne;_braking=braking
func finish():
 if is_instance_valid(voice):voice.stop();voice.queue_free()
 voice=null
func _exit_tree():finish()
