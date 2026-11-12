extends TextureRect
# A full-screen, isolated bike valet scene. Gameplay belongs to bike_valet.gd; this view
# reads its tickets and positions, so visuals never affect timing or input.
const GEAR = preload("res://player/gear_visuals.gd")
const PEOPLE = preload("res://content/content.gd")
const BIKE := "res://assets/v2/vehicles/bike.glb"
const STEP := 1.65
const PALETTE := [Color("ee985e"), Color("74b8e2"), Color("a6cb73"), Color("cf96d7"), Color("e6c465"), Color("6dc8ba")]
var valet: Control
var viewport: SubViewport
var stage: Node3D
var courier: Node3D
var courier_body: Node3D
var courier_bike: Node3D
var camera: Camera3D
var jobs := {}
var rack_lights: Array[MeshInstance3D] = []
var pulse := 0.0
var animation := ""
var guide_tiles: Array[MeshInstance3D] = []
var destination: MeshInstance3D
var hop := 0.0

func setup(state: Control):
 valet = state

func _ready():
 expand_mode = TextureRect.EXPAND_IGNORE_SIZE
 stretch_mode = TextureRect.STRETCH_SCALE
 texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
 if DisplayServer.get_name() == "headless":
  set_process(false)
  return
 viewport = SubViewport.new()
 viewport.size = render_size()
 viewport.scaling_3d_scale = 1.0
 viewport.own_world_3d = true
 viewport.handle_input_locally = false
 viewport.gui_disable_input = true
 viewport.msaa_3d = Viewport.MSAA_4X
 add_child(viewport)
 texture = viewport.get_texture()
 resized.connect(update_resolution)
 get_viewport().size_changed.connect(update_resolution)
 stage = Node3D.new(); viewport.add_child(stage)
 var environment := WorldEnvironment.new()
 var env := Environment.new()
 env.background_mode = Environment.BG_COLOR
 env.background_color = Color("13272d")
 env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
 env.ambient_light_color = Color("beced0")
 env.ambient_light_energy = .65
 env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
 environment.environment = env; stage.add_child(environment)
 var sun := DirectionalLight3D.new()
 sun.rotation_degrees = Vector3(-48,-28,0)
 sun.light_color = Color("ffe1ab"); sun.light_energy = 1.2
 sun.shadow_enabled = true; stage.add_child(sun)
 camera = Camera3D.new(); camera.projection = Camera3D.PROJECTION_ORTHOGONAL
 camera.keep_aspect = Camera3D.KEEP_WIDTH; camera.size = 22.7
 stage.add_child(camera); camera.position = Vector3(0,20,14.35)
 camera.look_at(Vector3(0,0,-.65)); camera.current = true
 build_station()
 for i in 54:
  var tile:=GEAR.box(stage,Vector3(.28,.035,.28),Vector3.ZERO,Color("f8df88"))
  tile.visible=false; guide_tiles.append(tile)
 destination=GEAR.box(stage,Vector3(1.5,.045,1.5),Vector3.ZERO,Color("ffeaa5"))
 courier = Node3D.new(); stage.add_child(courier)
 courier.position = cell(valet.courier)
 courier_body = person("valet_volunteer", Color("e3ba56"), "tee", "cap")
 courier.add_child(courier_body)
 courier_bike = bicycle(Color("f6d98d")); courier_bike.position = Vector3(.56,0,-.25)
 courier_bike.rotation.y = PI*.5; courier.add_child(courier_bike)
 text(courier_bike,"",Vector3(0,1.35,0),Color("fff1bd"),.009).name = "CarryTicket"
 text(stage,"YOU",courier.position+Vector3(0,2.2,0),Color("fff1bd"),.0085).name = "CourierTag"

# Render from actual display density, then supersample 2x on each axis.
# TextureRect lets the render target exceed the layout size (stretch containers
# force their SubViewport back to layout pixels).
func render_size() -> Vector2i:
 var density:=get_viewport().get_stretch_transform().get_scale()*get_global_transform_with_canvas().get_scale()
 var pixels:=size*density.abs()
 var scale:=minf(2.0,minf(4096.0/maxf(1,pixels.x),2304.0/maxf(1,pixels.y)))
 return Vector2i(maxi(2,ceili(pixels.x*scale)),maxi(2,ceili(pixels.y*scale)))
