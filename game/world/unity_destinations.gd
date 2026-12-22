extends Node3D
# Small authored destinations in the existing Unity / Mayberry park footprints.
# Boxes are batched by material; solid furniture, court floors and nets share
# ordinary world collision. The trail and street remain open beside the sites.
const LAYOUT = preload("res://world/unity_destination_layout.gd")
const SITES = LAYOUT.SITES
var content: Node
var sites := {}
var batches := {}
var finishes := {}
var screens: Array[Node3D] = []
var lights: Array[GeometryInstance3D] = []
var _clock := 0.0

func _ready():
 name="UnityDestinations"
 for key in SITES:
  var site:=Node3D.new();site.name=key
  add_child(site);site.position=content.main.ground(SITES[key].xz);site.rotation.y=SITES[key].yaw
  sites[key]=site
 _baseball(sites.mayberry_field)
 _pickleball(sites.pkl_park)
 _garden(sites.southernside)
 _network(sites.trail_board)
 _flush()

func material(color: String) -> StandardMaterial3D:
 if not finishes.has(color):
  var finish:=StandardMaterial3D.new();finish.albedo_color=Color(color);finish.roughness=.88
  finishes[color]=finish
 return finishes[color]

func box(site: Node3D, at: Vector3, size: Vector3, color: String, solid:=false, yaw:=0.0):
 var key:=str(site.get_instance_id())+color
 if not batches.has(key):batches[key]={"site":site,"color":color,"transforms":[]}
 var transform:=Transform3D(Basis(Vector3.UP,yaw).scaled(size),at)
 batches[key].transforms.append(transform)
 if solid:
  var body:=StaticBody3D.new();var shape:=CollisionShape3D.new();shape.shape=BoxShape3D.new();shape.shape.size=size
  site.add_child(body);body.position=at;body.rotation.y=yaw;body.add_child(shape)

func _flush():
 for batch in batches.values():
  var instance:=MultiMeshInstance3D.new();var mesh:=BoxMesh.new();mesh.size=Vector3.ONE;mesh.material=material(batch.color)
  var multi:=MultiMesh.new();multi.transform_format=MultiMesh.TRANSFORM_3D;multi.mesh=mesh;multi.instance_count=batch.transforms.size()
  for i in batch.transforms.size():multi.set_instance_transform(i,batch.transforms[i])
  instance.multimesh=multi;instance.visibility_range_end=420;instance.visibility_range_end_margin=25
  batch.site.add_child(instance)
 batches.clear()

func label(site: Node3D, text: String, at: Vector3, pixels:=.012, size:=42, color:="fff5d9") -> Label3D:
 var sign:=Label3D.new();sign.font=preload("res://ui/ui_fonts.gd").bold();sign.text=text;sign.position=at;sign.pixel_size=pixels;sign.font_size=size
 sign.modulate=Color(color);sign.outline_size=3;sign.visibility_range_end=110
 site.add_child(sign);return sign

func beam(site: Node3D, a: Vector3, b: Vector3, thickness: float, color: String):
 var key:=str(site.get_instance_id())+color
 if not batches.has(key):batches[key]={"site":site,"color":color,"transforms":[]}
 var basis:=Basis.looking_at((b-a).normalized(),Vector3.UP).scaled(Vector3(thickness,thickness,a.distance_to(b)))
 batches[key].transforms.append(Transform3D(basis,(a+b)*.5))

func table(site: Node3D, at: Vector3):
 box(site,at+Vector3(0,.77,0),Vector3(2.2,.1,.8),"956b48",true)
 for x in [-.75,.75]:
  box(site,at+Vector3(x,.4,0),Vector3(.12,.75,1.65),"354940")
 for z in [-.78,.78]:box(site,at+Vector3(0,.44,z),Vector3(2.25,.1,.3),"b78b5c",true)

func fence(site: Node3D, a: Vector3, b: Vector3, height:=2.2, opening:=false):
 var count:=maxi(1,ceili(a.distance_to(b)/2.5))
 for i in count+1:
  var point:=a.lerp(b,float(i)/count)
  box(site,point+Vector3.UP*height*.5,Vector3(.07,height,.07),"344e47")
 if opening:return
 beam(site,a+Vector3.UP*height,b+Vector3.UP*height,.065,"79958b")
 beam(site,a+Vector3.UP*.15,b+Vector3.UP*.15,.04,"79958b")
 # Thin, open wire lattice instead of an opaque wall.
 for i in count*3:
  var start:=a.lerp(b,float(i)/(count*3));var end:=a.lerp(b,float(i+1)/(count*3))
  beam(site,start+Vector3.UP*.2,end+Vector3.UP*height,.013,"607b70")
  beam(site,end+Vector3.UP*.2,start+Vector3.UP*height,.013,"607b70")
 var body:=StaticBody3D.new();var shape:=CollisionShape3D.new();shape.shape=BoxShape3D.new();shape.shape.size=Vector3(.08,height,a.distance_to(b))
 site.add_child(body);body.position=(a+b)*.5+Vector3.UP*height*.5
 body.rotation.y=atan2((b-a).x,(b-a).z);body.add_child(shape)

