extends RefCounted
# Rest-proportion IK clips, shared by both rider LODs. Stance feet travel backward
# at a constant rate; swing feet lift and ease forward instead of skating in sine waves.
static var libraries := {}
const GAITS := {"walk":[.32,.58,1.0], "run":[.38,.27,.72], "sprint":[.43,.20,.62]}

# Changing pace keeps the same leading foot. Restarting every gait at zero
# makes a walk/run/sprint crossfade plant the same foot twice, especially when
# Story movement crosses the walk threshold or releases sprint mid-stride.
static func transition_phase(animator: AnimationPlayer, next_clip: String) -> float:
	if animator == null or not next_clip.begins_with("motion/") or not GAITS.has(next_clip.trim_prefix("motion/")): return -1.0
	var current := animator.current_animation
	if not current.begins_with("motion/") or not GAITS.has(current.trim_prefix("motion/")): return -1.0
	var length := animator.current_animation_length
	return fposmod(animator.current_animation_position / length, 1.0) if length > 0.0 else -1.0

static func restore_phase(animator: AnimationPlayer, clip: String, phase: float):
	if animator == null or phase < 0.0 or not animator.has_animation(clip): return
	# Let normal playback evaluate the crossfade. An immediate seek evaluation
	# here would apply a pose before the current frame's animation blend.
	animator.seek(phase * animator.get_animation(clip).length, false)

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
		for clip in ["walk", "run", "sprint", "fall", "land", "slide", "chute", "swing"]:
			library.add_animation(clip, bake(skeleton, path, clip))
		for clip in ["jump_rise", "jump_fall", "jump_land", "jump_land_soft"]:
			library.add_animation(clip, bake_air(skeleton, path, clip))
		for clip in SKATE:  # b40 MOVE: skating stance, cruise strokes and the speed-skater sprint
			library.add_animation(clip, bake_skate(skeleton, path, clip))
		libraries[signature] = library
	if animator.has_animation_library("motion"): animator.remove_animation_library("motion")
	animator.add_animation_library("motion", libraries[signature])

