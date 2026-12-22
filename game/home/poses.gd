extends RefCounted
# How she sits, lies, plays and kneels at home and at her flower beds. The clips are baked on the rider's own bones, as
# player/locomotion.gd bakes the walk, so feet meet the floor and hands meet the keys on every build of the figure.
# All places are metres from the spot she stands on, forward is -Z, for a hip height of 0.98 m.
const MOTION = preload("res://player/locomotion.gd")
const LIBRARY := "home"
const LENGTH := {"sit": 6.0, "lounge": 6.0, "bed": 6.0, "stretch": 2.6, "rest_keys": 5.0, "play_keys": 1.3, "pet": 1.7, "kneel": 4.0, "sow": 1.5, "pour": 2.4, "hold": 4.0, "cup": 11.0, "basket": 4.0}
const KEYS := 16
static var _baked := {}

static func install(p: Node):
	var animator: AnimationPlayer = p.get("rider_anim")
	var skeleton: Skeleton3D = p.get("rider_skel")
	if animator == null or skeleton == null or animator.has_animation_library(LIBRARY): return
	var path := String(animator.get_node(animator.root_node).get_path_to(skeleton))
	var signature := path
	for i in skeleton.get_bone_count(): signature += str(skeleton.get_bone_global_rest(i).origin)
	if not _baked.has(signature):
		var library := AnimationLibrary.new()
		for clip in LENGTH: library.add_animation(clip, _bake(skeleton, path, clip))
		_baked[signature] = library
	animator.add_animation_library(LIBRARY, _baked[signature])

