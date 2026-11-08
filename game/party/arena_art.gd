extends RefCounted
# Small shared, deterministic textures and batched toy geometry. Never rebuilt per frame.
static var _textures: Dictionary={}
static var _materials: Dictionary={}
static func mat(kind: String,color: Color) -> StandardMaterial3D:
 var key:=kind+":"+color.to_html()
 if _materials.has(key): return _materials[key]
 var material:=StandardMaterial3D.new()
 material.albedo_color=color; material.albedo_texture=_texture(kind)
 material.roughness=1.0 if kind=="grass" else .88 if kind in ["wood","wicker","cardboard","fabric","foam","rubber"] else .42
 material.metallic=.6 if kind=="metal" else 0
 material.texture_filter=BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
 _materials[key]=material
 return material
static func _texture(kind: String) -> ImageTexture:
 if _textures.has(kind): return _textures[kind]
 var image:=Image.create(128,128,false,Image.FORMAT_RGBA8)
 for y in 128:
  for x in 128:
   var noise:=float(posmod(x*47+y*83+x*y*3,31))/31.0
   var shade:=.92+noise*.08
   if kind=="wood":
    shade=.76+.18*sin(float(y)*.52+sin(float(x)*.06)*1.7)+noise*.08
    if y%32<2: shade=.46
   elif kind=="wicker":
    shade=.65+(.23 if (x/6+y/6)%2==0 else .09)+noise*.07
    if x%6==0 or y%6==0: shade=.48
   elif kind=="cardboard": shade=.83+noise*.13+(.035 if x%5<2 else 0)
   elif kind=="fabric": shade=.72+float((x%4)/2+(y%4)/2)*.08+noise*.08
   elif kind=="rubber": shade=.68+noise*.05+(.16 if (x/6+y/6)%2==0 else 0)
   elif kind=="metal": shade=.82+noise*.08+float(y)/128.0*.1
   elif kind=="foam": shade=.88+noise*.1
   elif kind=="grass": shade=.84+noise*.16
   elif kind=="soccer":
    var cell_x:=float(x)/128.0*5.0; var cell_y:=float(y)/128.0*3.0
    if int(floor(cell_y))%2==1: cell_x+=.5
    var local:=Vector2(fposmod(cell_x,1)-.5,fposmod(cell_y,1)-.5)
    var angle:=atan2(local.y,local.x); var side:=TAU/5.0
    var edge:=cos(fposmod(angle+PI/5.0,side)-PI/5.0)*local.length()
    shade=.055 if edge<.235 else .97
    if edge>.235 and edge<.248: shade=.45
   elif kind=="baseball":
    var seam:=absf(float(x)-64.0-29.0*sin(float(y)/128.0*TAU))
    if seam<2.2 and y%9<6:
     image.set_pixel(x,y,Color(.72,.12,.10)); continue
    shade=.94+noise*.06
   image.set_pixel(x,y,Color(shade,shade,shade))
 image.generate_mipmaps()
 var texture:=ImageTexture.create_from_image(image); _textures[kind]=texture; return texture
static func _box(size: Vector3) -> BoxMesh:
 var mesh:=BoxMesh.new(); mesh.size=size; return mesh
static func _sphere(radius: float) -> SphereMesh:
 var mesh:=SphereMesh.new(); mesh.radius=radius; mesh.height=radius*2; mesh.radial_segments=16; mesh.rings=8; return mesh
static func _part(mesh: Mesh,at:=Vector3.ZERO,scale:=Vector3.ONE,rotation:=Vector3.ZERO) -> Dictionary:
 return {"mesh":mesh,"transform":Transform3D(Basis.from_euler(rotation).scaled(scale),at)}
static func _batch(parent: Node3D,parts: Array,material: Material):
 if parts.is_empty(): return
 var surface:=SurfaceTool.new(); surface.begin(Mesh.PRIMITIVE_TRIANGLES)
 for part in parts: surface.append_from(part.mesh,0,part.transform)
 var visual:=MeshInstance3D.new(); visual.mesh=surface.commit(); visual.material_override=material; parent.add_child(visual)
static func box_model(size: Vector3,color: Color,style:="crate") -> Node3D:
 var model:=Node3D.new()
 _batch(model,[_part(_box(size))],mat("cardboard" if style=="parcel" else "wood",color))
 if style=="parcel":
  var tape: Array=[_part(_box(Vector3(size.x+.012,size.y+.012,.11))),_part(_box(Vector3(.13,size.y+.018,size.z+.018)))]
  _batch(model,tape,mat("fabric",Color("f1d9a2")))
  var label_size:=Vector3(size.x*.43,.012,size.z*.35)
  _batch(model,[_part(_box(label_size),Vector3(-size.x*.22,size.y*.5+.014,size.z*.12))],mat("plastic",Color("fff8df")))
  var ink: Array=[]
  for index in 5:
   ink.append(_part(_box(Vector3(size.x*.25,.018,.012)),Vector3(-size.x*.22,size.y*.5+.024,size.z*(.025+float(index)*.04))))
  # Red glass-and-stem symbol is legible from the round camera.
  ink.append(_part(_box(Vector3(.025,.15,.018)),Vector3(size.x*.26,0,-size.z*.5-.012)))
  ink.append(_part(_box(Vector3(.14,.018,.018)),Vector3(size.x*.26,-.09,-size.z*.5-.012)))
  ink.append(_part(_box(Vector3(.14,.11,.018)),Vector3(size.x*.26,.10,-size.z*.5-.012)))
  _batch(model,ink,mat("plastic",Color("c84f45")))
 else:
  var trim: Array=[]; var steel: Array=[]
  for side in [-1,1]:
   for row in [-1,1]:
    trim.append(_part(_box(Vector3(size.x+.025,.055,size.z+.025)),Vector3(0,float(row)*size.y*.32,0)))
   for axis in [-1,1]:
    steel.append(_part(_box(Vector3(.09,size.y+.035,.09)),Vector3(float(side)*size.x*.45,0,float(axis)*size.z*.45)))
   trim.append(_part(_box(Vector3(.07,size.y*.92,size.z+.04)),Vector3(float(side)*size.x*.32,0,0)))
  _batch(model,trim,mat("wood",color.darkened(.22)))
  _batch(model,steel,mat("metal",Color("63717b")))
 return model
