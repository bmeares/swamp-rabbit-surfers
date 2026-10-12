extends Node
# One small renderer, one static portrait at a time; no player physics or continuous viewport rendering.
const PLAYER=preload("res://player/player.gd")
static var cache: Dictionary={}
var queue: Array=[]
var busy:=false
var rendered:=0
func request(target: TextureRect, look: Dictionary):
 var normalized:=PLAYER.normalize(look)
 var key:=JSON.stringify(normalized)
 if target.get_meta("portrait_key","")==key: return
 target.set_meta("portrait_key",key)
 if cache.has(key): target.texture=cache[key]; return
 if DisplayServer.get_name()=="headless": return
 queue.append({"target":weakref(target),"key":key,"look":normalized})
func _process(_dt: float):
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
 viewport.size=Vector2i(160,180)
 viewport.own_world_3d=true
 viewport.transparent_bg=true
 viewport.render_target_update_mode=SubViewport.UPDATE_DISABLED
 viewport.msaa_3d=Viewport.MSAA_2X
 add_child(viewport)
 var stage:=Node3D.new()
 stage.rotation.y=PI+deg_to_rad(20)
 viewport.add_child(stage)
 var rider: Node3D=PLAYER.wardrobe_rider(job.look,true)
 if rider:
  stage.add_child(rider)
  var animations:=rider.find_children("*","AnimationPlayer",true,false)
  if not animations.is_empty():
   var animation: AnimationPlayer=animations[0]
   if animation.has_animation("idle"): animation.play("idle"); animation.advance(0.0); animation.pause()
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
 var frame_height:=maxf(0.95,bounds.size.y*0.52)
 var center_y:=bounds.end.y-frame_height*0.45
 var distance:=maxf(1.7,frame_height*0.55/tan(deg_to_rad(camera.fov)*0.5)+bounds.size.z*0.5)
 camera.position=Vector3(0,center_y,distance)
 camera.look_at(Vector3(0,center_y,0))
 viewport.render_target_update_mode=SubViewport.UPDATE_ONCE
 await RenderingServer.frame_post_draw
 if not is_inside_tree() or is_queued_for_deletion(): return
 await get_tree().process_frame
 if is_instance_valid(viewport):
  var image:=viewport.get_texture().get_image()
  if image and not image.is_empty():
   var texture:=ImageTexture.create_from_image(image)
   if cache.size()>=32: cache.erase(cache.keys()[0])
   cache[job.key]=texture
   target=job.target.get_ref()
   if is_instance_valid(target) and target.get_meta("portrait_key","")==job.key: target.texture=texture
   rendered+=1
  viewport.queue_free()
 busy=false