# {hips, lean (forward, rad), nod and turn of the head, ankles, toes (rad), knees (where they point), hands, elbows}
static func _shape(clip: String, t: float) -> Dictionary:
	var wave := sin(t * TAU)
	var slow := sin(t * TAU * 2.0)   # breathing
	match clip:
		"lounge":  # deep in the bean bag
			return {"hips": Vector3(0, .40, 0), "lean": -.60 + .010 * slow, "nod": .30, "turn": .22 * wave,
				"ankles": [Vector3(.16, .12, -.72), Vector3(-.13, .12, -.64)], "toes": .10, "knees": Vector3(0, 1, -.5),
				"hands": [Vector3(.10, .66 + .008 * slow, -.10), Vector3(-.09, .64 + .008 * slow, -.13)], "elbows": Vector3(.8, -.3, .4)}
		"bed":  # on her back, propped by the pillow, hands on the quilt
			return {"hips": Vector3(0, .10, 0), "lean": -1.26, "nod": .34, "turn": .16 * wave,
				"ankles": [Vector3(.11, .07, -.82), Vector3(-.09, .08, -.80)], "toes": 1.25, "knees": Vector3(0, 1, 0),
				"hands": [Vector3(.09, .33 + .010 * slow, .02), Vector3(-.10, .32 + .010 * slow, -.02)], "elbows": Vector3(1.2, -.5, .1)}
		"stretch":  # sitting up in bed, arms to the ceiling
			var up := sin(t * PI)
			return {"hips": Vector3(0, .12, 0), "lean": -.10 - .16 * up, "nod": -.20 * up, "turn": .10 * wave,
				"ankles": [Vector3(.11, .07, -.80), Vector3(-.09, .08, -.78)], "toes": 1.2, "knees": Vector3(0, 1, 0),
				"hands": [Vector3(.22 + .14 * up, .42 + .72 * up, -.22 + .22 * up), Vector3(-.22 - .14 * up, .42 + .76 * up, -.22 + .22 * up)],
				"elbows": Vector3(1, -.2, .3)}
		"rest_keys":  # at the piano, waiting for the next note
			return {"hips": Vector3(0, .58, 0), "lean": .10 + .008 * slow, "nod": .16, "turn": .12 * wave,
				"ankles": [Vector3(.13, .12, -.36), Vector3(-.12, .12, -.42)], "toes": .0, "knees": Vector3(0, 1, -1),
				"hands": [Vector3(.17, .885 + .004 * slow, -.37), Vector3(-.17, .885 + .004 * slow, -.37)], "elbows": Vector3(1.3, -.4, .2)}
		"play_keys":
			var left := absf(sin(t * TAU))
			var right := absf(cos(t * TAU))
			return {"hips": Vector3(0, .58, 0), "lean": .13 + .025 * wave, "nod": .14 + .05 * slow, "turn": .06 * wave,
				"ankles": [Vector3(.13, .12, -.36), Vector3(-.12, .12, -.42)], "toes": .0, "knees": Vector3(0, 1, -1),
				"hands": [Vector3(.17 + .05 * wave, .872 + .045 * left, -.38), Vector3(-.17 + .06 * wave, .872 + .045 * right, -.38)],
				"elbows": Vector3(1.3, -.4, .2)}
		"pet":  # on her knees, one hand along the cat's back
			return {"hips": Vector3(0, .34, .10), "lean": .50, "nod": .05, "turn": -.10,
				"ankles": [Vector3(.13, .08, .22), Vector3(-.12, .08, .24)], "toes": -2.5, "knees": Vector3(.25, -.4, -1),
				"hands": [Vector3(.17, .44, -.17), Vector3(-.05 + .03 * slow, .335 + .02 * absf(wave), -.50 + .09 * wave)], "elbows": Vector3(.8, .0, .6)}
		"kneel":  # both hands in the bed
			return {"hips": Vector3(0, .34, .10), "lean": .46 + .02 * slow, "nod": .16, "turn": .10 * wave,
				"ankles": [Vector3(.13, .08, .22), Vector3(-.12, .08, .24)], "toes": -2.5, "knees": Vector3(.25, -.4, -1),
				"hands": [Vector3(.13, .30 + .02 * slow, -.42), Vector3(-.13, .30 - .02 * slow, -.44)], "elbows": Vector3(.8, .0, .6)}
		"sow":  # seeds from the left hand with the right
			return {"hips": Vector3(0, .34, .10), "lean": .50, "nod": .16, "turn": .08 * wave,
				"ankles": [Vector3(.13, .08, .22), Vector3(-.12, .08, .24)], "toes": -2.5, "knees": Vector3(.25, -.4, -1),
				"hands": [Vector3(.10, .42, -.30), Vector3(-.06 + .20 * wave, .27 + .05 * absf(cos(t * TAU * 2.0)), -.50)], "elbows": Vector3(.8, .0, .6)}
		"pour":  # standing, the can in both hands
			return {"hips": Vector3(0, .955, .02), "lean": .20, "nod": .22, "turn": .05 * wave,
				"ankles": [Vector3(.15, .12, -.10), Vector3(-.14, .12, .10)], "toes": .0, "knees": Vector3(0, 0, -1),
				"hands": [Vector3(.03 + .07 * wave, .99, -.34), Vector3(-.12 + .07 * wave, 1.06, -.30)], "elbows": Vector3(.8, -.6, .5)}
		"cup":  # on a bench with a coffee in both hands, and now and then a sip
			var sip := smoothstep(.48, .60, t) * (1.0 - smoothstep(.78, .90, t))
			return {"hips": Vector3(0, .58, 0), "lean": -.10 + .010 * slow + .04 * sip, "nod": .10 - .24 * sip, "turn": .24 * wave * (1.0 - sip),
				"ankles": [Vector3(.12, .12, -.46), Vector3(-.13, .12, -.38)], "toes": .0, "knees": Vector3(0, 1, -1),
				"hands": [Vector3(.062 + .045 * sip, .80 + .004 * slow + .23 * sip, -.30 - .05 * sip), Vector3(-.062 - .045 * sip, .80 + .004 * slow + .23 * sip, -.30 - .05 * sip)],
				"elbows": Vector3(.9 - .3 * sip, -.6 - .5 * sip, .3)}
		"basket":  # a full basket, held by its sides
			return {"hips": Vector3(.012 * wave, .965, .01), "lean": -.06 + .010 * slow, "nod": .20, "turn": .16 * wave,
				"ankles": [Vector3(.12, .12, -.03), Vector3(-.12, .12, .05)], "toes": .0, "knees": Vector3(0, 0, -1),
				"hands": [Vector3(.215, .955 + .006 * slow, -.335), Vector3(-.215, .955 + .006 * slow, -.335)], "elbows": Vector3(.7, -.8, .5)}
		"hold":  # a bunch of flowers in both hands, and a good look at it
			return {"hips": Vector3(.012 * wave, .965, .01), "lean": -.02 + .010 * slow, "nod": .30, "turn": .10 * wave,
				"ankles": [Vector3(.12, .12, -.03), Vector3(-.12, .12, .05)], "toes": .0, "knees": Vector3(0, 0, -1),
				"hands": [Vector3(.045, .985 + .006 * slow, -.275), Vector3(-.05, .945 + .006 * slow, -.27)], "elbows": Vector3(.9, -.6, .4)}
	return {"hips": Vector3(0, .58, 0), "lean": -.13 + .012 * slow, "nod": .04, "turn": .26 * sin(t * TAU) * absf(sin(t * TAU)),   # sit
		"ankles": [Vector3(.12, .12, -.50), Vector3(-.13, .12, -.42)], "toes": .0, "knees": Vector3(0, 1, -1),
		"hands": [Vector3(.13, .71 + .004 * slow, -.27), Vector3(-.13, .71 + .004 * slow, -.25)], "elbows": Vector3(.8, -.5, .7)}