func polygon(site: Node3D, points: PackedVector2Array, height: float, color: String, solid:=false):
 var indices:=Geometry2D.triangulate_polygon(points);var tool:=SurfaceTool.new();tool.begin(Mesh.PRIMITIVE_TRIANGLES)
 for i in range(0,indices.size(),3):
  var a:=points[indices[i]];var b:=points[indices[i+1]];var c:=points[indices[i+2]]
  for point in ([a,c,b] if (b-a).cross(c-a)<0 else [a,b,c]):
   tool.set_normal(Vector3.UP);tool.add_vertex(Vector3(point.x,height,point.y))
 var instance:=MeshInstance3D.new();instance.mesh=tool.commit();instance.material_override=material(color);instance.visibility_range_end=420;site.add_child(instance)
 if solid:instance.create_trimesh_collision()

func _baseball(site: Node3D):
 site.set_meta("radius",65.0)
 var outfield:=PackedVector2Array([Vector2.ZERO])
 for i in 37:
  var angle:=lerpf(-PI*.25,PI*.25,float(i)/36)
  outfield.append(Vector2(sin(angle)*65,-cos(angle)*65))
 # Each surface follows the existing terrain in small triangles, so the field
 # can be walked without a high, floating rectangular slab.
 var grass:=SurfaceTool.new();grass.begin(Mesh.PRIMITIVE_TRIANGLES)
 var earth:=SurfaceTool.new();earth.begin(Mesh.PRIMITIVE_TRIANGLES)
 for ring in 13:
  for i in 36:
   var a:=lerpf(-PI*.25,PI*.25,float(i)/36);var b:=lerpf(-PI*.25,PI*.25,float(i+1)/36)
   var r0:=float(ring)*5;var r1:=float(ring+1)*5
   var points: Array[Vector2]=[Vector2(sin(a)*r0,-cos(a)*r0),Vector2(sin(b)*r0,-cos(b)*r0),Vector2(sin(b)*r1,-cos(b)*r1),Vector2(sin(a)*r1,-cos(a)*r1)]
   var target: SurfaceTool=earth if ring<6 else grass
   for index in [0,2,1,0,3,2]:
    var p:=Vector3(points[index].x,0,points[index].y);var world:=site.to_global(p)
    p.y=content.main.ground(Vector2(world.x,world.z)).y-site.global_position.y+.045
    target.set_color(Color("b77b50") if ring<6 else Color("5c864b") if ring%2==0 else Color("638d50"));target.set_normal(Vector3.UP);target.add_vertex(p)
 for tool in [grass,earth]:
  var instance:=MeshInstance3D.new();instance.mesh=tool.commit();var finish:=StandardMaterial3D.new();finish.vertex_color_use_as_albedo=true;finish.roughness=1
  instance.material_override=finish;instance.visibility_range_end=420;site.add_child(instance)
 _draped_polygon(site,PackedVector2Array([Vector2(0,-3),Vector2(10.45,-13.45),Vector2(0,-23.9),Vector2(-10.45,-13.45)]),.065,"578448")
 # Pitcher's mound and rubber remain distinct from the base paths.
 var mound:=PackedVector2Array()
 for i in 20:mound.append(Vector2(cos(i*TAU/20)*2.7,-13.45+sin(i*TAU/20)*2.7))
 _draped_polygon(site,mound,.082,"b57d53")
 var rubber:=Vector3(0,0,-13.45);var rubber_world:=site.to_global(rubber)
 rubber.y=content.main.ground(Vector2(rubber_world.x,rubber_world.z)).y-site.global_position.y+.11
 box(site,rubber,Vector3(.6,.025,.15),"fff1d7")
 # Base paths, rubber, home plate and the raised grass diamond.
 for base in [Vector3(0,0,0),Vector3(13.45,0,-13.45),Vector3(0,0,-26.9),Vector3(-13.45,0,-13.45)]:
  var world:=site.to_global(base);base.y=content.main.ground(Vector2(world.x,world.z)).y-site.global_position.y+.07
  box(site,base,Vector3(.48,.04,.48),"fff2d5",false,PI*.25)
 for direction in [-1,1]:
  for i in 13:
   var at:=Vector3(direction*(i*3.5+1),0,-(i*3.5+1));var world:=site.to_global(at)
   at.y=content.main.ground(Vector2(world.x,world.z)).y-site.global_position.y+.08
   box(site,at,Vector3(.06,.012,5),"fff2d5",false,-direction*PI*.25)
 for i in 24:
  var a:=lerpf(-PI*.25,PI*.25,float(i)/24);var b:=lerpf(-PI*.25,PI*.25,float(i+1)/24)
  var from:=Vector3(sin(a)*65,0,-cos(a)*65);var to:=Vector3(sin(b)*65,0,-cos(b)*65)
  var world:=site.to_global((from+to)*.5);var height: float=content.main.ground(Vector2(world.x,world.z)).y-site.global_position.y
  from.y=height;to.y=height;fence(site,from,to,2.4)
 fence(site,Vector3(-4,0,5),Vector3(4,0,5),5)
 for x in [-15,15]:
  box(site,Vector3(x,1.9,-4),Vector3(9,.15,3),"395c50")
  box(site,Vector3(x,.42,-4),Vector3(7.8,.12,.6),"acb4ac",true)
  for z in [3,4.2,5.4]:box(site,Vector3(x,.35+(z-3)*.3,z),Vector3(9,.14,.55),"a6aaa1",true)
 box(site,Vector3(0,2.8,5.2),Vector3(8,1.05,.15),"254f43")
 var title:=label(site,"MAYBERRY FIELD",Vector3(0,2.85,5.30),.011,40);title.rotation.y=0
 box(site,Vector3(0,3.5,-62),Vector3(7,3,.3),"193e34")
 label(site,"MAYBERRY FIELD\nHOME  0     GUEST  0\nINNING   1",Vector3(0,3.6,-61.8),.013,34)
 for x in [-.5,.5]:
  var at:=Vector3(x*78,0,-30);var world:=site.to_global(at);at.y=content.main.ground(Vector2(world.x,world.z)).y-site.global_position.y
  box(site,at+Vector3.UP*7,Vector3(.15,14,.15),"a8aaa1")
  box(site,at+Vector3.UP*14,Vector3(2.2,.35,.5),"ede6c9")

