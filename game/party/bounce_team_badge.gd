extends Node3D
# A small cloth patch on each animated shoulder. Shape and words supplement
# team colour; the selected costume and all of its meshes remain intact.
var team:=0
var mounts: Array[Node3D]=[]
var pieces: Array[MeshInstance3D]=[]
var rider_ref: WeakRef
func _init():
 top_level=true;physics_interpolation_mode=Node.PHYSICS_INTERPOLATION_MODE_OFF;process_priority=170
func _process(_dt: float):
 var rider: Node3D=rider_ref.get_ref() if rider_ref else null
 if is_instance_valid(rider):sync(rider)
func setup(value: int):
 team=clampi(value,0,1)
 for side in 2:
  var mount:=Node3D.new();add_child(mount);mounts.append(mount)
  for border in [true,false]:
   var mesh: Mesh
   if team==0:
    var circle:=CylinderMesh.new();circle.top_radius=.125 if border else .10;circle.bottom_radius=circle.top_radius;circle.height=.018;circle.radial_segments=20;mesh=circle
   else:
    var triangle:=PrismMesh.new();triangle.size=Vector3(.27,.235,.018) if border else Vector3(.215,.185,.018);mesh=triangle
   var visual:=MeshInstance3D.new();visual.mesh=mesh
   if team==0:visual.rotation.x=PI/2
   visual.position.z=.012 if border else .025
   var mat:=StandardMaterial3D.new();mat.albedo_color=Color("153535") if border else Color("70baf0") if team==0 else Color("e8c547");mat.roughness=.95;mat.cull_mode=BaseMaterial3D.CULL_DISABLED
   mat.emission_enabled=not border;mat.emission=mat.albedo_color;mat.emission_energy_multiplier=.18
   visual.material_override=mat;visual.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF;visual.visibility_range_end=45;visual.visibility_range_end_margin=5
   mount.add_child(visual);pieces.append(visual)
func sync(rider: Node3D):
 if rider_ref==null or rider_ref.get_ref()!=rider:rider_ref=weakref(rider)
 var skeleton: Skeleton3D=rider.get("rider_skel")
 for pose_name in ["PartyDivePose","PartyBonkPose","PartyBodyPhysics"]:
  var animated: Node=rider.get_node_or_null(pose_name)
  if is_instance_valid(animated) and not animated.skeletons.is_empty():
   skeleton=animated.skeletons[0];break
 visible=is_instance_valid(skeleton)
 if not visible:return
 for i in mounts.size():
  var side: String="L" if i==0 else "R";var sign_value:=1.0 if i==0 else -1.0;var index:=skeleton.find_bone("upper_arm."+side)
  if index<0:mounts[i].hide();continue
  var pose:=skeleton.get_bone_global_pose(index);var rest:=skeleton.get_bone_global_rest(index)
  var motion: Basis=pose.basis*rest.basis.inverse()
  var frame:=skeleton.global_transform if skeleton.get_meta("party_physical_render",false) else skeleton.get_global_transform_interpolated()
  var at: Vector3=frame*(pose.origin+motion*Vector3(sign_value*.10,-.075,.035))
  var normal: Vector3=frame.basis*motion*Vector3(sign_value,.05,.5).normalized()
  var up: Vector3=frame.basis*motion*Vector3.UP
  mounts[i].global_transform=Transform3D(Basis.looking_at(-normal.normalized(),up.normalized()),at)
 var own_layer: int=preload("res://player/first_person_visual.gd").head_layer(rider)
 var layer: int=own_layer if own_layer!=0 and is_instance_valid(rider.get("visual")) and rider.visual.get_meta("first_person_active",false) else 1
 for piece in pieces:piece.layers=layer
