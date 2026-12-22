extends Node3D
## The guide uses the resident's own proportions. Solve against the touring
## bike in its current pose, including steering and the moving crank.
const FIT = preload("res://player/ride_contact.gd")
const TOURING = preload("res://player/touring.gd")
const WHEEL_RADIUS := .34
const SIDES := ["L","R"]
const mode := "bike"
var veh_skel: Skeleton3D
var skeleton: Skeleton3D
var indices := {}
var rests := {}
var parts := {}
var visual := Node3D.new()
var crank := PI*.5
var wheel := 0.
var clock := 0.
var turning := 0.
var glance := 0.
var planted := 0.

func build(body: Node3D):
	name = "TrailGuide"
	add_child(visual)
	# Keep only the portrait model. The guide always stays near the rider.
	if body.has_meta("lod1"):
		var low: Node3D = body.get_meta("lod1")
		body.remove_meta("lod1")
		if is_instance_valid(low): low.free()
	for prop in body.find_children("prop_bike","MeshInstance3D",true,false): prop.hide()
	for badge in body.find_children("*","Label3D",true,false): badge.hide()
	var idle: AnimationPlayer = body.get_meta("anim")
	idle.stop()
	idle.active = false
	skeleton = body.find_children("*","Skeleton3D",true,false).front()
	skeleton.reset_bone_poses()
	for i in skeleton.get_bone_count():
		var key := skeleton.get_bone_name(i)
		indices[key] = i
		rests[key] = skeleton.get_bone_global_rest(i)
	visual.add_child(body)
	var bicycle: Node3D = load("res://assets/v2/vehicles/bike.glb").instantiate()
	visual.add_child(bicycle)
	TOURING.dress(null,bicycle,mode,{})
	var frame: MeshInstance3D = bicycle.find_child("bike",true,false)
	frame.set_instance_shader_parameter("accent_tint",Color("389892"))
	frame.set_instance_shader_parameter("accent_replace",1.)
	veh_skel = bicycle.find_children("*","Skeleton3D",true,false).front()
	for i in veh_skel.get_bone_count():
		parts[veh_skel.get_bone_name(i)] = [i,veh_skel.get_bone_rest(i).basis.get_rotation_quaternion()]

func spin(bone: String, angle: float):
	var part: Array = parts[bone]
	veh_skel.set_bone_pose_rotation(part[0],part[1]*Quaternion(Vector3.UP,angle))

func ride(dt: float, travel: float, steering: float, looking := 0., stopped := 0.):
	clock += dt
	wheel = fposmod(wheel+travel/WHEEL_RADIUS,TAU)
	crank = fposmod(crank+minf(8.5*dt,travel*.79),TAU)
	turning = lerpf(turning,clampf(steering,-.5,.5),1.-exp(-dt*9.))
	glance = lerpf(glance,clampf(looking,-.89,.89),1.-exp(-dt*3.4))
	var effort := smoothstep(.5,5.,travel/maxf(.0001,dt))
	planted = move_toward(planted,1. if stopped>.32 else 0.,dt*3.9)
	visual.rotation.z = turning*.44*effort + sin(crank)*.014*effort + planted*.115
	spin("wheel_front",-wheel)
	spin("wheel_rear",-wheel)
	spin("crank",-crank)
	spin("handlebar",turning)
	pose(effort)

func pose(effort: float):
	var local := skeleton.global_transform.affine_inverse()
	var mount := local*visual.global_transform
	var pitch := -.652 + .14*planted - .073*effort + sin(clock*2.)*.009
	skeleton.set_bone_pose_position(indices.hips,mount * Vector3(0.,1.025-.047*planted,.157-.108*planted))
	skeleton.set_bone_pose_rotation(indices.spine,Quaternion(Vector3.RIGHT,pitch))
	skeleton.set_bone_pose_rotation(indices.neck,Quaternion(Vector3.RIGHT,-pitch*.52))
	skeleton.set_bone_pose_rotation(indices.head,Quaternion(Vector3.RIGHT,-pitch*.41)*Quaternion(Vector3.UP,glance))
	for side in SIDES:
		var sign := 1. if side=="L" else -1.
		var palm := local*FIT.grip_world(self,sign)
		var direction := mount.basis*FIT.PALM_DIRECTION.normalized()
		FIT.chain(skeleton,indices,rests,["upper_arm."+side,"forearm."+side,"hand."+side],
			palm-direction*FIT.PALM_LENGTH,Vector3.BACK+Vector3.RIGHT*sign*.34,direction)
		var ankle := local*FIT.pedal_world(self,sign)-mount.basis*FIT.SOLE
		if side=="R" and planted>0.:
			var spot := mount * Vector3(-.326,.162,.1)
			ankle = ankle.lerp(spot,planted)
			ankle.y += sin(planted*PI)*.065
		FIT.chain(skeleton,indices,rests,["thigh."+side,"shin."+side,"foot."+side],
			ankle,Vector3.FORWARD,Vector3.ZERO)
