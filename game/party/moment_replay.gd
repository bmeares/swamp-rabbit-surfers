extends Node3D
# A short, local visual replay. No physics body, input or saved camera is modified.
var party: Node
var _frames: Array=[]
var _copies: Dictionary={}
var _hidden: Array=[]
var _previous: WeakRef
var _camera: Camera3D
var _layer: CanvasLayer
var _time:=0.0
var _interval:=.14
var _duration:=0.0
var _actor:=""
func _init(): process_priority=250
func begin(clip: Dictionary):
 finish()
 var incoming: Variant=clip.get("frames",[])
 if not incoming is Array or incoming.size()<4: return
 for frame in incoming.slice(0,18):
  if not frame is Dictionary: _frames.clear(); return
  var poses: Dictionary={}
  for id in frame.keys().slice(0,6):
   var pose: Variant=frame[id]
   if not pose is Array or pose.size()!=4: _frames.clear(); return
   for value in pose:
    if not (value is float or value is int) or not is_finite(float(value)): _frames.clear(); return
   poses[str(id)]=pose.duplicate()
  _frames.append(poses)
 var interval: Variant=clip.get("interval",.14)
 _interval=clampf(float(interval),.08,.3) if (interval is float or interval is int) and is_finite(float(interval)) else .14
 _duration=minf(2.4,(_frames.size()-1)*_interval)
 _actor=str(clip.get("actor","")); _time=0
 var previous: Camera3D=party.get_viewport().get_camera_3d()
 _previous=weakref(previous) if previous else null
 for id in party._riders():
  var rider: Node3D=party._riders()[id]
  var source: Node3D=rider.get("visual")
  if not is_instance_valid(source) or not _frames[0].has(id): continue
  var root:=Node3D.new(); add_child(root)
  var copy: Node3D=source.duplicate(0)
  root.add_child(copy); copy.visible=true
  for child in copy.find_children("*","AnimationPlayer",true,false): child.stop()
  copy.process_mode=Node.PROCESS_MODE_DISABLED
  _copies[id]=root
  _hidden.append({"node":weakref(rider),"visible":rider.visible}); rider.visible=false
 _camera=Camera3D.new(); _camera.fov=58; _camera.far=3000; add_child(_camera)
 if previous: _camera.environment=previous.environment
 _layer=CanvasLayer.new(); _layer.layer=30; add_child(_layer)
 var panel:=PanelContainer.new(); panel.position=Vector2(20,20); _layer.add_child(panel)
 var label:=Label.new(); label.text="↶ REPLAY · "+str(clip.get("title","Party Moment"))+" · "+party.participant_name(_actor)
 label.add_theme_font_size_override("font_size",20); panel.add_child(label)
 _process(0)
func _process(dt: float):
 if not is_instance_valid(_camera): return
 if not is_instance_valid(party) or party.state.get("phase","")!="results": finish(); return
 _time+=dt
 if _time>=_duration: finish(); return
 var sample:=minf(_time/_interval,float(_frames.size()-1))
 var index:=mini(int(sample),_frames.size()-2); var mix:=sample-index
 var center:=Vector3.ZERO; var count:=0
 for id in _copies:
  var a: Array=_frames[index].get(id,[]); var b: Array=_frames[index+1].get(id,a)
  if a.size()!=4 or b.size()!=4: continue
  var copy: Node3D=_copies[id]
  copy.position=Vector3(a[0],a[1],a[2]).lerp(Vector3(b[0],b[1],b[2]),mix)
  copy.rotation.y=lerp_angle(float(a[3]),float(b[3]),mix)
  center+=copy.position; count+=1
 if count==0: finish(); return
 center/=count
 if _copies.has(_actor): center=center.lerp(_copies[_actor].position,.7)
 var at:=center+Vector3(9,7,11)
 _camera.global_position=at
 _camera.look_at(center+Vector3.UP,Vector3.UP); _camera.make_current()
func finish():
 for entry in _hidden:
  var node=entry.node.get_ref()
  if is_instance_valid(node): node.visible=entry.visible
 _hidden.clear()
 for copy in _copies.values(): if is_instance_valid(copy): copy.queue_free()
 _copies.clear(); _frames.clear()
 if is_instance_valid(_camera): _camera.queue_free()
 _camera=null
 if _previous:
  var previous=_previous.get_ref()
  if is_instance_valid(previous): previous.make_current()
 _previous=null
 if is_instance_valid(_layer): _layer.queue_free()
 _layer=null
func _exit_tree(): finish()
