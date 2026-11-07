extends Node3D
# A readable cloth practice bag with a weighted base, stitched face and floppy
# tabs. The rigid body's actual motion remains authoritative; this is only skin.
var cloth: MeshInstance3D
var tabs: Array[Node3D]=[]
var base_color:=Color.WHITE
var eyes: Array[MeshInstance3D]=[]
var mouth: MeshInstance3D
func _mesh(mesh: Mesh,at: Vector3,color: Color,style:="fabric",parent: Node=null) -> MeshInstance3D:
 var visual:=MeshInstance3D.new();visual.mesh=mesh;visual.position=at
 visual.material_override=preload("res://party/arena_art.gd").mat(style,color)
 if parent==null: parent=self
 parent.add_child(visual);return visual
func _box(size: Vector3) -> BoxMesh:
 var mesh:=BoxMesh.new();mesh.size=size;return mesh
func setup(color: Color):
 base_color=color
 var sack:=CapsuleMesh.new();sack.radius=.48;sack.height=1.62;sack.radial_segments=20;sack.rings=8
 cloth=_mesh(sack,Vector3.ZERO,Color("e6d6b3"))
 var belt:=CylinderMesh.new();belt.top_radius=.49;belt.bottom_radius=.49;belt.height=.28;belt.radial_segments=20
 _mesh(belt,Vector3(0,-.43,0),color)
 var bottom:=CylinderMesh.new();bottom.top_radius=.45;bottom.bottom_radius=.38;bottom.height=.17;bottom.radial_segments=20
 _mesh(bottom,Vector3(0,-.73,0),Color("464e58"),"rubber")
 for side in [-1,1]:
  var eye:=SphereMesh.new();eye.radius=.095;eye.height=.19;eye.radial_segments=12;eye.rings=6
  eyes.append(_mesh(eye,Vector3(side*.18,.21,.43),Color("fff9e7"),"rubber"))
  var pupil:=SphereMesh.new();pupil.radius=.045;pupil.height=.09;pupil.radial_segments=10;pupil.rings=5
  _mesh(pupil,Vector3(side*.18,.20,.51),Color("263a40"),"rubber")
  var tab:=Node3D.new();tab.position=Vector3(side*.46,-.12,0);add_child(tab);tabs.append(tab)
  _mesh(_box(Vector3(.28,.13,.24)),Vector3(side*.12,0,0),color,"fabric",tab)
 mouth=_mesh(_box(Vector3(.20,.045,.035)),Vector3(0,-.05,.477),Color("34474d"),"rubber")
 # Visible seam stitches, made once and kept small enough for six-player views.
 var stitches:=SurfaceTool.new();stitches.begin(Mesh.PRIMITIVE_TRIANGLES)
 for y in range(-5,7):
  stitches.append_from(_box(Vector3(.085,.019,.025)),0,Transform3D(Basis.IDENTITY,Vector3(.36,y*.09,.30)))
 _mesh(stitches.commit(),Vector3.ZERO,Color("80735b"))
 var loop:=TorusMesh.new();loop.inner_radius=.075;loop.outer_radius=.12;loop.rings=16;loop.ring_segments=6
 var handle:=_mesh(loop,Vector3(0,.82,0),color);handle.rotation.x=PI*.5
func animate(phase: String,power: float,age: float,clock: float,grade:=1.0):
 if not is_instance_valid(cloth): return
 var recoil:=exp(-maxf(0,age)*11)*sin(maxf(0,age)*34) if age>=0 and age<.7 else 0.0
 var impact:=lerpf(.5,1.45,clampf(grade,0,1))
 scale=Vector3(1+recoil*.14*impact,1-recoil*.13*impact,1+recoil*.14*impact)
 var energy:=1.0-exp(-maxf(0,power)/90.0)
 for eye in eyes:eye.scale=Vector3(1,1-recoil*.24*impact,1)
 if is_instance_valid(mouth):mouth.scale=Vector3(1+absf(recoil)*.9,1+absf(recoil)*1.2,1)
 for index in tabs.size():
  tabs[index].rotation.z=sin(clock*(8 if phase=="flight" else 3)+index*PI)*(.45 if phase=="flight" else .09+energy*.10)
 if phase=="launch": rotation.z=sin(clock*15)*.025*energy
 else: rotation.z=0
