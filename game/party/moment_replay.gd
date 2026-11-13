extends Node3D
# Local visual-only footage; guest clips may add the authoritative scored ball
# endpoint to local rider poses. No live body, score or gameplay camera is
# rewound, and no recorded clip or rider bones cross the network.
const MAX_SECONDS:=6.0
const PLAYBACK_RATE:=.55
const LEAD_HOLD:=.35
const END_HOLD:=.65
var party: Node
var _frames: Array=[]
var _copies: Dictionary={}
var _props: Dictionary={}
var _hidden: Array=[]
var _camera: Camera3D
var _viewport: SubViewport
var _picture: SubViewportContainer
var _layer: CanvasLayer
var _time:=0.0
var _interval:=.14
var _duration:=0.0
var _playback_seconds:=0.0
var _actor:=""
var _kind:=""
var _coop: WeakRef
var _root_disabled:=false
var _own_root_lease:=false
var _focus: WeakRef

func active() -> bool:return is_instance_valid(_viewport) and not _frames.is_empty()

# ControllerUI must keep focus off the results behind this local modal. The
# pointer button remains usable; pad and keyboard dismissal is owned here.
func manages_pad_focus() -> bool:return true

func _hide_source(source: Node3D):
 _hidden.append({"node":weakref(source),"visible":source.visible});source.visible=false

func _visual_copy(source: Node3D) -> Node3D:
 var copy: Node3D=source.duplicate(0)
 add_child(copy);copy.top_level=false;copy.visible=true
 copy.physics_interpolation_mode=Node.PHYSICS_INTERPOLATION_MODE_OFF
 for child in [copy]+copy.find_children("*","Node",true,false):
  child.process_mode=Node.PROCESS_MODE_DISABLED
  if child is AnimationPlayer:child.stop()
  if child is SkeletonModifier3D:child.active=false
  if child is GeometryInstance3D:child.ignore_occlusion_culling=true
 return copy

func begin(clip: Dictionary):
 finish()
 var incoming: Variant=clip.get("frames",[])
 if not incoming is Array or incoming.size()<4 or not is_instance_valid(party):return
 for frame in incoming.slice(0,18):
  if not frame is Dictionary or not frame.get("riders") is Dictionary:return
  for sample in frame.riders.values():
   if not sample is Dictionary or not sample.get("transform") is Transform3D or not sample.transform.is_finite():return
 _frames=incoming.slice(0,18)
 _interval=clampf(float(clip.get("interval",.14)),.08,.3)
 _playback_seconds=minf(MAX_SECONDS-LEAD_HOLD-END_HOLD,(_frames.size()-1)*_interval/PLAYBACK_RATE)
 _duration=_playback_seconds+LEAD_HOLD+END_HOLD
 _actor=str(clip.get("actor",""));_kind=str(clip.get("kind",""));_time=0
 var riders: Dictionary=party._riders()
 for id in _frames[0].riders:
  var rider: Node3D=riders.get(id)
  if not is_instance_valid(rider):continue
  var source: Node3D=preload("res://party/moments.gd").visual_source(rider)
  if not is_instance_valid(source):continue
  _copies[id]=_visual_copy(source)
  _hide_source(rider)
 var toys: Node=party.get("_toybox")
 if is_instance_valid(toys):
  for path in _frames[0].get("props",{}):
   var body: Node3D=toys.get_node_or_null(NodePath(path))
   if not is_instance_valid(body):continue
   var copy:=Node3D.new();add_child(copy)
   for child in body.get_children():
    if child is Node3D and not child is CollisionShape3D and not child is CollisionObject3D:
     var model:=_visual_copy(child);model.reparent(copy,false);model.transform=child.transform
   _props[path]=copy;_hide_source(body)
 if _copies.is_empty():finish();return
 for child in party.get_children():
  if child is Node3D and child.get_script()==preload("res://party/participant_labels.gd"):_hide_source(child)
 var focused:=get_viewport().gui_get_focus_owner()
 _focus=weakref(focused) if focused else null
 if focused:focused.release_focus()
 _layer=CanvasLayer.new();_layer.layer=30;add_child(_layer)
 var cover:=ColorRect.new();cover.color=Color("071b17");cover.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT);_layer.add_child(cover)
 _picture=SubViewportContainer.new();_picture.stretch=true;_picture.mouse_filter=Control.MOUSE_FILTER_IGNORE;cover.add_child(_picture)
 _viewport=SubViewport.new();_viewport.world_3d=get_world_3d();_viewport.screen_space_aa=Viewport.SCREEN_SPACE_AA_FXAA;_viewport.render_target_update_mode=SubViewport.UPDATE_ALWAYS;_viewport.audio_listener_enable_3d=false;_picture.add_child(_viewport)
 _camera=Camera3D.new();_camera.fov=62;_camera.far=400;_viewport.add_child(_camera);_camera.make_current()
 var previous:=party.get_viewport().get_camera_3d()
 if previous:_camera.environment=previous.environment;_camera.attributes=previous.attributes
 var label:=Label.new();label.text="ROUND HIGHLIGHT  ·  "+str(clip.get("title","Great play"))+"  ·  "+party.participant_name(_actor);label.position=Vector2(24,14);label.add_theme_font_size_override("font_size",20);label.add_theme_color_override("font_color",Color("f4ce89"));label.set_anchors_preset(Control.PRESET_TOP_WIDE);label.offset_right=-24;label.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS;cover.add_child(label)
 var skip:=Button.new();skip.text="Skip highlight  ·  A / Enter";skip.add_theme_font_size_override("font_size",18);skip.focus_mode=Control.FOCUS_NONE;skip.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT);skip.offset_left=-350;skip.offset_right=-20;skip.offset_top=-54;skip.offset_bottom=-10;cover.add_child(skip);skip.pressed.connect(finish)
 var coop: Node=party.main.get("coop") if party.main else null
 if is_instance_valid(coop) and coop.has_method("set_party_replay"):
  _coop=weakref(coop);coop.set_party_replay(true)
 else:
  _root_disabled=party.get_viewport().disable_3d;_own_root_lease=true;party.get_viewport().disable_3d=true
 _process(0)