func update_resolution():
 if is_instance_valid(viewport): viewport.size=render_size()

func cell(at: Vector2i) -> Vector3:
 return Vector3((float(at.x)-4.0)*STEP,0,(float(at.y)-2.5)*STEP)

func text(parent: Node3D, value: String, at: Vector3, color: Color, pixel := .006) -> Label3D:
 var label := Label3D.new()
 label.text = value; label.position = at
 label.font_size = 84; label.pixel_size = pixel*.5
 label.modulate = color; label.outline_modulate = Color("18282b")
 label.outline_size = 16; label.no_depth_test = true
 label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
 parent.add_child(label)
 return label

func build_station():
 GEAR.box(stage,Vector3(17.8,.3,11.4),Vector3(0,-.2,0),Color("6e7265"))
 GEAR.box(stage,Vector3(17.6,.04,11.2),Vector3(0,-.025,0),Color("bbac8b"))
 # A clear aisle with restrained paving seams, rather than a checkerboard.
 for y in 6:
  for x in 9:
   GEAR.box(stage,Vector3(STEP-.035,.025,STEP-.035),cell(Vector2i(x,y))+Vector3(0,-.014,0),Color("c8bb9c") if y%2==0 else Color("beb294"))
 for slot in int(valet.config.racks):
  var at := cell(valet.rack_cell(slot))
  var shade: Color = PALETTE[slot]
  GEAR.box(stage,Vector3(1.48,.045,1.42),at+Vector3(0,.015,0),shade.darkened(.15))
  # Galvanized double-loop parking stand, open toward the aisle.
  for x in [-.5,.5]:
   GEAR.cyl(stage,.035,.035,.65,at+Vector3(x,.35,0),Color("424f50"))
  GEAR.cyl(stage,.035,.035,1.0,at+Vector3(0,.67,0),Color("4f6060"),Vector3(0,0,90))
  var halo := GEAR.box(stage,Vector3(1.44,.035,.12),at+Vector3(0,.06,.68 if slot<3 else -.68),shade)
  rack_lights.append(halo)
  text(stage,"%d" % (slot+1),at+Vector3(0,.15,.85 if slot<3 else -.85),shade,.010)
 for entry in [[Vector2i(0,3),"DROP-OFF",Color("e2a361")],[Vector2i(8,3),"PICKUP",Color("75c7c5")]]:
  var at := cell(entry[0])
  GEAR.box(stage,Vector3(1.48,.04,1.48),at+Vector3(0,.025,0),entry[2].darkened(.25))
  # Low timber service counter leaves the walking aisle visible.
  var side := -1.0 if entry[0].x==0 else 1.0
  GEAR.box(stage,Vector3(.35,.8,1.5),at+Vector3(side*.7,.4,0),Color("5d776a"))
  GEAR.box(stage,Vector3(.55,.09,1.62),at+Vector3(side*.7,.85,0),Color("e1c49a"))
  text(stage,entry[1],at+Vector3(0,1.6,0),entry[2],.007)
 # Festival staging: bunting, low river wall, planting and a welcome canopy.
 for x in [-8.5,8.5]:
  GEAR.cyl(stage,.055,.055,3.0,Vector3(x,1.5,-5.2),Color("435755"))
 GEAR.box(stage,Vector3(17.2,.04,.04),Vector3(0,2.95,-5.2),Color("e4cd91"))
 for i in 17:
  GEAR.box(stage,Vector3(.38,.36,.035),Vector3(-8.0+float(i),2.7,-5.2),PALETTE[i%6],Vector3(0,0,15 if i%2 else -15))
 text(stage,"BIKE WALK GREENVILLE",Vector3(0,3.5,-5.5),Color("f4e4b9"),.006)
 GEAR.box(stage,Vector3(18,.55,.38),Vector3(0,.1,5.65),Color("727b70"))
 for x in [-8.1,8.1]:
  for z in [-4.3,4.6]:
   GEAR.box(stage,Vector3(.65,.5,.65),Vector3(x,.25,z),Color("9b7954"))
   for off in [Vector3(-.15,.7,0),Vector3(.15,.8,.12),Vector3(0,.95,-.1)]:
    GEAR.ball(stage,.28,Vector3(x,0,z)+off,Color("608568"),Vector3(1,1.3,1))

