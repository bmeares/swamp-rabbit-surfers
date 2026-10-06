extends RefCounted
# Surface-aligned crawl, sculling tread and a non-looping underwater stroke.
static var libraries := {}
static func joint(a: Vector3, b: Vector3, l1: float, l2: float, pole: Vector3) -> Vector3:
	var delta := b - a
	var d := clampf(delta.length(), .001, l1 + l2 - .001)
	var along := delta.normalized()
	var u := (l1*l1 - l2*l2 + d*d) / (2*d)
	var perpendicular := (pole - along * pole.dot(along)).normalized()
	return a + along*u + perpendicular*sqrt(maxf(0,l1*l1-u*u))

static func install(animator: AnimationPlayer, skeleton: Skeleton3D):
	if animator == null or skeleton == null: return
	var path := String(animator.get_node(animator.root_node).get_path_to(skeleton))
	var signature := path
	for i in skeleton.get_bone_count(): signature += str(skeleton.get_bone_global_rest(i))
	if not libraries.has(signature):
		var library := AnimationLibrary.new()
		for clip in ["swim", "tread", "dive"]:
			library.add_animation(clip, bake(skeleton, path, clip))
		libraries[signature] = library
	if animator.has_animation_library("water"): animator.remove_animation_library("water")
	animator.add_animation_library("water", libraries[signature])

static func bake(skeleton: Skeleton3D, path: String, clip: String) -> Animation:
	var animation := Animation.new()
	animation.length = {"swim":1.25,"tread":2.0,"dive":1.4}[clip]
	animation.loop_mode = Animation.LOOP_NONE if clip == "dive" else Animation.LOOP_LINEAR
	var rest := {}
	var tracks := {}
	for i in skeleton.get_bone_count():
		var name := skeleton.get_bone_name(i)
		rest[name] = skeleton.get_bone_global_rest(i)
		var rotation_track := animation.add_track(Animation.TYPE_ROTATION_3D)
		var position_track := animation.add_track(Animation.TYPE_POSITION_3D)
		animation.track_set_path(rotation_track, NodePath(path + ":" + name))
		animation.track_set_path(position_track, NodePath(path + ":" + name))
		tracks[name] = [rotation_track,position_track]
	var endpoints := {"hips":"spine","spine":"neck","neck":"head"}
	for side in ["L","R"]:
		for pair in [["upper_arm","forearm"],["forearm","hand"],["thigh","shin"],["shin","foot"],["foot","toe"]]: endpoints[pair[0]+"."+side] = pair[1]+"."+side
	for frame in 33:
		var cycle := frame / 32.0
		var phase := cycle * TAU
		var scale: float = rest.hips.origin.y / .98
		var hips:Vector3 = rest.hips.origin
		var positions:Dictionary={}
		for bone in rest:positions[bone]=rest[bone].origin
		var ends := {"head":rest.head.origin+Vector3.UP*.23*scale}
		for side in ["L","R"]:
			var sign := 1.0 if side=="L" else -1.0
			var wave := phase+(0.0 if side=="L" else PI)
			var hip:Vector3=rest["thigh."+side].origin
			var ankle:Vector3=rest["foot."+side].origin+Vector3(sign*.035,.05,.15*sin(phase*2+(0.0 if side=="L" else PI)))*scale
			if clip=="tread":ankle+=Vector3(sign*.16,.16,.08*cos(wave))*scale
			var upper:float=rest["thigh."+side].origin.distance_to(rest["shin."+side].origin)
			var lower:float=rest["shin."+side].origin.distance_to(rest["foot."+side].origin)
			ankle=hip+(ankle-hip).limit_length(upper+lower-.002)
			positions["shin."+side]=joint(hip,ankle,upper,lower,Vector3.FORWARD)
			positions["foot."+side]=ankle
			positions["toe."+side]=ankle+rest["toe."+side].origin-rest["foot."+side].origin
			ends["toe."+side]=positions["toe."+side]+Vector3(0,-.01,-.09)*scale
			var shoulder:Vector3=rest["upper_arm."+side].origin
			var wrist:Vector3=shoulder+Vector3(sign*.18,.48*cos(wave),.36*sin(wave))*scale
			if clip=="tread":wrist=shoulder+Vector3(sign*(.37+.08*sin(wave)),-.26,-.14*cos(wave))*scale
			upper=rest["upper_arm."+side].origin.distance_to(rest["forearm."+side].origin)
			lower=rest["forearm."+side].origin.distance_to(rest["hand."+side].origin)
			wrist=shoulder+(wrist-shoulder).limit_length(upper+lower-.002)
			positions["forearm."+side]=joint(shoulder,wrist,upper,lower,Vector3(sign,.1,-.2))
			positions["hand."+side]=wrist
			ends["hand."+side]=wrist+(wrist-positions["forearm."+side]).normalized()*.09*scale
		# Author every pose around the water surface, not the standing foot origin.
		var tilt:=Basis(Vector3.RIGHT,-PI*.5) if clip!="tread" else Basis.IDENTITY
		var root_at:=Vector3(0,-.16 if clip!="tread" else -.40,0)*scale
		if clip=="dive":root_at.y-=sin(cycle*PI)*.95*scale
		for bone in positions:positions[bone]=tilt*(positions[bone]-hips)+root_at
		for bone in ends:ends[bone]=tilt*(ends[bone]-hips)+root_at
		if clip!="tread":
			var upper_back:Vector3=positions.neck-positions.spine
			var neck:Vector3=positions.head-positions.neck
			var crown:Vector3=ends.head-positions.head
			positions.neck=positions.spine+Basis(Vector3.RIGHT,.55)*upper_back
			positions.head=positions.neck+Basis(Vector3.RIGHT,.85)*neck
			ends.head=positions.head+Basis(Vector3.RIGHT,.85)*crown
		var poses := {}
		for i in skeleton.get_bone_count():
			var name := skeleton.get_bone_name(i)
			var original: Transform3D = rest[name]
			var origin: Vector3 = positions.get(name, original.origin)
			var end: Vector3 = positions[endpoints[name]] if endpoints.has(name) else ends.get(name, origin + Vector3.UP)
			var original_end: Vector3 = rest[endpoints[name]].origin if endpoints.has(name) else original.origin + original.basis.y * (end-origin).length()
			var rotation := Quaternion((tilt*(original_end-original.origin)).normalized(), (end-origin).normalized())
			var pose := Transform3D(Basis(rotation)*tilt*original.basis,origin)
			var parent: int = skeleton.get_bone_parent(i)
			var local: Transform3D = poses[skeleton.get_bone_name(parent)].affine_inverse()*pose if parent >= 0 else pose
			poses[name] = pose
			animation.rotation_track_insert_key(tracks[name][0],cycle*animation.length,local.basis.get_rotation_quaternion())
			animation.position_track_insert_key(tracks[name][1],cycle*animation.length,local.origin)
	return animation