static func bake(skeleton: Skeleton3D, path: String, clip: String) -> Animation:
	var animation := Animation.new()
	animation.length = {"walk":1.0,"run":.72,"sprint":.62,"fall":.6,"land":.22,"slide":1.8,"chute":2.2,"swing":3.121}[clip]
	animation.loop_mode = Animation.LOOP_NONE if clip in ["land","slide","chute"] else Animation.LOOP_LINEAR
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
		var lift: float = {"walk":.12,"run":.42,"sprint":.50}.get(clip,.12) * scale
		var stance: float = GAITS[clip][1] if moving else .5
		var lean: float = {"walk":.035,"run":.16,"sprint":.22,"fall":.08,"land":.12}.get(clip,0.0)
		var hips: Vector3 = rest.hips.origin
		hips.y -= ({"walk":.06,"run":.115,"sprint":.145}.get(clip,.10)) * scale
		if moving:
			var reach: float = rest["thigh.L"].origin.distance_to(rest["shin.L"].origin) + rest["shin.L"].origin.distance_to(rest["foot.L"].origin) - .001
			hips.y = minf(hips.y, rest["foot.L"].origin.y + sqrt(reach*reach-amplitude*amplitude)-.013*scale)
			if clip == "walk":
				hips.y += .012 * scale * cos(phase * 2)
			else:
				# A short flight between alternating contacts gives running its bounce.
				var flight := clampf((fposmod(cycle, .5) - stance) / (.5 - stance), 0.0, 1.0)
				hips.y += (.055 if clip == "run" else .075) * scale * sin(flight * PI)
		if clip == "land": hips.y = rest.hips.origin.y - .14 * scale * sin(cycle * PI)
		if clip in ["swing","slide","chute"]:
			hips.y = .58
			lean = -.047*sin(phase) if clip=="swing" else -.127*sin(phase*.5)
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
			var toe_pitch := 0.0
			if moving:
				if t < stance:
					ankle.z += lerpf(-amplitude, amplitude, t/stance)
				else:
					var swing := (t-stance)/(1-stance)
					ankle.z += lerpf(amplitude,-amplitude,smoothstep(0,1,swing))
					if clip == "walk":
						ankle.y += lift*sin(swing*PI)
					else:
						# Heel folds up behind the hip, then the knee drives forward.
						ankle.y += lift * pow(sin(swing * PI), .75)
						toe_pitch = -.65 * sin(swing * PI)
			elif clip == "fall": ankle += Vector3(0,.08,.08)*scale
			var l1: float = rest["thigh."+side].origin.distance_to(rest["shin."+side].origin)
			var l2: float = rest["shin."+side].origin.distance_to(rest["foot."+side].origin)
			var knee_pole := Vector3.FORWARD
			if clip in ["slide","chute"]:
				# Logan has a short timed run. Unity's clip is sampled by the
				# rider's distance on the bed. Aim the shins along the gradient
				# one half leg ahead and lift the heels on the level runout.
				var landing := smoothstep(.86,1.,cycle)
				var reach := (l1+l2)*.971
				var descent := .475*pow(maxf(0.,sin(cycle*PI)),2.5)
				if clip=="chute":
					var along := minf(cycle / .875,1.)
					descent = atan(.76*maxf(.951-along,0.))-.163
					landing = clampf((cycle-.875)*8.,0.,1.)
				ankle = hip+Vector3(0.,-sin(descent),-cos(descent))*reach
				ankle = ankle.lerp(hip+Vector3(0.,-.431,-.426)*scale,landing)
				knee_pole = Vector3(0.,.9,-.7)
				toe_pitch = (1.127-descent)*(1.-landing)
			elif clip=="swing":
				ankle = hip + Vector3(0.,-.339+.056*sin(phase),-.557-.097*sin(phase))*scale
				toe_pitch = .305+.105*sin(phase)
			if hip.distance_to(ankle) > l1+l2-.001: ankle = hip + (ankle-hip).normalized()*(l1+l2-.001)
			positions["thigh."+side] = hip
			positions["shin."+side] = joint(hip,ankle,l1,l2,knee_pole)
			positions["foot."+side] = ankle
			positions["toe."+side] = ankle + Basis(Vector3.RIGHT, toe_pitch) * (rest["toe."+side].origin-rest["foot."+side].origin)
			ends["toe."+side] = positions["toe."+side] + Vector3(0,-.01,-.09)*scale
			var shoulder: Vector3 = neck + torso*(rest["upper_arm."+side].origin-rest.neck.origin)
			var swing: float = sin(phase + (0 if side == "L" else PI))
			var wrist := shoulder + Vector3(sign*.06,-.44 if clip == "walk" else -.32,.20*swing if moving else -.12)*scale
			if clip in ["run", "sprint"]:
				wrist = shoulder + Vector3(sign * .09, -.19, -.10 + (.28 if clip == "run" else .34) * swing) * scale
			if clip == "fall": wrist = shoulder + Vector3(sign*.18,-.26,-.12)*scale
			if clip=="swing":
				wrist = Vector3(sign*.421,1.019,-.037)
			elif clip in ["slide","chute"]:
				var joy := sin(PI*cycle)
				wrist = shoulder+Vector3(sign*(.184+.074*joy),-.268+.506*joy,-.151)*scale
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


