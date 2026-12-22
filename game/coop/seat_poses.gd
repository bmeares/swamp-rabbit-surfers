extends RefCounted
# What somebody does in the seat of a friend's trishaw. Baked on the rider's own bones like the poses at home (home/poses.gd),
# for a hip height of 0.98 m: x to her right, forward is -Z. A clip with a side has 1 (right) or -1 (left) at its end.
const POSES := preload("res://home/poses.gd")
const LIBRARY := "seat"
const LENGTH := {"ride": 7.0, "hold": 7.0, "photo": 1.2, "show": 1.2, "wave1": .9, "wave-1": .9, "pick1": 1.0, "pick-1": 1.0}
const ONCE := ["pick1", "pick-1"]        # these end; the others go round
const KEYS := 14
static var _baked := {}

# One clip a call, so that nobody has to wait for all of them. True when they are all there.
static func install(p: Node) -> bool:
	var animator: AnimationPlayer = p.get("rider_anim")
	var skeleton: Skeleton3D = p.get("rider_skel")
	if animator == null or skeleton == null: return true
	if animator.has_animation_library(LIBRARY): return true
	var path := String(animator.get_node(animator.root_node).get_path_to(skeleton))
	var signature := path
	for i in skeleton.get_bone_count(): signature += str(skeleton.get_bone_global_rest(i).origin)
	var library: AnimationLibrary = _baked.get_or_add(signature, AnimationLibrary.new())
	for clip: String in LENGTH:
		if library.has_animation(clip): continue
		library.add_animation(clip, _bake(skeleton, path, clip))
		return false
	animator.add_animation_library(LIBRARY, library)
	return true

static func _bake(skeleton: Skeleton3D, path: String, clip: String) -> Animation:
	var animation := Animation.new()
	animation.length = LENGTH[clip]
	animation.loop_mode = Animation.LOOP_NONE if clip in ONCE else Animation.LOOP_LINEAR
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
		POSES._key(animation, skeleton, rest, tracks, _shape(clip, t), scale, t * animation.length)
	return animation

# Everybody sits the same way; only the hands, the head and a little of the back tell what they are doing.
static func _shape(clip: String, t: float) -> Dictionary:
	var wave := sin(t * TAU)
	var breath := sin(t * TAU * 2.0)
	var lap := [Vector3(.13, .71 + .004 * breath, -.27), Vector3(-.13, .71 + .004 * breath, -.25)]
	var shape := {"hips": Vector3(0, .58, 0), "lean": -.12 + .012 * breath, "nod": .03, "turn": .34 * wave * absf(wave),
		"ankles": [Vector3(.12, .12, -.50), Vector3(-.13, .12, -.44)], "toes": .0, "knees": Vector3(0, 1, -1), "hands": lap, "elbows": Vector3(.8, -.5, .7)}
	var side := -1.0 if clip.ends_with("-1") else 1.0
	var hand := 0 if side > 0.0 else 1       # the first of the two hands is the one on the right
	match clip.trim_suffix("-1").trim_suffix("1"):
		"hold":      # flowers in both hands, and a look at them now and then
			shape.hands = [Vector3(.055, .80 + .005 * breath, -.300), Vector3(-.045, .765 + .005 * breath, -.300)]
			shape.nod = .10 + .10 * maxf(0.0, -wave)
		"wave":
			shape.hands[hand] = Vector3(side * (.40 + .13 * wave), 1.47 - .03 * absf(wave), -.16)
			shape.turn = side * -.42
			shape.lean = -.03
			shape.nod = -.03
		"pick":      # over the edge, down to the flowers, and back with one
			var out := sin(t * PI)
			shape.hands[hand] = lap[hand].lerp(Vector3(side * .74, .40, -.34), smoothstep(0.0, .85, out))
			shape.lean = -.12 + .42 * out
			shape.turn = side * -.62 * out
			shape.nod = .03 + .22 * out
		"photo", "show":     # one arm holds the phone out (snapshot.gd FROM), the other one says hello, or holds the flowers
			shape.hands = [Vector3(.54, 1.00 + .006 * breath, -.48), Vector3(-.43 - .09 * wave, 1.44 - .02 * absf(wave), -.20)]
			if clip == "show": shape.hands[1] = Vector3(-.045, .775 + .005 * breath, -.300)
			shape.lean = .02
			shape.nod = -.05
			shape.turn = 0.0
	return shape
