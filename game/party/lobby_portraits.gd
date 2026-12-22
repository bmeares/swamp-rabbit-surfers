extends Node
# Render a short idle strip once, then animate the cached textures. Six crew
# cards share one transient renderer, with no continuous 3D viewport cost.
const PLAYER=preload("res://player/player.gd")
static var cache: Dictionary={}
var queue: Array=[]
var busy:=false
var rendered:=0
var targets: Dictionary={}
var _clock:=0.0
var _frame:=-1
const FRAMES:=8
func request(target: TextureRect, look: Dictionary, full_body:=false):
 var normalized:=PLAYER.normalize(look)
 var key:=JSON.stringify(normalized)+("/full" if full_body else "/head")
 targets[target.get_instance_id()]={"target":weakref(target),"key":key}
 if target.get_meta("portrait_key","")==key: return
 target.set_meta("portrait_key",key)
 if cache.has(key): target.texture=cache[key][0]; return
 if DisplayServer.get_name()=="headless": return
 queue.append({"target":weakref(target),"key":key,"look":normalized,"full":full_body})
func _process(dt: float):
 _clock+=dt
 var calm: bool=preload("res://player/feel_prefs.gd").reduce_motion()
 var frame:=0 if calm else int(_clock*4)%FRAMES
 if frame!=_frame:
  _frame=frame
  for id in targets.keys():
   var job: Dictionary=targets[id];var target: TextureRect=job.target.get_ref()
   if not is_instance_valid(target):targets.erase(id);continue
   if target.is_visible_in_tree() and cache.has(job.key):target.texture=cache[job.key][frame%cache[job.key].size()]
 if not busy and not queue.is_empty(): _render(queue.pop_front())
func _render(job: Dictionary):
 var target: TextureRect=job.target.get_ref()
 if not is_instance_valid(target) or target.get_meta("portrait_key","")!=job.key: return
 busy=true
 # Deferred until after staging is visible; cold wardrobe resources never block opening Party.
 await get_tree().process_frame
 if not is_inside_tree() or is_queued_for_deletion(): return
 var viewport:=SubViewport.new()
 viewport.name="PortraitRenderer"
 viewport.size=Vector2i(352,476) if job.full else Vector2i(160,180)
 viewport.own_world_3d=true
 viewport.transparent_bg=true
 viewport.render_target_update_mode=SubViewport.UPDATE_DISABLED
 viewport.msaa_3d=Viewport.MSAA_2X
 add_child(viewport)
 var stage:=Node3D.new()
 stage.rotation.y=PI+deg_to_rad(20)
 viewport.add_child(stage)
 var rider: Node3D=PLAYER.wardrobe_rider(job.look)
 var animation: AnimationPlayer
 if rider:
  stage.add_child(rider)
  var animations:=rider.find_children("*","AnimationPlayer",true,false)
  if not animations.is_empty():
   animation=animations[0]
   if animation.has_animation("idle"): animation.play("idle"); animation.advance(0.0); animation.pause()
 if job.full:
  preload("res://ui/fitting_room.gd").pedestal(stage)
 var environment:=WorldEnvironment.new()
 environment.environment=Environment.new()
 environment.environment.background_mode=Environment.BG_COLOR
 environment.environment.background_color=Color(0,0,0,0)
 environment.environment.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
 environment.environment.ambient_light_color=Color("fff0db")
 environment.environment.ambient_light_energy=0.7
 viewport.add_child(environment)
 var sun:=DirectionalLight3D.new()
 sun.rotation_degrees=Vector3(-35,25,0)
 sun.light_color=Color("fff0d5")
 sun.light_energy=1.5
 viewport.add_child(sun)
 var rim:=DirectionalLight3D.new()
 rim.rotation_degrees=Vector3(-20,-140,0)
 rim.light_color=Color("a4dcd1")
 rim.light_energy=0.8
 viewport.add_child(rim)
 var camera:=Camera3D.new()
 camera.fov=30
 viewport.add_child(camera)
 var bounds:=AABB(Vector3(-0.6,0,-0.6),Vector3(1.2,2.1,1.2))
 var first:=true
 if rider:
  for mesh: MeshInstance3D in rider.find_children("*","MeshInstance3D",true,false):
   if not mesh.is_visible_in_tree() or mesh.mesh==null: continue
   var local: AABB=(stage.global_transform.affine_inverse()*mesh.global_transform)*mesh.get_aabb()
   bounds=local if first else bounds.merge(local)
   first=false
 var frame_height:=maxf(0.95,bounds.size.y*(1.08 if job.full else 0.52))
 var center_y:=bounds.end.y-frame_height*0.45
 var distance:=maxf(1.7,frame_height*0.55/tan(deg_to_rad(camera.fov)*0.5)+bounds.size.z*0.5)
 if job.full:
  var span:=clampf(bounds.end.y,1.87,2.39)
  center_y=span*.46
  distance=(span+.28)*.55/tan(deg_to_rad(camera.fov)*.5)
 camera.position=Vector3(0,center_y+(.64 if job.full else 0.),distance)
 camera.look_at(Vector3(0,center_y,0))
 var frames: Array[Texture2D]=[]
 for frame_index in FRAMES:
  if animation and animation.has_animation("idle"):
   animation.play("idle");animation.seek(animation.current_animation_length*frame_index/FRAMES,true);animation.pause()
  viewport.render_target_update_mode=SubViewport.UPDATE_ONCE
  await RenderingServer.frame_post_draw
  if not is_inside_tree() or is_queued_for_deletion(): return
  await get_tree().process_frame
  if not is_instance_valid(viewport):break
  var captured:=viewport.get_texture().get_image()
  if captured and not captured.is_empty():frames.append(ImageTexture.create_from_image(captured))
  if frame_index==0 and not frames.is_empty():
   target=job.target.get_ref()
   if is_instance_valid(target) and target.get_meta("portrait_key","")==job.key:target.texture=frames[0]
 if not frames.is_empty():
  if cache.size()>=16:cache.erase(cache.keys()[0])
  cache[job.key]=frames;rendered+=1
 if is_instance_valid(viewport):viewport.queue_free()
 busy=false
