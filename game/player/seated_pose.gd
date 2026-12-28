extends RefCounted
## Bench markers sit on the wood, while the shared sit clip puts the hip joint
## there. Fit the local rider to the seat without moving the player root or
## changing the clip used by passengers and pilots.
const KIT = preload("res://content/char_kit.gd")
const MOTION = preload("res://player/locomotion.gd")
const PATIO = preload("res://world/coffee_patio.gd")
const LOGAN = preload("res://world/logan_park.gd")
const HIP_DEPTH := .125  # compressed trouser seat, from the centre of the hips
const ANKLES: Array[Vector3] = [Vector3(.145,0.,-.45), Vector3(-.145,0.,-.405)]
var visual: Node3D
var previous: Vector3
var fits: Array[Fit] = []

func clear():
	for fit in fits:
		if is_instance_valid(fit):
			fit.restore()
			fit.free()
	fits.clear()
	if is_instance_valid(visual): visual.position = previous
	visual = null

# A short ray finds raised slabs above the terrain and tabletops within
# reach. Sample only when taking a seat or rebuilding the wardrobe.
func surface(p: Node3D, at: Vector3, high: float, low: float) -> float:
	var ray := PhysicsRayQueryParameters3D.create(at + Vector3.UP*high, at + Vector3.UP*low, 1, [p.get_rid()])
	var hit := p.get_world_3d().direct_space_state.intersect_ray(ray)
	return hit.position.y - p.global_position.y if hit and hit.normal.y > .9 else -INF

func sync(p: Node3D, city: Node):
	if not p or not p.parked or p.mode != "walk" or p.hold_clip not in ["sit","home/cup"] \
			or not city.content or city.content.seat_kind != "bench":
		if visual or not fits.is_empty(): clear()
		return
	# A rider may have coffee before the first animation tick. Only the near
	# rig has the cup library, so the distant rig still needs the sit clip.
	var far: AnimationPlayer = p.rider_anim_lod1
	if p.hold_clip == "home/cup" and far and far.assigned_animation != "sit" and not far.has_animation(p.hold_clip):
		far.play("sit",.2)
	if visual == p.visual: return
	clear()
	if not p.rider_skel or not p.rider_skel.get_meta("touring_fit",false): return
	var seat := Vector3.UP * float(p.SEAT_HIP)
	var feet := ANKLES.duplicate()
	# Two raised terraces share the terrain underneath with the rest of the
	# street. Measure from their own model origins instead.
	if city.content.seat_name == PATIO.NAME:
		for i in 2: feet[i].y = seat.y + .12 - PATIO.HIP
		seat.y += .49 - PATIO.HIP
	elif city.content.seat_name == LOGAN.NAME:
		for i in 2: feet[i].y = seat.y + .052 - .557
	else:
		var at := p.global_position
		var base: Vector3 = city.ground(Vector2(at.x,at.z),false,true,at.y)
		var height := seat.y + at.y - base.y
		# The slatted park bench has a deeper front rail than a picnic seat.
		# Sit a little farther forward to clear it with both shins.
		if absf(height-.53) < .012: seat += Vector3(0.,-.01,-.023)
		elif absf(height-.563) < .005: seat.y -= .0175  # reading bench
		elif absf(height-.513) < .004:
			seat.y -= .0245  # bistro chair
			for i in 2: feet[i].z += .134  # tuck shoes clear of the pedestal
		for i in 2:
			var foot := p.to_global(feet[i] + Vector3.BACK * (seat.z-.09))
			var ground: Vector3 = city.ground(Vector2(foot.x,foot.z),false,true,foot.y)
			feet[i].y = clampf(maxf(ground.y-foot.y,surface(p,foot,.17,-.04)),-.04,.15)
	# Raise the whole visual, preserving hand attachments and the cup's
	# measurement of hand height relative to the body. Account for any
	# kerb or trail lift the rider carried into the seat.
	visual = p.visual
	previous = visual.position
	visual.position = seat + Vector3.UP * (HIP_DEPTH - p.SEAT_HIP)
	var table := surface(p,p.to_global(Vector3(0.,seat.y,-.52)),.38,.17) - visual.position.y
	for sk: Skeleton3D in visual.find_children("*","Skeleton3D",true,false):
		if not sk.get_meta("touring_fit",false): continue
		var fit := Fit.new()
		fit.name = "BenchPose"
		sk.add_child(fit)
		fit.place(p,sk != p.rider_skel,feet,table)
		fits.append(fit)

