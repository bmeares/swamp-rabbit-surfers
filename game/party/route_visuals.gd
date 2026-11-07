extends Node3D
# Shared readable gates and chevrons for wheels, flight and the lap circuit.
var party: Node
var gates: Array[MeshInstance3D] = []
var flight := false
var _active := -2

func build(owner: Node, points: Array, airborne: bool, launch: Vector3, lift := 0.0):
 party=owner; flight=airborne
 name="RaceRoute"
 owner._world.add_child(self)
 for i in points.size():
  var at: Vector3=points[i]+Vector3.UP*lift
  var before: Vector3=launch if i==0 else points[i-1]+Vector3.UP*lift
  var direction: Vector3=(at-before).normalized()
  if direction.length_squared()<.1: direction=Vector3.FORWARD
  var root:=Node3D.new(); add_child(root)
  root.position=at
  root.basis=Basis.looking_at(direction,Vector3.UP)*Basis(Vector3.RIGHT,PI/2)
  var rim:=TorusMesh.new()
  rim.inner_radius=5.1 if flight and party.state.kind=="jetpack_race" else 4.1 if flight else 1.68
  rim.outer_radius=5.9 if flight and party.state.kind=="jetpack_race" else 4.85 if flight else 2.18
  var gate: MeshInstance3D=party._mesh(rim,Vector3.ZERO,Color("ffe77b"),root)
  gate.name="Gate%d" % (i+1)
  gate.material_override.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
  gate.visibility_range_end=650
  gates.append(gate)
  var outline:=TorusMesh.new()
  outline.inner_radius=rim.outer_radius+.04; outline.outer_radius=rim.outer_radius+.18
  var border: MeshInstance3D=party._mesh(outline,Vector3.ZERO,Color("173c32"),root)
  border.material_override.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
  border.visibility_range_end=650
  var caption: String="TREASURE %d" % (i+1) if party.state.kind=="jetpack_race" else "%d / %d%s" % [i+1,points.size()," · FINISH" if i==points.size()-1 else ""]
  party._sign(at+Vector3.UP*(4.0 if flight else .6),caption)
  arrows(before,at,airborne)

func arrows(a: Vector3,b: Vector3,airborne: bool):
 var direction: Vector3=(b-a).normalized()
 var distance:=a.distance_to(b)
 var spacing:=18.0 if airborne and party.state.kind=="jetpack_race" else 7.0 if airborne else 6.0
 var count:=maxi(1,floori(distance/spacing))
 for i in range(1,count+1):
  var at: Vector3=a.lerp(b,float(i)/(count+1))
  if not airborne:
   at=party._race_ground(Vector2(at.x,at.z))-Vector3.UP*1.08
  var mesh:=ImmediateMesh.new()
  var side:=direction.cross(Vector3.UP).normalized()
  if side.length_squared()<.1: side=Vector3.RIGHT
  var length:=1.5 if airborne else 1.1
  mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
  for v in [direction*length,-direction*length*.35+side*length*.65,-direction*length*.1,-direction*length*.1,-direction*length*.35-side*length*.65,direction*length]:
   mesh.surface_add_vertex(v)
  mesh.surface_end()
  var arrow: MeshInstance3D=party._mesh(mesh,at,Color("5fffe0"),self)
  arrow.material_override.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
  arrow.material_override.cull_mode=BaseMaterial3D.CULL_DISABLED
  arrow.visibility_range_end=400

func _process(_dt: float):
 if not is_instance_valid(party) or party.state.is_empty(): return
 var next:=2147483647
 for rider in party.main.local_riders():
  var row: Dictionary=party.state.roster.get(party._id(rider),{})
  if not row.is_empty() and float(row.finish)<0:
   if party.state.kind=="jetpack_race":
    var target: Vector3=party._game_module().treasure_target(party._id(rider),rider)
    var found: int=party.rings.find(target)
    if found>=0: next=mini(next,found)
   else: next=mini(next,int(row.ring)%maxi(1,gates.size()))
 if next==_active and party.state.kind!="jetpack_race": return
 _active=next
 for i in gates.size():
  var color:=Color("5fffe0") if i==next else Color("ffe77b")
  if party.state.kind=="jetpack_race":
   color=Color("ffe77b") if i in [2,5] else Color("5fffe0")
   var humans: Array=party.main.local_riders()
   if not humans.is_empty():
    var row: Dictionary=party.state.roster.get(party._id(humans[0]),{})
    if i in row.get("collected",[]): color=Color("355c64")
  gates[i].material_override.albedo_color=color
  gates[i].scale=Vector3.ONE*(1.09 if i==next else 1.0)