func person(id: String, shade: Color, outfit := "tee", hair := "crop") -> Node3D:
 var body := PEOPLE.npc_body({"id":id,"body_type":"average","sex":"female" if absi(hash(id))%2 else "male","age_band":"adult","outfit_style":outfit,"outfit_colour":shade.to_html(),"hair":hair,"face":"round","body_scale":[1.0,1.0,1.0]})
 # npc_body also prepares an unparented distant LOD; this diorama only needs near.
 var distant = body.get_meta("lod1",null)
 if is_instance_valid(distant): distant.free()
 body.remove_meta("lod1")
 return body

func bicycle(shade: Color) -> Node3D:
 var bicycle: Node3D = load(BIKE).instantiate()
 # Reuse the game's authored bike silhouette and recolour only the metal frame.
 for mesh: MeshInstance3D in bicycle.find_children("*", "MeshInstance3D", true, false):
  if mesh.name != "frame": continue
  var source := mesh.get_active_material(0)
  if source is StandardMaterial3D:
   var material: StandardMaterial3D = source.duplicate()
   material.albedo_color *= shade
   mesh.material_override = material
 return bicycle

func shade_of(j: Dictionary) -> Color:
 return PALETTE[int(j.get("color",j.id))%PALETTE.size()]

# Bike colour matches one rack's colour: parking it there pays the colour bonus.
func create_job(j: Dictionary):
 var root := Node3D.new(); stage.add_child(root)
 var patron := person("valet_patron_%d" % int(j.id),shade_of(j))
 root.add_child(patron)
 var bike := bicycle(shade_of(j)); stage.add_child(bike)
 var ticket := text(root,"",Vector3(0,2.45,0),shade_of(j),.010)
 var parked_ticket := text(bike,valet.Rules.tag(j),Vector3(0,1.65,0),shade_of(j),.009)
 # Patience bar: dark track plus a fill that shrinks and reddens.
 var bar := Node3D.new(); bar.position=Vector3(0,2.05,0); root.add_child(bar)
 GEAR.box(bar,Vector3(1.0,.09,.09),Vector3.ZERO,Color("1b2b2d"))
 var fill := GEAR.box(bar,Vector3(1.0,.11,.11),Vector3.ZERO,Color("9be38a"))
 fill.material_override = fill.material_override.duplicate()  # GEAR caches shared materials by colour
 jobs[int(j.id)] = {"root":root,"bike":bike,"label":ticket,"parked_ticket":parked_ticket,"bar":bar,"fill":fill}

# Floating score/reaction text that rises and fades; freed when done.
func pop(at: Vector2i, value: String, color: Color, big := false):
 if not is_instance_valid(stage): return
 var label := text(stage,value,cell(at)+Vector3(0,2.6,0),color,.012 if big else .008)
 var t := label.create_tween().set_parallel()
 t.tween_property(label,"position:y",label.position.y+(1.6 if big else 1.1),.9).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
 t.tween_property(label,"modulate:a",0.0,.9).set_delay(.35)
 t.chain().tween_callback(label.queue_free)

# Little character beat: the volunteer hops on each handoff.
func react(_at: Vector2i, _value: String):
 hop = .35