static func _bake(skeleton: Skeleton3D, path: String, clip: String) -> Animation:
	var animation := Animation.new()
	animation.length = LENGTH[clip]
	animation.loop_mode = Animation.LOOP_LINEAR
	var rest := {}
	var tracks := {}
	for i in skeleton.get_bone_count():
		var bone := skeleton.get_bone_name(i)
		rest[bone] = skeleton.get_bone_global_rest(i)
		var rotation := animation.add_track(Animation.TYPE_ROTATION_3D)
		var position := animation.add_track(Animation.TYPE_POSITION_3D)
		animation.track_set_path(rotation, NodePath(path + ":" + bone))
		animation.track_set_path(position, NodePath(path + ":" + bone))
		tracks[bone] = [rotation, position]
	var scale: float = rest.hips.origin.y / .98
	for k in KEYS + 1:
		var t := float(k) / KEYS
		_key(animation, skeleton, rest, tracks, _shape(clip, t), scale, t * animation.length)
	return animation

static func _key(animation: Animation, skeleton: Skeleton3D, rest: Dictionary, tracks: Dictionary, shape: Dictionary, scale: float, time: float):
	var hips: Vector3 = shape.hips * scale
	var torso := Basis(Vector3.RIGHT, -float(shape.lean))
	var spine: Vector3 = hips + torso * (rest.spine.origin - rest.hips.origin)
	var neck: Vector3 = spine + torso * (rest.neck.origin - rest.spine.origin)
	var head: Vector3 = neck + torso * Basis(Vector3.RIGHT, -float(shape.nod) * .4) * (rest.head.origin - rest.neck.origin)
	var at := {"hips": hips, "spine": spine, "neck": neck, "head": head}
	var to := {"hips": spine, "spine": neck, "neck": head, "head": head + torso * Basis(Vector3.RIGHT, -float(shape.nod)) * Vector3.UP * .2}
	for s in 2:
		var side: String = ["L", "R"][s]
		var mirror := 1.0 if s == 0 else -1.0
		var hip: Vector3 = hips + torso * (rest["thigh." + side].origin - rest.hips.origin) if float(shape.lean) < -.9 else hips + (rest["thigh." + side].origin - rest.hips.origin)
		var ankle: Vector3 = _reach(hip, shape.ankles[s] * scale, _span(rest, ["thigh", "shin", "foot"], side))
		var knee := _bend(rest, ["thigh", "shin", "foot"], side, hip, ankle, shape.knees, mirror)
		var toe: Vector3 = ankle + Basis(Vector3.RIGHT, float(shape.toes)) * (rest["toe." + side].origin - rest["foot." + side].origin)
		var shoulder: Vector3 = neck + torso * (rest["upper_arm." + side].origin - rest.neck.origin)
		var wrist: Vector3 = _reach(shoulder, shape.hands[s] * scale, _span(rest, ["upper_arm", "forearm", "hand"], side))
		var elbow := _bend(rest, ["upper_arm", "forearm", "hand"], side, shoulder, wrist, shape.elbows, mirror)
		at.merge({"thigh." + side: hip, "shin." + side: knee, "foot." + side: ankle, "toe." + side: toe,
			"upper_arm." + side: shoulder, "forearm." + side: elbow, "hand." + side: wrist})
		to.merge({"thigh." + side: knee, "shin." + side: ankle, "foot." + side: toe, "toe." + side: toe + (toe - ankle).normalized() * .09,
			"upper_arm." + side: elbow, "forearm." + side: wrist, "hand." + side: wrist + (wrist - elbow).normalized() * .09})
	var poses := {}
	for i in skeleton.get_bone_count():
		var bone := skeleton.get_bone_name(i)
		var original: Transform3D = rest[bone]
		var origin: Vector3 = at.get(bone, original.origin)
		var parent := skeleton.get_bone_parent(i)
		var before := _aim(rest, bone)
		var after: Vector3 = (to[bone] - origin).normalized() if to.has(bone) else before
		var pose := Transform3D(Basis(Quaternion(before, after)) * original.basis, origin)
		if bone == "head": pose.basis = Basis(after, float(shape.turn)) * pose.basis
		var local: Transform3D = poses[parent].affine_inverse() * pose if parent >= 0 else pose
		poses[i] = pose
		animation.rotation_track_insert_key(tracks[bone][0], time, local.basis.get_rotation_quaternion())
		animation.position_track_insert_key(tracks[bone][1], time, local.origin)