# On-foot jumps use actual vertical speed to sample these poses. The first
# quarter of the rise extends out of takeoff, then the knees gather beneath the
# hips. Descent opens the legs and arms for contact; landing absorbs once.
# Every coordinate is in the rider's own rest proportions, with no root motion.
const AIR_POSES := {
	"takeoff":{"drop":.09,"lean":.12,"lift":.015,"back":.015,"split":.015,"arms":.09,"hands_y":-.36,"hands_z":.06,"toe":.10,"shift":.015},
	"extend":{"drop":.015,"lean":-.03,"lift":.07,"back":.10,"split":.04,"arms":.10,"hands_y":-.10,"hands_z":-.18,"toe":.34,"shift":0.0},
	"tuck":{"drop":.08,"lean":.11,"lift":.34,"back":.16,"split":.065,"arms":.13,"hands_y":-.16,"hands_z":-.23,"toe":-.12,"shift":-.015},
	"apex":{"drop":.06,"lean":.065,"lift":.22,"back":.08,"split":.035,"arms":.26,"hands_y":-.22,"hands_z":-.15,"toe":.04,"shift":-.01},
	"brace":{"drop":.055,"lean":.08,"lift":.035,"back":-.035,"split":.035,"arms":.32,"hands_y":-.25,"hands_z":-.14,"toe":-.12,"shift":.015},
	"contact":{"drop":.08,"lean":.10,"lift":0.0,"back":0.0,"split":.02,"arms":.28,"hands_y":-.29,"hands_z":-.13,"toe":0.0,"shift":0.0},
	"absorb":{"drop":.15,"lean":.20,"lift":0.0,"back":0.0,"split":.02,"arms":.32,"hands_y":-.26,"hands_z":-.18,"toe":0.0,"shift":.025},
	"soft":{"drop":.105,"lean":.14,"lift":0.0,"back":0.0,"split":.02,"arms":.24,"hands_y":-.31,"hands_z":-.11,"toe":0.0,"shift":.01},
	"settle":{"drop":.035,"lean":.025,"lift":0.0,"back":0.0,"split":0.0,"arms":.085,"hands_y":-.44,"hands_z":-.02,"toe":0.0,"shift":0.0},
}

static func air_shape(clip: String, progress: float) -> Dictionary:
	progress = clampf(progress,0.0,1.0)
	var keys: Array
	if clip == "jump_rise":keys = [[0.0,"takeoff"],[.24,"extend"],[.66,"tuck"],[1.0,"apex"]]
	elif clip == "jump_fall":keys = [[0.0,"apex"],[.65,"brace"],[1.0,"contact"]]
	else:keys = [[0.0,"contact"],[.24,"soft" if clip == "jump_land_soft" else "absorb"],[1.0,"settle"]]
	var lower: Array = keys[0]
	var upper: Array = keys[1]
	for i in range(1,keys.size()):
		upper = keys[i]
		if progress <= float(upper[0]):break
		lower = upper
	var blend := smoothstep(float(lower[0]),float(upper[0]),clampf(progress,0.0,1.0))
	var shape := {}
	for key in AIR_POSES[lower[1]]:
		shape[key] = lerpf(float(AIR_POSES[lower[1]][key]),float(AIR_POSES[upper[1]][key]),blend)
	return shape

