extends Node
# Hands on the grips, feet on the pedals.
const MOTION=preload("res://player/locomotion.gd")
const RIDES=preload("res://player/new_rides.gd")
const CYCLES=["bike","ebike","cargo_bike","trishaw","bmx"]
const MODES=["bike","ebike","cargo_bike","trishaw","bmx","scooter"]
const SOLE=Vector3(0,-.12,-.10)
const PALM_LENGTH=.045
const PALM_DIRECTION=Vector3(0,-.3,-1)
class Controls extends SkeletonModifier3D:
	var rider_ref: WeakRef
	var solver: Script
	var indices: Dictionary={}
	var rests: Dictionary={}
	func _ready():
		var sk:=get_skeleton()
		for i in sk.get_bone_count():
			indices[sk.get_bone_name(i)]=i;rests[sk.get_bone_name(i)]=sk.get_bone_global_rest(i)
	func _process_modification_with_delta(_dt: float):
		var rider: Node3D=rider_ref.get_ref() if rider_ref else null
		var sk:=get_skeleton()
		if not is_instance_valid(rider) or sk==null:return
		if rider.mode not in MODES or rider.hold_clip!="" or rider.trick_kind!="":return
		var to_rig:=sk.global_transform.affine_inverse()
		var vehicle_basis: Basis=to_rig.basis*rider.visual.global_basis
		for side in ["L","R"]:
			var sign:=1.0 if side=="L" else -1.0
			var palm: Vector3=to_rig*solver.grip_world(rider,sign)
			var direction: Vector3=vehicle_basis*PALM_DIRECTION.normalized()
			var wrist:=palm-direction*PALM_LENGTH
			solver.chain(sk,indices,rests,["upper_arm."+side,"forearm."+side,"hand."+side],wrist,vehicle_basis*(Vector3.BACK+Vector3(sign*.3,0,0)),direction)
			if rider.mode in CYCLES:
				var ankle: Vector3=to_rig*solver.pedal_world(rider,sign)-vehicle_basis*SOLE
				solver.chain(sk,indices,rests,["thigh."+side,"shin."+side,"foot."+side],ankle,vehicle_basis*Vector3.FORWARD,Vector3.ZERO,vehicle_basis)

var rider_ref: WeakRef
var visual_ref: WeakRef
var modifiers: Array[Controls]=[]

func setup(rider: Node3D):
	rider_ref=weakref(rider)

func sync():
	var rider: Node3D=rider_ref.get_ref() if rider_ref else null
	if not is_instance_valid(rider):return
	if visual_ref==null or visual_ref.get_ref()!=rider.visual:
		modifiers.clear();visual_ref=weakref(rider.visual)
		if rider.mode in MODES:
			for sk: Skeleton3D in rider.visual.find_children("*","Skeleton3D",true,false):
				if sk.find_bone("hips")<0:continue
				var modifier:=Controls.new();modifier.name="RideControls";modifier.rider_ref=rider_ref;modifier.solver=get_script();sk.add_child(modifier);modifiers.append(modifier)
	# After the torso motion (player/body_motion.gd).
	for modifier in modifiers:
		if not is_instance_valid(modifier):continue
		var sk:=modifier.get_skeleton()
		var last:=sk.get_child_count()-1
		if modifier.get_index()!=last:sk.move_child(modifier,last)

static func grip_world(rider: Node3D,side: float) -> Vector3:
	if rider.mode in ["bmx","scooter"]:
		return rider.visual.global_transform*((RIDES.BMX_GRIP if rider.mode=="bmx" else RIDES.SCOOTER_GRIP)*Vector3(side,1,1))
	var sk: Skeleton3D=rider.veh_skel
	var i:=sk.find_bone("handlebar")
	var rest:=sk.get_bone_global_rest(i)
	# The imported commuter/trishaw controls share this grip-to-steering-bone
	# contract (assets-src/build_vehicles.py), including the trishaw offset.
	return sk.global_transform*sk.get_bone_global_pose(i)*rest.affine_inverse()*(rest.origin+Vector3(side*.265,.14,-.04))

static func pedal_world(rider: Node3D,side: float) -> Vector3:
	if rider.mode=="bmx":
		var crank: Node3D=rider.visual.get_node("NewRide/RideCrank")
		return crank.global_transform*Vector3(side*.17,0,side*.13)+rider.visual.global_basis.y*.02
	var sk: Skeleton3D=rider.veh_skel
	var i:=sk.find_bone("crank");var rest:=sk.get_bone_global_rest(i)
	return sk.global_transform*sk.get_bone_global_pose(i)*rest.affine_inverse()*(rest.origin+Vector3(.06+side*.145,side*.165,0))+rider.visual.global_basis.y*.01

static func chain(sk: Skeleton3D,indices: Dictionary,rests: Dictionary,names: Array,target: Vector3,pole: Vector3,end_direction: Vector3,end_basis:=Basis.IDENTITY):
	var first: Transform3D=sk.get_bone_global_pose(indices[names[0]])
	var middle: Transform3D=sk.get_bone_global_pose(indices[names[1]])
	var end: Transform3D=sk.get_bone_global_pose(indices[names[2]])
	var a: float=rests[names[0]].origin.distance_to(rests[names[1]].origin)
	var b: float=rests[names[1]].origin.distance_to(rests[names[2]].origin)
	var distance:=first.origin.distance_to(target)
	if distance>a+b-.001:target=first.origin+(target-first.origin).normalized()*(a+b-.001)
	if distance<absf(a-b)+.001:target=first.origin+(target-first.origin).normalized()*(absf(a-b)+.001)
	var joint:=MOTION.joint(first.origin,target,a,b,pole)
	first.basis=Basis(Quaternion((middle.origin-first.origin).normalized(),(joint-first.origin).normalized()))*first.basis
	middle.basis=Basis(Quaternion((end.origin-middle.origin).normalized(),(target-joint).normalized()))*middle.basis
	middle.origin=joint;end.origin=target
	end.basis=end_basis*rests[names[2]].basis if end_direction==Vector3.ZERO else Basis(Quaternion(rests[names[2]].basis.y.normalized(),end_direction.normalized()))*rests[names[2]].basis
	sk.set_bone_global_pose(indices[names[0]],first);sk.set_bone_global_pose(indices[names[1]],middle);sk.set_bone_global_pose(indices[names[2]],end)