func _apply(copy: Node3D,a: Dictionary,b: Dictionary,blend: float):
 copy.global_transform=(a.transform as Transform3D).interpolate_with(b.transform,blend)
 var left: Dictionary=a.get("skeletons",{});var right: Dictionary=b.get("skeletons",{})
 for path in left:
  var sk:=copy.get_node_or_null(NodePath(path)) as Skeleton3D
  if sk==null:continue
  var first: Array=left[path];var second: Array=right.get(path,first)
  for index in mini(sk.get_bone_count(),mini(first.size(),second.size())):
   var pose: Transform3D=first[index].interpolate_with(second[index],blend)
   sk.set_bone_pose_position(index,pose.origin);sk.set_bone_pose_rotation(index,pose.basis.get_rotation_quaternion());sk.set_bone_pose_scale(index,pose.basis.get_scale())

func _process(dt: float):
 if not active():return
 if not is_instance_valid(party) or party.state.get("phase","")!="results" or is_instance_valid(party.panel):finish();return
 var view:=get_viewport().get_visible_rect().size
 preload("res://ui/viewport_pixels.gd").fit(_picture,Rect2(Vector2(0,58),Vector2(view.x,maxf(1,view.y-122))))
 var source:=party.get_viewport()
 _viewport.scaling_3d_scale=preload("res://ui/viewport_pixels.gd").cinematic_scale(source)
 _viewport.scaling_3d_mode=source.scaling_3d_mode if _viewport.scaling_3d_scale<1.0 else Viewport.SCALING_3D_MODE_BILINEAR
 _time+=dt
 if _time>=_duration:finish();return
 var sample:=clampf((_time-LEAD_HOLD)/maxf(.001,_playback_seconds),0,1)*float(_frames.size()-1)
 var index:=mini(int(sample),_frames.size()-2);var blend:=sample-index
 var left: Dictionary=_frames[index];var right: Dictionary=_frames[index+1]
 var center:=Vector3.ZERO;var count:=0
 for id in _copies:
  var a: Dictionary=left.riders.get(id,{});var b: Dictionary=right.riders.get(id,a)
  if a.is_empty() or b.is_empty():continue
  _apply(_copies[id],a,b,blend);center+=_copies[id].global_position;count+=1
 for path in _props:
  var a: Transform3D=left.get("props",{}).get(path,_props[path].global_transform)
  var b: Transform3D=right.get("props",{}).get(path,a)
  _props[path].global_transform=a.interpolate_with(b,blend)
 if count==0:finish();return
 center/=count
 if _copies.has(_actor):center=_copies[_actor].global_position
 # Keep the actual action large enough to read; an unrelated ball at midfield
 # or a trailing racer must not pull the camera away from the featured rider.
 if not _props.is_empty():
  var object: Node3D=_props.values()[0]
  if _kind=="goal":center=object.global_position
  elif center.distance_squared_to(object.global_position)<20*20:center=center.lerp(object.global_position,.2)
 _camera.global_position=center+Vector3(7,5.5,9)
 _camera.look_at(center+Vector3.UP,Vector3.UP)

func _input(event: InputEvent):
 if pad_input(event):get_viewport().set_input_as_handled()

func pad_input(event: InputEvent) -> bool:
 if not active() or not (event is InputEventKey or event is InputEventJoypadButton or event is InputEventJoypadMotion):return false
 var skip: bool=event is InputEventKey and event.pressed and not event.echo and event.keycode in [KEY_ENTER,KEY_SPACE,KEY_ESCAPE]
 if event is InputEventJoypadButton and event.pressed:
  var coop: Node=party.main.get("coop") if is_instance_valid(party) and party.main else null
  var owned: bool=coop!=null and (event.device==coop.host_device() or coop.members.any(func(member):return int(member.device)==event.device and not member.get("disconnected",false)))
  skip=owned and event.button_index in [JOY_BUTTON_A,JOY_BUTTON_B,JOY_BUTTON_START]
 # Returning without consuming an unowned A would let shared GUI bindings
 # activate Play again underneath the highlight. Navigation is modal too.
 Input.action_release("pause");Input.action_release("ui_accept")
 if skip:
  if is_instance_valid(party) and party.main and "_pause_escape_frame" in party.main:party.main._pause_escape_frame=Engine.get_process_frames()
  finish()
 return true

func finish():
 for entry in _hidden:
  var node: Node3D=entry.node.get_ref()
  if is_instance_valid(node):node.visible=entry.visible
 _hidden.clear()
 for copy in _copies.values()+_props.values():
  if is_instance_valid(copy):copy.queue_free()
 _copies.clear();_props.clear();_frames.clear()
 if _coop:
  var coop: Node=_coop.get_ref()
  if is_instance_valid(coop):coop.set_party_replay(false)
 _coop=null
 if _own_root_lease and is_instance_valid(party):party.get_viewport().disable_3d=_root_disabled
 _own_root_lease=false
 if is_instance_valid(_layer):_layer.queue_free()
 _layer=null;_viewport=null;_camera=null;_picture=null
 if _focus:
  var control: Control=_focus.get_ref()
  if is_instance_valid(control) and control.is_visible_in_tree():control.grab_focus.call_deferred()
 _focus=null
func _exit_tree():finish()