static func bake_air(skeleton: Skeleton3D, path: String, clip: String) -> Animation:
	var animation := Animation.new()
	animation.length = 1.0 # normalized phase; jump_motion.gd supplies the real timing
	animation.loop_mode = Animation.LOOP_NONE
	var rest := {}
	var tracks := {}
	for i in skeleton.get_bone_count():
		var name := skeleton.get_bone_name(i)
		rest[name] = skeleton.get_bone_global_rest(i)
		var rotation_track := animation.add_track(Animation.TYPE_ROTATION_3D)
		var position_track := animation.add_track(Animation.TYPE_POSITION_3D)
		animation.track_set_path(rotation_track,NodePath(path + ":" + name))
		animation.track_set_path(position_track,NodePath(path + ":" + name))
		tracks[name] = [rotation_track,position_track]
	var endpoints := {"hips":"spine","spine":"neck","neck":"head"}
	for side in ["L","R"]:
		for pair in [["upper_arm","forearm"],["forearm","hand"],["thigh","shin"],["shin","foot"],["foot","toe"]]:endpoints[pair[0]+"."+side] = pair[1]+"."+side
	var scale: float = rest.hips.origin.y / .98
	for frame in 49:
		var progress := frame / 48.0
		var pose := air_shape(clip,progress)
		var hips: Vector3 = rest.hips.origin + Vector3(0,-float(pose.drop),float(pose.shift))*scale
		var lower := Basis(Vector3.RIGHT,-float(pose.lean)*.35)
		var torso := Basis(Vector3.RIGHT,-float(pose.lean))
		var spine: Vector3 = hips + lower*(rest.spine.origin-rest.hips.origin)
		var neck: Vector3 = spine + torso*(rest.neck.origin-rest.spine.origin)
		# Keep the eyes up while the trunk gathers and absorbs the contact.
		var head: Vector3 = neck + Basis(Vector3.RIGHT,-float(pose.lean)*.25)*(rest.head.origin-rest.neck.origin)
		var positions := {"hips":hips,"spine":spine,"neck":neck,"head":head}
		var ends := {"head":head + Vector3.UP*.23*scale}
		for side in ["L","R"]:
			var sign := 1.0 if side == "L" else -1.0
			var hip: Vector3 = hips + rest["thigh."+side].origin-rest.hips.origin
			var ankle: Vector3 = rest["foot."+side].origin + Vector3(0,float(pose.lift)*(1.0+sign*.10),float(pose.back)+sign*float(pose.split))*scale
			var upper: float = rest["thigh."+side].origin.distance_to(rest["shin."+side].origin)
			var lower_leg: float = rest["shin."+side].origin.distance_to(rest["foot."+side].origin)
			if hip.distance_to(ankle) > upper+lower_leg-.001:ankle = hip+(ankle-hip).normalized()*(upper+lower_leg-.001)
			var foot := Basis(Vector3.RIGHT,float(pose.toe))
			positions["thigh."+side] = hip
			positions["shin."+side] = joint(hip,ankle,upper,lower_leg,Vector3.FORWARD)
			positions["foot."+side] = ankle
			positions["toe."+side] = ankle + foot*(rest["toe."+side].origin-rest["foot."+side].origin)
			ends["toe."+side] = positions["toe."+side]+foot*Vector3(0,-.01,-.09)*scale
			var shoulder: Vector3 = neck+torso*(rest["upper_arm."+side].origin-rest.neck.origin)
			var wrist := shoulder + Vector3(sign*float(pose.arms),float(pose.hands_y)+sign*float(pose.lift)*.08,float(pose.hands_z)-sign*float(pose.split)*.4)*scale
			upper = rest["upper_arm."+side].origin.distance_to(rest["forearm."+side].origin)
			var forearm: float = rest["forearm."+side].origin.distance_to(rest["hand."+side].origin)
			if shoulder.distance_to(wrist) > upper+forearm-.001:wrist = shoulder+(wrist-shoulder).normalized()*(upper+forearm-.001)
			positions["upper_arm."+side] = shoulder
			positions["forearm."+side] = joint(shoulder,wrist,upper,forearm,Vector3.BACK+Vector3(sign*.25,0,0))
			positions["hand."+side] = wrist
			ends["hand."+side] = wrist+(wrist-positions["forearm."+side]).normalized()*.09*scale
		_key(animation,skeleton,rest,tracks,endpoints,positions,ends,progress)
	return animation


# b40 MOVE (Bennett: "skating stance; sprinting, an exaggerated speed-skater motion"). Per clip:
#   len s, crouch (hips drop, x hip height), lean (torso pitch, rad), out / back (push foot travel to the side and
#   back, x hip height), lift (recovery foot), sway (hips over the gliding leg), splay (push skate toes out, rad),
#   arms 0 relaxed .. 1 the full side-to-side speed-skater swing.
# Each leg: glide under the body (0-.30), push out sideways and back on its edge (.30-.65), lift and swing back in
# (.65-1). The legs are half a cycle apart, so one skate is always down while the other pushes or recovers.
const SKATE := {
	"skate_stand":  {"len": 2.0, "crouch": .09, "lean": .16, "out": 0.0, "back": 0.0, "lift": 0.0, "sway": 0.0, "splay": .12, "arms": 0.0},
	"skate":        {"len": 1.2, "crouch": .14, "lean": .34, "out": .22, "back": .13, "lift": .07, "sway": .05, "splay": .32, "arms": .25},
	"skate_sprint": {"len": 1.0, "crouch": .32, "lean": .95, "out": .42, "back": .24, "lift": .15, "sway": .09, "splay": .50, "arms": 1.0},
}
const GLIDE := .30
const PUSH := .65

