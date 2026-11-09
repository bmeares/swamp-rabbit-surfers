extends Node3D
# A soft team-coloured waist bumper follows the actual live/dive rig. It never
# adds a competing player collider; authority resolves the padded contact range.
var rider_ref: WeakRef
var party_ref: WeakRef
var rider_id:=""
var shell: Node3D
var protection: MeshInstance3D
var material: StandardMaterial3D
var pieces: Array[MeshInstance3D]=[]
func setup(party: Node,rider: Node3D,id: String):
 top_level=true;physics_interpolation_mode=Node.PHYSICS_INTERPOLATION_MODE_OFF
 rider_ref=weakref(rider);party_ref=weakref(party);rider_id=id
 process_priority=180
 var color:=Color("70baf0") if party.team_of(id)==0 else Color("e8c547")
 material=StandardMaterial3D.new();material.albedo_color=color;material.roughness=.42
 shell=Node3D.new();add_child(shell)
 var belt:=MeshInstance3D.new();var ring:=TorusMesh.new();ring.inner_radius=.34;ring.outer_radius=.70;ring.rings=24;ring.ring_segments=10
 belt.mesh=ring;belt.material_override=material;shell.add_child(belt);pieces.append(belt)
 var seams:=StandardMaterial3D.new();seams.albedo_color=Color("f8f0dd");seams.roughness=.8
 for i in 8:
  var stitch:=MeshInstance3D.new();var seam:=BoxMesh.new();seam.size=Vector3(.06,.22,.12);stitch.mesh=seam;stitch.material_override=seams
  var angle:=float(i)*TAU/8;stitch.position=Vector3(cos(angle)*.67,0,sin(angle)*.67);stitch.rotation.y=-angle;shell.add_child(stitch);pieces.append(stitch)
 var guard:=TorusMesh.new();guard.inner_radius=.78;guard.outer_radius=.83;guard.rings=24;guard.ring_segments=6
 protection=MeshInstance3D.new();protection.mesh=guard;protection.material_override=seams;shell.add_child(protection);pieces.append(protection)
 # The visible sphere matches the authoritative swept contact radius exactly.
 var bubble:=MeshInstance3D.new();bubble.name="ContactBubble"
 var sphere:=SphereMesh.new();sphere.radius=preload("res://party/bounce_contacts.gd").RADIUS;sphere.height=sphere.radius*2;sphere.radial_segments=20;sphere.rings=10
 bubble.mesh=sphere;bubble.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
 var glass:=StandardMaterial3D.new();glass.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA;glass.albedo_color=Color(color,.13);glass.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED;glass.cull_mode=BaseMaterial3D.CULL_BACK;glass.disable_fog=true
 bubble.material_override=glass;shell.add_child(bubble);pieces.append(bubble)
 _process(0)
func _process(_dt: float):
 var party: Node=party_ref.get_ref() if party_ref else null
 var rider: Node3D=rider_ref.get_ref() if rider_ref else null
 if not is_instance_valid(party) or not is_instance_valid(rider) or party.state.get("kind","")!="platform_climb" or not party.state.get("roster",{}).has(rider_id):
  if get_parent():get_parent().remove_child(self)
  queue_free();return
 var sk: Skeleton3D=rider.rider_skel
 for name_value in ["PartyDivePose","PartyBonkPose","PartyBodyPhysics"]:
  var pose: Node=rider.get_node_or_null(name_value)
  if pose and not pose.skeletons.is_empty():sk=pose.skeletons[0];break
 if is_instance_valid(sk) and sk.find_bone("hips")>=0:
  var index:=sk.find_bone("hips");var hips:=sk.get_bone_global_pose(index)
  var frame:=sk.global_transform if sk.get_meta("party_physical_render",false) else sk.get_global_transform_interpolated()
  global_transform=frame*Transform3D(hips.basis*sk.get_bone_global_rest(index).basis.inverse(),hips.origin-Vector3.UP*.03)
 else:global_transform=rider.global_transform*Transform3D(Basis.IDENTITY,Vector3.UP*.88)
 var row: Dictionary=party.state.roster[rider_id]
 var since:=float(party.state.get("elapsed",0))-float(row.get("bump_at",-99))
 var pulse:=maxf(0,1.0-since/.28) if since>=0 else 0.0
 var calm:=preload("res://player/feel_prefs.gd").reduce_motion()
 shell.scale=Vector3(1.0+.08*pulse,1.0-.20*pulse,1.0+.08*pulse) if not calm else Vector3.ONE
 material.emission_enabled=pulse>.01;material.emission=material.albedo_color*.30
 protection.visible=float(row.get("shield",0))>.4
 var own_layer: int=preload("res://player/first_person_visual.gd").head_layer(rider)
 var layer: int=own_layer if own_layer!=0 and is_instance_valid(rider.visual) and rider.visual.get_meta("first_person_active",false) else 1
 for piece in pieces:piece.layers=layer
