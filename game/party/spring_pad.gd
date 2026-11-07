extends Node3D
# The same tactile spring toy works on feet, wheels, players and loose cargo.
var party: Node
var radius:=2.6
var strength:=12.0
var _ready_at: Dictionary={}
var _fabric: MeshInstance3D
var _squash:=0.0
func setup(owner: Node,at: Vector3,color: Color,power:=12.0):
 party=owner; position=at; strength=power
 var body:=StaticBody3D.new(); add_child(body)
 var collision:=CollisionShape3D.new(); var shape:=CylinderShape3D.new(); shape.radius=radius; shape.height=.24; collision.shape=shape; body.add_child(collision)
 var membrane:=CylinderMesh.new(); membrane.top_radius=radius-.3; membrane.bottom_radius=radius-.3; membrane.height=.18; membrane.radial_segments=32
 _fabric=party._mesh(membrane,Vector3.ZERO,Color("263a49"),self)
 _fabric.material_override=load("res://party/arena_art.gd").mat("fabric",Color("456177"))
 var rim:=TorusMesh.new(); rim.inner_radius=radius-.35; rim.outer_radius=radius; rim.rings=32; rim.ring_segments=8
 var bumper: MeshInstance3D=party._mesh(rim,Vector3.UP*.1,color,self); bumper.material_override=load("res://party/arena_art.gd").mat("rubber",color)
 var spring:=TorusMesh.new(); spring.inner_radius=.11; spring.outer_radius=.18; spring.rings=8; spring.ring_segments=6
 _multi(spring,16,Color("b3c9d0"),true)
 var leg:=CylinderMesh.new(); leg.top_radius=.1; leg.bottom_radius=.16; leg.height=.8; _multi(leg,6,Color("647d89"),false)
 var arrow:=PrismMesh.new(); arrow.size=Vector3(.8,.025,1.2)
 party._mesh(arrow,Vector3.UP*.13,color,self)
func _multi(mesh: Mesh,count: int,color: Color,spring: bool):
 mesh.material=load("res://party/arena_art.gd").mat("metal",color)
 var instances:=MultiMesh.new(); instances.transform_format=MultiMesh.TRANSFORM_3D; instances.mesh=mesh; instances.instance_count=count
 for i in count:
  var angle:=i*TAU/count
  var at:=Vector3(cos(angle)*(radius-.18),.04,sin(angle)*(radius-.18)) if spring else Vector3(cos(angle)*(radius-.5),-.45,sin(angle)*(radius-.5))
  instances.set_instance_transform(i,Transform3D(Basis(Vector3.UP,angle),at))
 var node:=MultiMeshInstance3D.new(); node.multimesh=instances; add_child(node)
func _physics_process(dt: float):
 _squash=move_toward(_squash,0,dt*4)
 if is_instance_valid(_fabric): _fabric.position.y=-_squash*.15
 if not is_instance_valid(party) or not party._authority() or party.state.get("phase","")!="playing" or party.get_tree().paused or party.state.get("circuit_paused",false): return
 for id in party.state.roster:
  if party.state.roster[id].get("eliminated",false) or party._clock<float(_ready_at.get(id,0)): continue
  var rider: Node3D=party._riders().get(id)
  if not is_instance_valid(rider) or rider.get("toybox_holder")!="": continue
  var delta:=rider.global_position-global_position
  if Vector2(delta.x,delta.z).length()<radius-.25 and delta.y>=-.1 and delta.y<1.5 and rider.velocity.y<=.3:
   _ready_at[id]=party._clock+.6; _squash=1
   party._effect(str(id),"trampoline",Vector3.ZERO,Vector2.ZERO,str(strength))
 for id in party.toybox()._bodies:
  if party._clock<float(_ready_at.get(id,0)): continue
  var prop: RigidBody3D=party.toybox().body(id)
  if not is_instance_valid(prop) or prop.freeze or prop.linear_velocity.y>.3: continue
  var delta:=prop.global_position-global_position
  if Vector2(delta.x,delta.z).length()<radius-.2 and delta.y>=-.1 and delta.y<1.7:
   party.toybox().impulse_prop(id,Vector3.UP*(strength-prop.linear_velocity.y)*prop.mass); _ready_at[id]=party._clock+.6; _squash=1