static func bake_skate(skeleton: Skeleton3D, path: String, clip: String) -> Animation:
	var k: Dictionary = SKATE[clip]
	var animation := Animation.new()
	animation.length = k.len
	animation.loop_mode = Animation.LOOP_LINEAR
	var rest := {}
	var tracks := {}
	for i in skeleton.get_bone_count():
		var name := skeleton.get_bone_name(i)
		rest[name] = skeleton.get_bone_global_rest(i)
		var rotation_track := animation.add_track(Animation.TYPE_ROTATION_3D)
		var position_track := animation.add_track(Animation.TYPE_POSITION_3D)
		animation.track_set_path(rotation_track, NodePath(path + ":" + name))
		animation.track_set_path(position_track, NodePath(path + ":" + name))
		tracks[name] = [rotation_track, position_track]
	var endpoints := {"hips":"spine","spine":"neck","neck":"head"}
	for side in ["L","R"]:
		for pair in [["upper_arm","forearm"],["forearm","hand"],["thigh","shin"],["shin","foot"],["foot","toe"]]: endpoints[pair[0]+"."+side] = pair[1]+"."+side
	var scale: float = rest.hips.origin.y / .98
	var frames := 9 if clip == "skate_stand" else 33
	for frame in frames:
		var cycle := frame / float(frames - 1)
		var hips: Vector3 = rest.hips.origin
		hips.y -= float(k.crouch) * scale
		hips.y += .010 * scale * cos(cycle * TAU * 2.0) * minf(1.0, float(k.out) * 4.0)  # a dip on every push
		hips.x += float(k.sway) * scale * cos(TAU * (cycle - .15))                       # over the gliding leg
		var lean: float = k.lean
		var lower := Basis(Vector3.RIGHT, -lean * .55)
		var torso := Basis(Vector3.RIGHT, -lean) * Basis(Vector3.FORWARD, -float(k.sway) * 1.6 * cos(TAU * (cycle - .15)))
		var spine: Vector3 = hips + lower * (rest.spine.origin - rest.hips.origin)
		var neck: Vector3 = spine + torso * (rest.neck.origin - rest.spine.origin)
		var head: Vector3 = neck + torso * (rest.head.origin - rest.neck.origin)
		var positions := {"hips":hips,"spine":spine,"neck":neck,"head":head}
		var ends := {"head": head + Basis(Vector3.RIGHT, -lean * .2) * Vector3.UP * .23 * scale}  # eyes up the trail
		for side in ["L","R"]:
			var sign := 1.0 if side == "L" else -1.0
			var t := fposmod(cycle + (0.0 if side == "L" else .5), 1.0)
			var hip: Vector3 = hips + rest["thigh."+side].origin - rest.hips.origin
			var foot_rest: Vector3 = rest["foot."+side].origin
			var base_x: float = absf(foot_rest.x) - .02 * scale
			var out := 0.0     # 0..1 of the push reach
			var lift := 0.0
			var z := 0.0
			if float(k.out) <= 0.0:  # standing: feet a little apart, one a touch ahead
				base_x += .03 * scale
				z = (-.05 if side == "L" else .04) * scale
			elif t < GLIDE:
				z = lerpf(-.04, .02, t / GLIDE) * scale
			elif t < PUSH:
				out = smoothstep(0.0, 1.0, (t - GLIDE) / (PUSH - GLIDE))
				z = (.02 * scale) + float(k.back) * scale * out
			else:
				var r := (t - PUSH) / (1.0 - PUSH)
				var e := smoothstep(0.0, 1.0, r)
				out = 1.0 - e
				z = lerpf(.02 * scale + float(k.back) * scale, -.04 * scale, e)
				lift = float(k.lift) * scale * sin(r * PI)
			var ankle := Vector3(sign * (base_x + float(k.out) * scale * out), foot_rest.y + lift, foot_rest.z + z)
			var l1: float = rest["thigh."+side].origin.distance_to(rest["shin."+side].origin)
			var l2: float = rest["shin."+side].origin.distance_to(rest["foot."+side].origin)
			if hip.distance_to(ankle) > l1 + l2 - .001: ankle = hip + (ankle - hip).normalized() * (l1 + l2 - .001)
			var splay := Basis(Vector3.UP, -sign * (float(k.splay) * (0.35 + 0.65 * out)))  # toes out, most on the push
			positions["thigh."+side] = hip
			positions["shin."+side] = joint(hip, ankle, l1, l2, (Vector3.FORWARD + Vector3(sign * .35, 0, 0)).normalized())
			positions["foot."+side] = ankle
			positions["toe."+side] = ankle + splay * (rest["toe."+side].origin - rest["foot."+side].origin)
			ends["toe."+side] = positions["toe."+side] + splay * Vector3(0, -.01, -.09) * scale
			# arms: w = 1 while this side's leg is mid-push (that arm swings back and up), -1 while the other leg pushes
			# (it swings forward across the chest). Relaxed arms hang a little out with a small swing.
			var shoulder: Vector3 = neck + torso * (rest["upper_arm."+side].origin - rest.neck.origin)
			var w := cos(TAU * (t - (GLIDE + PUSH) * .5))
			var u := (w + 1.0) * .5
			var relaxed := Vector3(sign * (.11 + .03 * u), -.40, .10 * w * float(k.arms) * 2.0 - .03)
			var front := Vector3(-sign * .10, -.36, -.24)
			var back := Vector3(sign * .17, -.02, .42)
			var swing := front.lerp(back, smoothstep(0.0, 1.0, u))
			var a: float = clampf((float(k.arms) - .25) / .75, 0.0, 1.0)
			var wrist: Vector3 = shoulder + relaxed.lerp(swing, a) * scale
			var upper: float = rest["upper_arm."+side].origin.distance_to(rest["forearm."+side].origin)
			var lower_arm: float = rest["forearm."+side].origin.distance_to(rest["hand."+side].origin)
			if shoulder.distance_to(wrist) > upper + lower_arm - .001: wrist = shoulder + (wrist - shoulder).normalized() * (upper + lower_arm - .001)
			positions["upper_arm."+side] = shoulder
			positions["forearm."+side] = joint(shoulder, wrist, upper, lower_arm, Vector3.BACK + Vector3(sign * .4, 0, 0))
			positions["hand."+side] = wrist
			ends["hand."+side] = wrist + (wrist - positions["forearm."+side]).normalized() * .09 * scale
		_key(animation, skeleton, rest, tracks, endpoints, positions, ends, cycle * animation.length)
	return animation

