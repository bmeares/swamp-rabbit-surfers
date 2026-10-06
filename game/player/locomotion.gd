extends RefCounted
# Rest-proportion IK clips, shared by both rider LODs. Stance feet travel backward
# at a constant rate; swing feet lift and ease forward instead of skating in sine waves.
static var libraries := {}
const GAITS := {"walk":[.32,.58,1.0], "run":[.38,.27,.72], "sprint":[.43,.20,.62]}

static func cadence(skeleton: Skeleton3D, clip: String, speed: float) -> float:
	var gait: Array = GAITS[clip]
	var scale: float = skeleton.get_bone_global_rest(skeleton.find_bone("hips")).origin.y / .98
	return speed / (2.0 * gait[0] * scale / (gait[1] * gait[2]))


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
		for clip in ["walk", "run", "sprint", "fall", "land"]:
			library.add_animation(clip, bake(skeleton, path, clip))
		libraries[signature] = library
	if animator.has_animation_library("motion"): animator.remove_animation_library("motion")
	animator.add_animation_library("motion", libraries[signature])

static func bake(skeleton: Skeleton3D, path: String, clip: String) -> Animation:
	var animation := Animation.new()
	animation.length = {"walk":1.0,"run":.72,"sprint":.62,"fall":.6,"land":.22}[clip]
	animation.loop_mode = Animation.LOOP_NONE if clip == "land" else Animation.LOOP_LINEAR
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
		var moving := clip in ["walk","run","sprint"]
		var scale: float = rest.hips.origin.y / .98
		var amplitude: float = {"walk":.32,"run":.38,"sprint":.43}.get(clip,0.0) * scale
		var lift: float = {"walk":.12,"run":.23,"sprint":.3}.get(clip,.12) * scale
		var stance: float = GAITS[clip][1] if moving else .5
		var lean: float = {"walk":.035,"run":.10,"sprint":.17,"fall":.08,"land":.12}.get(clip,0.0)
		var hips: Vector3 = rest.hips.origin
		hips.y -= ({"walk":.06,"run":.115,"sprint":.145}.get(clip,.10)) * scale
		if moving:
			var reach: float = rest["thigh.L"].origin.distance_to(rest["shin.L"].origin) + rest["shin.L"].origin.distance_to(rest["foot.L"].origin) - .001
			hips.y = minf(hips.y, rest["foot.L"].origin.y + sqrt(reach*reach-amplitude*amplitude)-.013*scale)
			hips.y += .012 * scale * cos(phase * 2)
		if clip == "land": hips.y = rest.hips.origin.y - .14 * scale * sin(cycle * PI)
		var spine: Vector3 = hips + (rest.spine.origin-rest.hips.origin)
		var torso := Basis(Vector3.RIGHT, -lean)
		var neck: Vector3 = spine + torso * (rest.neck.origin-rest.spine.origin)
		var head: Vector3 = neck + torso * (rest.head.origin-rest.neck.origin)
		var positions := {"hips":hips,"spine":spine,"neck":neck,"head":head}
		var ends := {"head":head + Vector3.UP * .23 * scale}
		for side in ["L","R"]:
			var sign := 1.0 if side == "L" else -1.0
			var t := fposmod(cycle + (0.0 if side == "L" else .5), 1.0)
			var hip: Vector3 = hips + rest["thigh."+side].origin-rest.hips.origin
			var ankle: Vector3 = rest["foot."+side].origin
			if moving:
				if t < stance:
					ankle.z += lerpf(-amplitude, amplitude, t/stance)
				else:
					var swing := (t-stance)/(1-stance)
					ankle.z += lerpf(amplitude,-amplitude,smoothstep(0,1,swing))
					ankle.y += lift*sin(swing*PI)
			elif clip == "fall": ankle += Vector3(0,.08,.08)*scale
			var l1: float = rest["thigh."+side].origin.distance_to(rest["shin."+side].origin)
			var l2: float = rest["shin."+side].origin.distance_to(rest["foot."+side].origin)
			if hip.distance_to(ankle) > l1+l2-.001: ankle = hip + (ankle-hip).normalized()*(l1+l2-.001)
			positions["thigh."+side] = hip
			positions["shin."+side] = joint(hip,ankle,l1,l2,Vector3.FORWARD)
			positions["foot."+side] = ankle
			positions["toe."+side] = ankle + rest["toe."+side].origin-rest["foot."+side].origin
			ends["toe."+side] = positions["toe."+side] + Vector3(0,-.01,-.09)*scale
			var shoulder: Vector3 = neck + torso*(rest["upper_arm."+side].origin-rest.neck.origin)
			var swing: float = sin(phase + (0 if side == "L" else PI))
			var wrist := shoulder + Vector3(sign*.06,-.44 if clip == "walk" else -.32,.20*swing if moving else -.12)*scale
			if clip == "fall": wrist = shoulder + Vector3(sign*.18,-.26,-.12)*scale
			var upper: float = rest["upper_arm."+side].origin.distance_to(rest["forearm."+side].origin)
			var lower: float = rest["forearm."+side].origin.distance_to(rest["hand."+side].origin)
			if shoulder.distance_to(wrist) > upper+lower-.001: wrist=shoulder+(wrist-shoulder).normalized()*(upper+lower-.001)
			positions["upper_arm."+side] = shoulder
			positions["forearm."+side] = joint(shoulder,wrist,upper,lower,Vector3.BACK)
			positions["hand."+side] = wrist
			ends["hand."+side] = wrist + (wrist-positions["forearm."+side]).normalized()*.09*scale
		var poses := {}
		for i in skeleton.get_bone_count():
			var name := skeleton.get_bone_name(i)
			var original: Transform3D = rest[name]
			var origin: Vector3 = positions.get(name, original.origin)
			var end: Vector3 = positions[endpoints[name]] if endpoints.has(name) else ends.get(name, origin + Vector3.UP)
			var original_end: Vector3 = rest[endpoints[name]].origin if endpoints.has(name) else original.origin + original.basis.y * (end-origin).length()
			var rotation := Quaternion((original_end-original.origin).normalized(), (end-origin).normalized())
			var pose := Transform3D(Basis(rotation)*original.basis,origin)
			var parent: int = skeleton.get_bone_parent(i)
			var local: Transform3D = poses[skeleton.get_bone_name(parent)].affine_inverse()*pose if parent >= 0 else pose
			poses[name] = pose
			animation.rotation_track_insert_key(tracks[name][0],cycle*animation.length,local.basis.get_rotation_quaternion())
			animation.position_track_insert_key(tracks[name][1],cycle*animation.length,local.origin)
	return animation
