extends Node
# One small registry per SceneTree, shared by every active ragdoll. Secondary
# bodies collide with the city, never with gameplay capsules, balls or toys.
# Newly spawned toys get exceptions before their first physics step too.
var dynamics: Dictionary={}
var rigs: Dictionary={}

static func acquire(tree: SceneTree) -> Node:
 var registry:=tree.root.get_node_or_null("PartyRagdollContacts")
 if registry:return registry
 registry=load("res://party/ragdoll_contacts.gd").new()
 registry.name="PartyRagdollContacts"
 tree.root.add_child(registry)
 return registry

func _ready():
 set_process(false);set_physics_process(false)
 for node in get_tree().root.find_children("*","PhysicsBody3D",true,false):_added(node)
 get_tree().node_added.connect(_added)
 get_tree().node_removed.connect(_removed)

func register(rig: Node):
 rigs[rig.get_instance_id()]=weakref(rig)
 for ref: WeakRef in dynamics.values():
  var body: PhysicsBody3D=ref.get_ref()
  if is_instance_valid(body):_exclude(rig,body)

func unregister(rig: Node):rigs.erase(rig.get_instance_id())

func _added(node: Node):
 if not (node is RigidBody3D or node is CharacterBody3D) or node.get_meta("party_ragdoll_body",false):return
 dynamics[node.get_instance_id()]=weakref(node)
 for ref: WeakRef in rigs.values():
  var rig: Node=ref.get_ref()
  if is_instance_valid(rig):_exclude(rig,node)

func _removed(node: Node):
 dynamics.erase(node.get_instance_id());rigs.erase(node.get_instance_id())

func _exclude(rig: Node,body: PhysicsBody3D):
 for part: RigidBody3D in rig.bodies:
  if is_instance_valid(part):part.add_collision_exception_with(body)