func _draped_polygon(site: Node3D, points: PackedVector2Array, lift: float, color: String):
 var indices:=Geometry2D.triangulate_polygon(points);var pending:=[]
 for i in range(0,indices.size(),3):pending.append([points[indices[i]],points[indices[i+1]],points[indices[i+2]]])
 var tool:=SurfaceTool.new();tool.begin(Mesh.PRIMITIVE_TRIANGLES)
 while not pending.is_empty():
  var triangle: Array=pending.pop_back();var a: Vector2=triangle[0];var b: Vector2=triangle[1];var c: Vector2=triangle[2]
  if maxf(a.distance_to(b),maxf(b.distance_to(c),c.distance_to(a)))>3.0:
   var ab:=(a+b)*.5;var bc:=(b+c)*.5;var ca:=(c+a)*.5
   pending.append_array([[a,ab,ca],[ab,b,bc],[ca,bc,c],[ab,bc,ca]]);continue
  for point in ([a,c,b] if (b-a).cross(c-a)<0 else [a,b,c]):
   var vertex:=Vector3(point.x,0,point.y);var world:=site.to_global(vertex)
   vertex.y=content.main.ground(Vector2(world.x,world.z)).y-site.global_position.y+lift
   tool.set_normal(Vector3.UP);tool.add_vertex(vertex)
 var mesh:=MeshInstance3D.new();mesh.mesh=tool.commit();mesh.material_override=material(color);mesh.visibility_range_end=420;site.add_child(mesh)