static func toy_model(kind: String,radius: float,size: Vector3,color: Color) -> Node3D:
 if kind=="basket":
  var basket:=Node3D.new()
  var wood: Array=[]
  wood.append(_part(_box(Vector3(size.x,.10,size.z)),Vector3(0,-size.y*.5+.05,0)))
  for side in [-1,1]:
   wood.append(_part(_box(Vector3(.075,size.y,size.z)),Vector3(side*(size.x*.5-.0375),0,0)))
   wood.append(_part(_box(Vector3(size.x,size.y,.075)),Vector3(0,0,side*(size.z*.5-.0375))))
  _batch(basket,wood,mat("wicker",Color("bb8f58")))
  var cloth:=_box(Vector3(size.x*.8,.04,size.z*.78))
  _batch(basket,[_part(cloth,Vector3(0,-size.y*.15,0))],mat("fabric",color))
  var handle:=TorusMesh.new();handle.inner_radius=size.x*.36;handle.outer_radius=size.x*.42;handle.rings=20;handle.ring_segments=6
  _batch(basket,[_part(handle,Vector3(0,size.y*.38,0),Vector3(1,1,.8),Vector3(PI/2,0,0))],mat("wood",Color("deb37a")))
  var goods: Array=[]
  for i in 4: goods.append(_part(_sphere(.12),Vector3((i%2-.5)*.23,size.y*.05,(i/2-.5)*.22)))
  _batch(basket,goods,mat("plastic",Color("b6c879")))
  return basket
 if kind in ["crate","parcel"]: return box_model(size,color,kind)
 var model:=Node3D.new()
 if kind=="cone":
  var cone:=CylinderMesh.new(); cone.top_radius=.06; cone.bottom_radius=radius; cone.height=size.y; cone.radial_segments=16
  _batch(model,[_part(cone)],mat("plastic",color))
  _batch(model,[_part(_box(Vector3(radius*2.35,.1,radius*2.35)),Vector3(0,-size.y*.5+.03,0))],mat("rubber",Color("343c48")))
  var band:=CylinderMesh.new(); band.top_radius=radius*.40; band.bottom_radius=radius*.64; band.height=size.y*.23; band.radial_segments=16
  _batch(model,[_part(band,Vector3(0,size.y*.02,0))],mat("plastic",Color("fff2ce")))
  return model
 var sphere:=_sphere(radius)
 var body_kind:="foam"
 if kind=="ball": body_kind="soccer" if radius>=.8 else "baseball"
 if kind in ["plush","mischief"]: body_kind="fabric"
 var body_parts: Array=[_part(sphere)]
 if kind=="plush":
  body_parts.append(_part(_sphere(radius*.32),Vector3(-radius*.42,radius*.88,0),Vector3(.8,2.2,.8),Vector3(0,0,-.18)))
  body_parts.append(_part(_sphere(radius*.32),Vector3(radius*.42,radius*.88,0),Vector3(.8,2.2,.8),Vector3(0,0,.18)))
 _batch(model,body_parts,mat(body_kind,Color.WHITE if body_kind=="soccer" else color))
 if kind in ["potato","plush","mischief"]:
  var eyes: Array=[]; var pupils: Array=[]
  for side in [-1,1]:
   var at:=Vector3(float(side)*radius*.32,radius*.18,-radius*.89)
   eyes.append(_part(_sphere(radius*.22),at,Vector3(1,1,.36)))
   pupils.append(_part(_sphere(radius*.095),at+Vector3(radius*.025,0,-radius*.07),Vector3(1,1,.35)))
  pupils.append(_part(_box(Vector3(radius*.30,radius*.055,radius*.055)),Vector3(0,-radius*.24,-radius*.94)))
  _batch(model,eyes,mat("plastic",Color("fff9e8")))
  _batch(model,pupils,mat("rubber",Color("30384b")))
 if kind=="potato":
  var fuse:=CylinderMesh.new(); fuse.top_radius=radius*.065; fuse.bottom_radius=radius*.08; fuse.height=radius*.55
  _batch(model,[_part(fuse,Vector3(radius*.1,radius*1.06,0),Vector3.ONE,Vector3(0,0,-.4))],mat("rubber",Color("59413b")))
  _batch(model,[_part(_sphere(radius*.14),Vector3(radius*.2,radius*1.32,0))],mat("plastic",Color("ffe266")))
 return model
