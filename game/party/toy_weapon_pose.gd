extends Node3D
# A grip follows the actual animated wrist; cosmetic springs never affect scoring.
var _rest:=Vector3.ZERO
var _rotation:=Vector3.ZERO
var _kick:=0.0
var _time:=0.0
func _ready():
 _rest=position;_rotation=rotation;process_priority=165
func fire(): _kick=1.0
func _process(dt: float):
 _time+=dt;_kick=move_toward(_kick,0,dt*7.0)
 var rider: Node3D=get_parent()
 var sk: Skeleton3D=rider.get("rider_skel") if rider else null
 if is_instance_valid(sk):
  # The brief floppy hit pose borrows a rig copy; avoid a detached floating toy.
  visible=rider.get_node_or_null("PartyBonkPose")==null and rider.get_node_or_null("PartyDivePose")==null and (not is_instance_valid(rider.get("visual")) or rider.visual.visible)
  var hand:=sk.find_bone("hand.R")
  if hand>=0:
   var grip: Vector3=(sk.global_transform*sk.get_bone_global_pose(hand)).origin
   var basis_at: Basis=rider.global_basis*Basis.from_euler(Vector3(_kick*.16,0,0))
   global_transform=Transform3D(basis_at,grip+basis_at*Vector3(0,.17,_kick*.105-.02))
   return
 position=_rest+Vector3(0,sin(_time*3.2)*.009,_kick*.105)
 rotation=_rotation+Vector3(_kick*.16,0,sin(_time*2.3)*.012)