func _pickleball(site: Node3D):
 site.set_meta("court_count",8)
 var floor_checks: Array[Vector3]=[]
 var heights: Array[float]=[]
 for row in 4:
  for column in 2:
   var center:=Vector3((column-.5)*LAYOUT.COURT_SPACING.x,0,(row-1.5)*LAYOUT.COURT_SPACING.y)
   var low:=INF;var high:=-INF
   for corner in [Vector3(-4,0,-7.5),Vector3(4,0,-7.5),Vector3(4,0,7.5),Vector3(-4,0,7.5),Vector3.ZERO]:
    var world:=site.to_global(center+corner)
    var ground: float=content.main.ground(Vector2(world.x,world.z)).y-site.global_position.y
    low=minf(low,ground);high=maxf(high,ground)
   center.y=high+.06
   var depth:=maxf(.18,high-low+.16)
   heights.append(high-low)
   floor_checks.append(center+Vector3(0,0,3.5))
   # Standard 20 x 44 ft playing lines; generous colored run-off around each.
   box(site,center-Vector3.UP*(depth*.5),Vector3(LAYOUT.COURT_PAD.x,depth,LAYOUT.COURT_PAD.y),"3f735b",true)
   box(site,center+Vector3.UP*.012,Vector3(6.096,.016,13.411),"336d92")
   box(site,center+Vector3.UP*.025,Vector3(6.096,.014,4.268),"5f998f")
   for x in [-3.048,3.048]:box(site,center+Vector3(x,.045,0),Vector3(.05,.012,13.46),"f6efda")
   for z in [-6.7055,-2.134,2.134,6.7055]:box(site,center+Vector3(0,.045,z),Vector3(6.146,.012,.05),"f6efda")
   for z in [-4.42,4.42]:box(site,center+Vector3(0,.045,z),Vector3(.05,.012,4.57),"f6efda")
   for x in [-3.45,3.45]:box(site,center+Vector3(x,.5,0),Vector3(.07,1,.07),"d6dbce")
   fence(site,center+Vector3(-3.4,0,0),center+Vector3(3.4,0,0),.91)
   label(site,str(row*2+column+1),center+Vector3(-3.7,.08,7.1),.01,32).rotation.x=-PI/2
   _court_ramp(site,center,1.0 if column==0 else -1.0)
 site.set_meta("court_floor_tests",floor_checks)
 site.set_meta("court_ground_variation",heights)
 # Food signs dress the existing Mark V food-court building instead of
 # placing a second building over it. The aisle beside the courts stays open.
 var names: Array[String]=["THE KITCHEN AT MARK V","COOP'S CRAZY CHICKEN","TOASTIFIED"]
 for i in 3:
  var location: Vector2=Vector2(-1283,-695)+Vector2(3.5,2.0)*(i-1)
  var at:=site.to_local(Vector3(location.x,site.global_position.y,location.y))
  box(site,at+Vector3.UP*2.1,Vector3(3.6,.8,.15),["345b4b","a4603f","426b79"][i])
  var sign:=label(site,names[i],at+Vector3(0,2.1,-.1),.0025,32);sign.rotation.y=PI
  table(site,Vector3(13,0,(i-1)*16))
 _screen(site,Vector3(0,3,-35),"PKL PARK",6.4)
 label(site,"PKL PARK\nEAT · PLAY · CONNECT",Vector3(13,3,28),.01,40)

func _court_ramp(site: Node3D, center: Vector3, side: float):
 var inner:=center+Vector3(side*4,0,5.5)
 var outer:=Vector3(0,0,inner.z)
 var tool:=SurfaceTool.new();tool.begin(Mesh.PRIMITIVE_TRIANGLES)
 var corners: Array[Vector3]=[inner+Vector3(0,0,-1),inner+Vector3(0,0,1),outer+Vector3(0,0,-1),outer+Vector3(0,0,1)]
 for i in [2,3]:
  var world:=site.to_global(corners[i]);corners[i].y=content.main.ground(Vector2(world.x,world.z)).y-site.global_position.y+.025
 for face in [[0,1,2],[2,1,3]]:
  var a: Vector3=corners[face[0]];var b: Vector3=corners[face[1]];var c: Vector3=corners[face[2]]
  if (b-a).cross(c-a).y>0:var swap:=b;b=c;c=swap
  for vertex in [a,b,c]:tool.set_normal(Vector3.UP);tool.add_vertex(vertex)
 var mesh:=MeshInstance3D.new();mesh.name="CourtRamp";mesh.set_meta("court_ramp",true);mesh.mesh=tool.commit();mesh.material_override=material("3f735b");mesh.visibility_range_end=420;site.add_child(mesh);mesh.create_trimesh_collision()