func _process(dt: float):
 if not is_instance_valid(valet) or not is_instance_valid(stage): return
 camera.size = maxf(20.8, 12.8 * float(viewport.size.x) / maxf(1.0, float(viewport.size.y)))
 pulse += dt
 var task: Dictionary=valet.next_task()
 var goal: Vector2i=task.cell
 destination.visible=valet.running and goal.x>=0
 for tile in guide_tiles: tile.visible=false
 if destination.visible:
  destination.position=cell(goal)+Vector3(0,.085,0)
  destination.scale=Vector3.ONE*(1.0+.04*sin(pulse*4.0))
  for slot in valet.racks.size():
   if goal==valet.rack_cell(slot): goal=valet.rules.rack_front(slot); break
  var path: Array[Vector2i]=valet.path_to(goal)
  for i in mini(path.size(),guide_tiles.size()):
   guide_tiles[i].position=cell(path[i])+Vector3(0,.05,0); guide_tiles[i].visible=true
 var target := cell(valet.courier)
 var moving := courier.position.distance_to(target)>.04
 courier.position = courier.position.lerp(target,1.0-exp(-dt*24.0))
 if moving:
  var facing := atan2(-(target.x-courier.position.x),-(target.z-courier.position.z))
  courier.rotation.y = lerp_angle(courier.rotation.y,facing,1.0-exp(-dt*20.0))
 var clip := "walk" if moving else "idle"
 var anim: AnimationPlayer = courier_body.get_meta("anim",null)
 hop = maxf(0.0,hop-dt)
 courier_body.position.y = sin(hop/.35*PI)*.35 if hop>0.0 else 0.0
 if anim and animation!=clip:
  if anim.has_animation(clip): anim.play(clip,.12)
  animation=clip
 courier_bike.visible = valet.carrying>=0
 if valet.carrying>=0:
  courier_bike.get_node("CarryTicket").text = valet.Rules.tag(valet.job(valet.carrying))
 stage.get_node("CourierTag").position = courier.position+Vector3(0,2.2,0)
 var in_line:=0; var out_line:=0
 for j in valet.jobs:
  if not jobs.has(int(j.id)): create_job(j)
  var v: Dictionary=jobs[int(j.id)]
  var active: bool = j.state not in ["done","missed"]
  var waiting: bool = j.get("waiting",false) and j.state in ["pickup","carry_out"]
  v.root.visible = j.state=="drop" or waiting
  v.bike.visible = j.state in ["drop","parked","pickup"]
  v.parked_ticket.visible = j.state in ["parked","pickup"]
  if not active:
   v.root.visible=false; v.bike.visible=false
   continue
  var at := cell(valet.rack_cell(int(j.slot))) if int(j.slot)>=0 else cell(Vector2i(0,3))
  v.bike.position = at+Vector3(0,.06,0)
  v.bike.rotation.y = .5
  var share: float = valet.rules.patience_fraction(j)
  if j.state=="drop":
   v.root.position = Vector3(-8.3,0,2.2-float(in_line)*1.25)
   v.root.rotation.y = -PI*.5
   v.bike.position = v.root.position+Vector3(.65,0,0)
   v.bike.rotation.y = PI*.5
   in_line+=1
  elif waiting:
   v.root.position = Vector3(8.3,0,2.2-float(out_line)*1.25)
   v.root.rotation.y = PI*.5; out_line+=1
  v.label.text = valet.Rules.tag(j)
  var low: bool = share<=valet.Rules.LOW_PATIENCE
  v.label.modulate = Color("ff8c79") if low and sin(pulse*10.0)>0 else shade_of(j)
  v.bar.visible = not valet.tutorial
  v.fill.scale.x = maxf(.02,share); v.fill.position.x = -.5*(1.0-share)
  (v.fill.material_override as StandardMaterial3D).albedo_color = Color("ff6e5e").lerp(Color("9be38a"),clampf(share*1.6-.2,0.0,1.0))
 # A requested bike's rack blinks once its hint is revealed (at once on Easy).
 for slot in rack_lights.size():
  var ready:=false
  for j in valet.jobs:
   if int(j.slot)==slot and valet.rules.hint_visible(j): ready=true; break
  rack_lights[slot].visible = not ready or sin(pulse*6.0)>-.35

# Parent supplies local board pixels. This only projects; the controller validates
# legal routes and calls move() one cell at a time, never teleporting through racks.
func grid_from_local(point: Vector2) -> Vector2i:
 if not is_instance_valid(camera) or size.x<=0 or size.y<=0: return Vector2i(-1,-1)
 var pixel := point * Vector2(viewport.size) / size
 var origin := camera.project_ray_origin(pixel)
 var direction := camera.project_ray_normal(pixel)
 if absf(direction.y)<.001: return Vector2i(-1,-1)
 var ground := origin + direction * (-origin.y/direction.y)
 var result := Vector2i(roundi(ground.x/STEP+4.0),roundi(ground.z/STEP+2.5))
 return result if result.x>=0 and result.x<9 and result.y>=0 and result.y<6 else Vector2i(-1,-1)