# The way a bone points at rest: to its next joint, or along itself at the end of a limb.
static func _aim(rest: Dictionary, bone: String) -> Vector3:
	var part := bone.get_slice(".", 0)
	var next: String = {"hips": "spine", "spine": "neck", "neck": "head", "upper_arm": "forearm", "forearm": "hand", "thigh": "shin", "shin": "foot", "foot": "toe"}.get(part, "")
	if next == "":
		if part == "head": return Vector3.UP
		if part == "toe": return (rest[bone].origin - rest["foot." + bone.get_slice(".", 1)].origin).normalized()
		return rest[bone].basis.y.normalized()
	if bone.contains("."): next += "." + bone.get_slice(".", 1)
	return (rest[next].origin - rest[bone].origin).normalized()

static func _span(rest: Dictionary, limb: Array, side: String) -> float:
	return rest[limb[0] + "." + side].origin.distance_to(rest[limb[1] + "." + side].origin) + rest[limb[1] + "." + side].origin.distance_to(rest[limb[2] + "." + side].origin) - .002

static func _reach(from: Vector3, to: Vector3, span: float) -> Vector3:
	return to if from.distance_to(to) <= span else from + (to - from).normalized() * span

static func _bend(rest: Dictionary, limb: Array, side: String, from: Vector3, to: Vector3, pole: Vector3, mirror: float) -> Vector3:
	return MOTION.joint(from, to, rest[limb[0] + "." + side].origin.distance_to(rest[limb[1] + "." + side].origin),
		rest[limb[1] + "." + side].origin.distance_to(rest[limb[2] + "." + side].origin), Vector3(pole.x * mirror, pole.y, pole.z))