func _screen(site: Node3D, at: Vector3, title: String, width: float):
 box(site,at,Vector3(width+.4,width*.5625+.4,.25),"162d2a",true)
 var face:=MeshInstance3D.new();face.mesh=QuadMesh.new();face.mesh.size=Vector2(width,width*.5625)
 var finish:=ShaderMaterial.new();finish.shader=preload("res://world/park_screen.gdshader");face.material_override=finish
 site.add_child(face);face.position=at+Vector3(0,0,.14);face.visibility_range_end=220
 screens.append(face)
 label(site,title,at+Vector3(0,width*.34,.2),.012,40)
 for x in [-width*.32,width*.32]:box(site,at+Vector3(x,-at.y*.5,0),Vector3(.18,at.y,.18),"344a43")

func _garden(site: Node3D):
 site.set_meta("picnic_tables",12)
 # The existing Delano buildings supply the brewery backdrop; the new garden
 # sits on its trail-facing side, with several open approaches.
 for row in 3:
  for column in 4:
   var at:=Vector3((column-1.5)*4.4,0,(row-1)*4.5)
   var world:=site.to_global(at);at.y=content.main.ground(Vector2(world.x,world.z)).y-site.global_position.y
   table(site,at)
 _screen(site,Vector3(0,4,-11),"SOUTHERNSIDE",8)
 for x in [-10,10]:
  for z in [-8,8]:box(site,Vector3(x,2.8,z),Vector3(.14,5.6,.14),"725840",true)
 for z in [-8,-2.7,2.7,8]:
  for i in 20:
   var x0: float=lerpf(-10,10,float(i)/20);var x1: float=lerpf(-10,10,float(i+1)/20)
   var y0: float=5.6-sin(float(i)/20*PI)*.8;var y1: float=5.6-sin(float(i+1)/20*PI)*.8
   beam(site,Vector3(x0,y0,z),Vector3(x1,y1,z),.025,"343d31")
   if i%2==0:
    var bulb:=MeshInstance3D.new();var sphere:=SphereMesh.new();sphere.radius=.065;sphere.height=.13
    bulb.mesh=sphere;bulb.position=Vector3(x0,y0-.13,z)
    var glow:=StandardMaterial3D.new();glow.albedo_color=Color("ffe0a4");glow.emission_enabled=true;glow.emission=Color("ffbe5e");glow.emission_energy_multiplier=2.2
    bulb.material_override=glow;bulb.visibility_range_end=120;site.add_child(bulb);lights.append(bulb)
 label(site,"SOUTHERNSIDE BREWING\nTRAILSIDE GARDEN",Vector3(0,2,9),.012,40)
 for x in [-11,11]:
  for z in [-5,0,5]:box(site,Vector3(x,.3,z),Vector3(1.1,.6,1.1),"8d5f42",true);box(site,Vector3(x,.8,z),Vector3(.9,.5,.9),"62834c")

func _network(site: Node3D):
 var kiosk:=MeshInstance3D.new()
 kiosk.name="TimberKiosk"
 kiosk.mesh=preload("res://world/market/trail_shelter.res")
 kiosk.visibility_range_end=185
 site.add_child(kiosk)
 var body:=StaticBody3D.new()
 var shape:=CollisionShape3D.new()
 var solid:=BoxShape3D.new()
 solid.size=Vector3(3.76,2.85,.23)
 shape.shape=solid
 site.add_child(body);body.add_child(shape)
 shape.position.y=1.425
 var title:=label(site,"Swamp Rabbit Trail",Vector3(0,2.399,.108),.004,58)
 title.font=preload("res://ui/ui_fonts.gd").heading()
 title.outline_size=0
 # b93: the board is the Trail Network scoreboard. Each line starts dark and
 # lights when its Story task is done (content/trail_network_mission.gd).
 for i in 4:
  var line: String=NETWORK_LINES[i];var y:=1.97-i*.38
  var bar:=MeshInstance3D.new();bar.mesh=BoxMesh.new();bar.mesh.size=Vector3(1.75-i*.1,.07,.03)
  bar.position=Vector3(-.62+i*.05,y,.1);bar.material_override=StandardMaterial3D.new();site.add_child(bar)
  var stops: Array[MeshInstance3D]=[]
  for k in 3:
   var stop:=MeshInstance3D.new();stop.mesh=SphereMesh.new();stop.mesh.radius=.06;stop.mesh.height=.12;stop.mesh.radial_segments=10;stop.mesh.rings=5
   stop.position=Vector3(-1.32+i*.1+k*.68,y,.12);stop.material_override=StandardMaterial3D.new();site.add_child(stop);stops.append(stop)
  var name_label:=label(site,line.to_upper()+" LINE",Vector3(.95,y,.11),.0038,34,NETWORK_COLORS[line])
  network[line]={"bar":bar,"stops":stops,"label":name_label,"lit":false}
  # 2.63: the Orange row starts as the neighbors' wishes, one dash each (dotted missing links), solid once lit.
  if line=="orange":
   var dashes: Array[MeshInstance3D]=[]
   var span: float=bar.mesh.size.x/WISH_DASHES
   for k in WISH_DASHES:
    var dash:=MeshInstance3D.new();dash.mesh=BoxMesh.new();dash.mesh.size=Vector3(span*.62,.07,.03)
    dash.position=bar.position+Vector3(-bar.mesh.size.x*.5+span*(k+.5),0,0);dash.material_override=StandardMaterial3D.new();site.add_child(dash);dashes.append(dash)
   network[line].dashes=dashes
 network_status=label(site,"",Vector3(0,.65,.11),.0028,30)
 set_lines({})

