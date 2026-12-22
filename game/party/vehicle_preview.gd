extends Node
# Crew cards and the editor share static shots of the actual racing geometry.
# Only a queued selection renders; the viewport and model are then released.
const RULES=preload("res://party/vehicle_rules.gd")
const PLAYER=preload("res://player/player.gd")
const RIDES=preload("res://player/new_rides.gd")
const CART=preload("res://party/cart_visual.gd")
const RESOLUTION:=Vector2i(320,200)
static var cache: Dictionary={}
var targets: Dictionary={}
var queue: Array[String]=[]
var busy:=false
var rendered:=0

func _init():
 process_mode=Node.PROCESS_MODE_ALWAYS
 set_process(false)

func request(target: TextureRect,vehicle: String):
 var key:=str(RULES.race_profile(vehicle).vehicle)
 target.set_meta("vehicle_preview_key",key)
 targets[target.get_instance_id()]={"target":weakref(target),"key":key}
 if cache.has(key):target.texture=cache[key];return
 target.texture=null
 if DisplayServer.get_name()=="headless":return
 if key not in queue:queue.append(key)
 set_process(true)

func _apply(key: String):
 for id in targets.keys():
  var job: Dictionary=targets[id];var target: TextureRect=job.target.get_ref()
  if not is_instance_valid(target):targets.erase(id);continue
  if job.key==key and target.get_meta("vehicle_preview_key","")==key:target.texture=cache[key]

func _process(_dt: float):
 if busy:return
 if queue.is_empty():set_process(false);return
 var key: String=queue.pop_front()
 if cache.has(key):_apply(key);return
 _render(key)

static func model(vehicle: String) -> Node3D:
 var key:=str(RULES.race_profile(vehicle).vehicle)
 var result:=Node3D.new();result.name="VehicleModel"
 if key=="cart":
  # This is the race's merged soapbox factory, including its four real tires.
  var cart:=CART.new();cart.cart=result;cart._racing_cart();cart.cart=null;cart.free()
 else:
  var imported:= "bike" if key=="cargo_bike" else key
  var path: String=PLAYER.VEHICLE % imported
  if not ResourceLoader.exists(path):path=PLAYER.VEHICLE_V1 % imported
  if ResourceLoader.exists(path):
   var frame: Node3D=load(path).instantiate()
   result.add_child(frame)
   if key in ["bike","ebike","cargo_bike"] and path.contains("/v2/"):
    preload("res://player/touring.gd").dress(null,frame,key,{})
  if key in ["longboard","bmx","scooter"]:
   RIDES.build(result,key,Color("47947c") if key=="scooter" else Color("c47d43"))
  if key=="cargo_bike" and not result.get_meta("touring",false):
   # Legacy frames have a separate rack.
   var detail:=PLAYER.new();detail.visual=result;detail.mode=key
   detail._new_vehicle_detail();detail.visual=null;detail.free()
 result.process_mode=Node.PROCESS_MODE_DISABLED
 return result

static func bounds(model_root: Node3D) -> AABB:
 var result:=AABB();var first:=true
 for mesh: MeshInstance3D in model_root.find_children("*","MeshInstance3D",true,false):
  if not mesh.visible or mesh.mesh==null:continue
  var relative:=Transform3D.IDENTITY;var node: Node=mesh
  while node!=model_root and node is Node3D:
   relative=node.transform*relative;node=node.get_parent()
  var local: AABB=relative*mesh.get_aabb()
  result=local if first else result.merge(local);first=false
 return result

static func frame(camera: Camera3D,box: AABB):
 var center:=box.get_center()
 camera.projection=Camera3D.PROJECTION_ORTHOGONAL
 camera.position=center+Vector3(3.4,2.1,-4.4).normalized()*maxf(4.0,box.size.length()*2.0)
 camera.look_at(center)
 var extent:=Vector2.ZERO
 for corner in 8:
  var point:=camera.global_transform.affine_inverse()*box.get_endpoint(corner)
  extent.x=maxf(extent.x,absf(point.x));extent.y=maxf(extent.y,absf(point.y))
 camera.size=maxf(.5,maxf(extent.y,extent.x/1.6)*2.22)
 camera.near=.05;camera.far=40

func _render(key: String):
 busy=true
 await get_tree().process_frame
 if not is_inside_tree() or is_queued_for_deletion():return
 var viewport:=SubViewport.new();viewport.name="VehicleRenderer"
 viewport.size=RESOLUTION;viewport.own_world_3d=true;viewport.transparent_bg=true
 viewport.render_target_update_mode=SubViewport.UPDATE_DISABLED
 viewport.msaa_3d=Viewport.MSAA_2X
 add_child(viewport)
 var stage:=model(key);viewport.add_child(stage)
 var environment:=WorldEnvironment.new();environment.environment=Environment.new()
 environment.environment.background_mode=Environment.BG_COLOR
 environment.environment.background_color=Color(0,0,0,0)
 environment.environment.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
 environment.environment.ambient_light_color=Color("e5f4ef");environment.environment.ambient_light_energy=.85
 viewport.add_child(environment)
 var light:=DirectionalLight3D.new();light.rotation_degrees=Vector3(-35,-35,0)
 light.light_color=Color("fff0d5");light.light_energy=1.4;light.shadow_enabled=false;viewport.add_child(light)
 var rim:=DirectionalLight3D.new();rim.rotation_degrees=Vector3(-20,140,0)
 rim.light_color=Color("8cd7d3");rim.light_energy=.7;rim.shadow_enabled=false;viewport.add_child(rim)
 var camera:=Camera3D.new();viewport.add_child(camera);frame(camera,bounds(stage))
 viewport.render_target_update_mode=SubViewport.UPDATE_ONCE
 await preload("res://world/draw_thread.gd").drawn()
 if not is_inside_tree() or is_queued_for_deletion():return
 var captured:=viewport.get_texture().get_image()
 if captured and not captured.is_empty():cache[key]=ImageTexture.create_from_image(captured);rendered+=1;_apply(key)
 viewport.queue_free();busy=false;set_process(not queue.is_empty())