class Fit extends SkeletonModifier3D:
	var indices := {}
	var target := {}
	var at_table := {}
	var animation: AnimationPlayer
	var original: Mesh
	var folded: Mesh
	var layer: MeshInstance3D

	# Solve each pair of bones at its authored length. Shoes stay level
	# and hands follow the forearms when they rest on a table.
	func bend(rest: Dictionary, into: Dictionary, names: Array, end: Vector3, pole: Vector3):
		var a: Transform3D = rest[names[0]]
		var b: Transform3D = rest[names[1]]
		var c: Transform3D = rest[names[2]]
		var start: Vector3 = target.hips.origin + a.origin - rest.hips.origin
		var mid := MOTION.joint(start,end,a.origin.distance_to(b.origin),b.origin.distance_to(c.origin),pole)
		var upper := Basis(Quaternion(a.origin.direction_to(b.origin),start.direction_to(mid)))
		var lower := Basis(Quaternion(b.origin.direction_to(c.origin),mid.direction_to(end)))
		into[names[0]] = Transform3D(upper*a.basis,start)
		into[names[1]] = Transform3D(lower*b.basis,mid)
		into[names[2]] = Transform3D(c.basis if names[2].begins_with("foot") else lower*c.basis,end)

	func place(p: Node3D, far: bool, feet: Array[Vector3], table: float):
		var sk := get_skeleton()
		var rest := {}
		for i in sk.get_bone_count():
			var bone := String(sk.get_bone_name(i))
			indices[bone] = i
			rest[bone] = sk.get_bone_global_rest(i)
		var hips: Transform3D = rest.hips
		hips.origin = Vector3.UP * float(p.SEAT_HIP)
		target.hips = hips
		# Work from the CPU wardrobe data. Each detail level keeps its own
		# shoe soles and a private mesh for the duration of this sit.
		layer = sk.find_child("outfit_"+p.outfit,true,false)
		var stock := KIT.neighbor_template(KIT.RIDER % ("rider_wardrobe_"+p.appearance.build),far)
		if not layer or not stock.arr.has(String(layer.name)): return
		var arr := KIT.merge_arrays([stock.arr[String(layer.name)]])
		if arr.is_empty(): return
		var soles := [INF,INF]
		for v: Vector3 in arr[Mesh.ARRAY_VERTEX]:
			var i := int(v.x < 0.)
			soles[i] = minf(soles[i],v.y)
		for i in 2:
			var side := ".L" if i == 0 else ".R"
			var ankle := feet[i]
			ankle.y += rest["foot"+side].origin.y - p.visual.position.y - soles[i]
			bend(rest,target,["thigh"+side,"shin"+side,"foot"+side],ankle,Vector3.FORWARD)
		if is_finite(table):
			animation = p.rider_anim
			at_table = target.duplicate()
			for side in [".L",".R"]:
				var sign_x := 1. if side == ".L" else -1.
				var wrist := Vector3(.164*sign_x,table+.08,-.405)
				bend(rest,at_table,["upper_arm"+side,"forearm"+side,"hand"+side],wrist,Vector3(.52*sign_x,-.76,.22))
		original = layer.mesh
		folded = drape(arr,hips.origin.y - HIP_DEPTH)

	func restore():
		if is_instance_valid(layer) and layer.mesh == folded: layer.mesh = original

	# Skin the hip and thigh panels once in the settled pose. Fold the surplus
	# forward under the lap, then take that displacement back to bind space.
	# The same rule on the rim and lining keeps their shared edges together.
	func drape(arr: Array, top: float) -> Mesh:
		var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var b: PackedInt32Array = arr[Mesh.ARRAY_BONES]
		var w: PackedFloat32Array = arr[Mesh.ARRAY_WEIGHTS]
		var poses := {}
		for j in layer.skin.get_bind_count():
			var bone := String(layer.skin.get_bind_name(j))
			if bone in ["hips","thigh.L","thigh.R"]:
				poses[j] = target[bone] * layer.skin.get_bind_pose(j)
		for i in v.size():
			if not poses.has(b[4*i]): continue
			var point := Vector3.ZERO
			var basis := Basis(Vector3.ZERO,Vector3.ZERO,Vector3.ZERO)
			var weight := 0.
			for j in range(4*i,4*i+4):
				if w[j] <= 0. or not poses.has(b[j]): continue
				var bone: Transform3D = poses[b[j]]
				point += (bone*v[i])*w[j]
				basis.x += bone.basis.x*w[j]
				basis.y += bone.basis.y*w[j]
				basis.z += bone.basis.z*w[j]
				weight += w[j]
			var depth := top + .003 - point.y
			if weight < .999 or depth < -.03: continue
			# Round off the pressure crease over 3 cm. Include the whole panel
			# so long triangles on the distant mesh clear the front slat too.
			var up := maxf(depth,0.) + maxf(0.,.03-absf(depth))**2 / .12
			v[i] += basis.inverse()*Vector3(0.,up,-up*.25)
		arr[Mesh.ARRAY_VERTEX] = v
		return KIT.mesh_of(arr)

	func _process_modification_with_delta(_dt: float):
		var sk := get_skeleton()
		var hip := sk.get_bone_global_pose(indices.hips)
		var blend := 1. - smoothstep(.582,.94,hip.origin.y)
		if blend <= 0. or not folded: return
		if blend > .5 and layer.mesh != folded: layer.mesh = folded
		# The cup clip owns both hands. Keep the head and torso animated.
		var spine := sk.get_bone_global_pose(indices.spine)
		var settled := at_table if animation and animation.assigned_animation == "sit" else target
		var poses := settled
		if blend < 1.:
			poses = {}
			for bone in settled:
				poses[bone] = sk.get_bone_global_pose(indices[bone]).interpolate_with(settled[bone],blend)
		sk.set_bone_global_pose(indices.hips,poses.hips)
		sk.set_bone_global_pose(indices.spine,spine)
		for bone in poses:
			if bone != "hips": sk.set_bone_global_pose(indices[bone],poses[bone])