const NETWORK_LINES: Array[String]=["green","blue","orange","gold"]
const NETWORK_COLORS:={"green":"66b76b","blue":"62a9de","orange":"e99a49","gold":"e6c65e"}
const NETWORK_DARK:="788977"
const WISH_DASHES:=5
var network:={}
var network_status: Label3D
var _next_line:=""
var _celebrate_t:=0.0

# lit: {line: bool}; next: the line whose task is under way (it pulses); wishes: the neighbors heard so far, shown as
# dashes on the Orange row until that line is lit.
func set_lines(lit: Dictionary, next:="", wishes:=0):
 _next_line=next
 var count:=0
 for line in network:
  var on: bool=bool(lit.get(line,false));count+=int(on)
  var entry: Dictionary=network[line];entry.lit=on
  _paint(entry,Color(NETWORK_COLORS[line]) if on else Color(NETWORK_DARK),1.3 if on else 0.0)
  entry.label.modulate=Color(NETWORK_COLORS[line]) if on else Color("8a948f")
  if entry.has("dashes"):
   entry.bar.visible=on
   for stop in entry.stops:stop.visible=on
   for k in entry.dashes.size():
    var heard: bool=k<wishes
    var dash: MeshInstance3D=entry.dashes[k];dash.visible=not on
    var finish: StandardMaterial3D=dash.material_override;var color:=Color(NETWORK_COLORS[line]) if heard else Color(NETWORK_DARK)
    finish.albedo_color=color;finish.emission_enabled=heard;finish.emission=color;finish.emission_energy_multiplier=1.1
   entry.label.text="ORANGE LINE" if on else "WISHES"
   if wishes>0 and not on:entry.label.modulate=Color(NETWORK_COLORS[line])
 # The county's trail (Green), the city's links (Blue, Gold) and the neighbors' wished-for links (Orange) on one board.
 var city:=int(bool(lit.get("blue",false)))+int(bool(lit.get("gold",false)))
 if network_status:network_status.text="NETWORK OPEN · COUNTY + CITY, ONE TRAIL" if count==4 else "COUNTY %d / 1  ·  CITY %d / 2  ·  WISHES %d / %d" % [int(bool(lit.get("green",false))),city,mini(wishes,WISH_DASHES),WISH_DASHES]

func _paint(entry: Dictionary,color: Color,glow: float):
 for mesh: MeshInstance3D in [entry.bar]+entry.stops:
  var finish: StandardMaterial3D=mesh.material_override
  finish.albedo_color=color;finish.emission_enabled=glow>0.0;finish.emission=color;finish.emission_energy_multiplier=glow

# A short "network open" chase of lights along every lit line.
func celebrate(_all:=true):
 _celebrate_t=9.0

func _process(dt: float):
 if network.is_empty() or (_next_line=="" and _celebrate_t<=0.0):return
 _clock+=dt
 if _celebrate_t>0.0:
  _celebrate_t-=dt
  for i in NETWORK_LINES.size():
   var entry: Dictionary=network[NETWORK_LINES[i]]
   if not entry.lit:continue
   for k in entry.stops.size():
    var on: bool=_celebrate_t>0.0 and int(_clock*6.0+i)%3==int(k)
    var finish: StandardMaterial3D=entry.stops[k].material_override
    finish.emission_energy_multiplier=4.0 if on else 1.3
 if _next_line!="" and network.has(_next_line) and not network[_next_line].lit:
  var pulse:=.5+.5*sin(_clock*4.0)
  _paint(network[_next_line],Color(NETWORK_DARK).lerp(Color(NETWORK_COLORS[_next_line]),.25+.35*pulse),.25*pulse)