# Joint positions -> local bone rotations/positions (the same construction as bake()).
static func _key(animation: Animation, skeleton: Skeleton3D, rest: Dictionary, tracks: Dictionary, endpoints: Dictionary, positions: Dictionary, ends: Dictionary, time: float):
	var poses := {}
	for i in skeleton.get_bone_count():
		var name := skeleton.get_bone_name(i)
		var original: Transform3D = rest[name]
		var origin: Vector3 = positions.get(name, original.origin)
		var end: Vector3 = positions[endpoints[name]] if endpoints.has(name) else ends.get(name, origin + Vector3.UP)
		var original_end: Vector3 = rest[endpoints[name]].origin if endpoints.has(name) else original.origin + original.basis.y * (end - origin).length()
		var rotation := Quaternion((original_end - original.origin).normalized(), (end - origin).normalized())
		var pose := Transform3D(Basis(rotation) * original.basis, origin)
		var parent: int = skeleton.get_bone_parent(i)
		var local: Transform3D = poses[skeleton.get_bone_name(parent)].affine_inverse() * pose if parent >= 0 else pose
		poses[name] = pose
		animation.rotation_track_insert_key(tracks[name][0], time, local.basis.get_rotation_quaternion())
		animation.position_track_insert_key(tracks[name][1], time, local.origin)
