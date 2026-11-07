extends RefCounted
# Authored native details stay crisp in both desktop and mobile exports.
static func block(party: Node,body: Node3D,size: Vector3,color: Color):
 var rubber:=Color("243b43")
 # Recessed panels, padded corners and brass fixings make the obstacles read
 # as portable playground equipment instead of anonymous solid cubes.
 for sign in [-1,1]:
  var face:=BoxMesh.new(); face.size=Vector3(maxf(.2,size.x-.3),maxf(.15,size.y-.25),.035)
  var panel: MeshInstance3D=party._mesh(face,Vector3(0,0,sign*(size.z*.5+.022)),color.lightened(.16),body)
  panel.material_override=preload("res://party/arena_art.gd").mat("foam",color.lightened(.16))
  for side in [-1,1]:
   var guard:=BoxMesh.new(); guard.size=Vector3(.15,size.y+.04,.15)
   var padded: MeshInstance3D=party._mesh(guard,Vector3(side*(size.x*.5-.05),0,sign*(size.z*.5-.05)),rubber,body)
   padded.material_override=preload("res://party/arena_art.gd").mat("rubber",rubber)
   var bolt:=SphereMesh.new(); bolt.radius=.045; bolt.height=.09; bolt.radial_segments=8; bolt.rings=4
   party._mesh(bolt,Vector3(side*(size.x*.5-.23),size.y*.25,sign*(size.z*.5+.055)),Color("f0dba6"),body)
 var stripe:=BoxMesh.new(); stripe.size=Vector3(size.x*.62,.028,.14)
 for offset in [-.24,.24]: party._mesh(stripe,Vector3(0,size.y*.5+.025,offset*size.z),Color("fff1cb"),body)

static func instances(party: Node,mesh: Mesh,transforms: Array[Transform3D],color: Color,style:="metal"):
 var multi:=MultiMesh.new(); multi.transform_format=MultiMesh.TRANSFORM_3D; multi.mesh=mesh; multi.instance_count=transforms.size()
 for i in transforms.size(): multi.set_instance_transform(i,transforms[i])
 var node:=MultiMeshInstance3D.new(); node.multimesh=multi; node.material_override=preload("res://party/arena_art.gd").mat(style,color); party._world.add_child(node)

static func trampoline(party: Node,at: Vector3,radius: float,color: Color):
 # Woven concentric fabric lines and radial tension bands sit just above the
 # physical membrane. The undercarriage is visible between connected pads.
 for fraction in [.22,.58,.80]:
  var thread:=TorusMesh.new(); thread.inner_radius=radius*fraction; thread.outer_radius=radius*fraction+.035; thread.rings=32; thread.ring_segments=6
  party._mesh(thread,at+Vector3.UP*.035,color.darkened(.45),party._world)
 var bands: Array[Transform3D]=[]; var legs: Array[Transform3D]=[]; var feet: Array[Transform3D]=[]; var coils: Array[Transform3D]=[]
 for i in 16:
  var angle:=i*TAU/16
  bands.append(Transform3D(Basis(Vector3.UP,-angle+PI/2),at+Vector3(cos(angle)*radius*.57,.045,sin(angle)*radius*.57)))
 for i in 8:
  var angle:=i*TAU/8
  var at_leg:=at+Vector3(cos(angle)*(radius-.7),-.9,sin(angle)*(radius-.7))
  legs.append(Transform3D(Basis.IDENTITY,at_leg)); feet.append(Transform3D(Basis.IDENTITY,at_leg-Vector3.UP*.78))
  for coil in 3: coils.append(Transform3D(Basis.IDENTITY,at_leg+Vector3.UP*(.25+coil*.16)))
 var band:=BoxMesh.new(); band.size=Vector3(.065,.03,radius*.75); instances(party,band,bands,color.darkened(.50),"fabric")
 var leg:=CylinderMesh.new(); leg.top_radius=.13; leg.bottom_radius=.18; leg.height=1.5; leg.radial_segments=12; instances(party,leg,legs,Color("526c79"))
 var foot:=CylinderMesh.new(); foot.top_radius=.3; foot.bottom_radius=.36; foot.height=.15; foot.radial_segments=12; instances(party,foot,feet,Color("20383e"),"rubber")
 var spring:=TorusMesh.new(); spring.inner_radius=.17; spring.outer_radius=.24; spring.rings=12; spring.ring_segments=6; instances(party,spring,coils,Color("e7cb7b"))
