extends MeshInstance3D
# A leash, from the hand that holds it to the ring on the dog's collar. It hangs in a bow while there is slack in it and pulls
# straight when the dog is at its end. All of them share a few meshes and one material for each color.
const LONG := 1.28           # m
const DEEP := .34            # m: the deepest bow
const BOWS := 22             # meshes, from straight to the deepest one
const THICK := .008
const PALM := .07            # m from the wrist to the middle of the hand
const HAND := Vector3(.25, .95, -.1)       # of somebody without a skeleton
const NECK := Vector3(0, .42, -.12)
const AGAIN := 40            # steps until it looks for a hand again
static var _bows := {}
static var _dyes := {}
var _hand: Skeleton3D
var _wrist := -1
var _neck: Skeleton3D
var _ring := -1
var _later := 0

func _init(color := Color("c8402f")):
	name = "Leash"
	visibility_range_end = 50.0
	mesh = _bow(0)
	dye(color)

func dye(color: Color):
	if not _dyes.has(color):
		var m := StandardMaterial3D.new()
		m.albedo_color = color
		m.roughness = .9
		_dyes[color] = m
	material_override = _dyes[color]

# Every step. Whoever walks the dog holds it on that side of the body.
func hold(person: Node3D, dog: Node3D):
	_later -= 1
	if not (is_instance_valid(_hand) and is_instance_valid(_neck) and dog.is_ancestor_of(_neck)) and _later <= 0:
		_later = AGAIN
		_find_hand(person)
		_find_ring(dog)
	var from := person.global_transform * HAND
	if is_instance_valid(_hand): from = _hand.global_transform * (_hand.get_bone_global_pose(_wrist) * (Vector3.UP * PALM))
	span(from, ring(dog))

# Its other end is tied to something, or in a hand that somebody else looks after.
func tie(to: Vector3, dog: Node3D):
	if not is_instance_valid(_neck): _find_ring(dog)
	span(to, ring(dog))

# The ring on its collar, wherever the clip has it.
func ring(dog: Node3D) -> Vector3:
	return _neck.global_transform * _neck.get_bone_global_pose(_ring).origin if is_instance_valid(_neck) and dog.is_ancestor_of(_neck) else dog.global_transform * NECK

func span(from: Vector3, to: Vector3):
	var long := from.distance_to(to)
	if long < .05: return
	var along := (to - from) / long
	var down := Vector3.DOWN.slide(along)
	down = down.normalized() if down.length() > .02 else along.cross(Vector3.RIGHT).normalized()
	global_transform = Transform3D(Basis(along.cross(down), along * long, down), (from + to) * .5)
	var bow := _bow(roundi(minf(sqrt(maxf(0.0, .375 * long * (LONG - long))), DEEP) / DEEP * (BOWS - 1)))
	if mesh != bow: mesh = bow

func _find_ring(dog: Node3D):
	_neck = null
	for sk: Skeleton3D in dog.find_children("*", "Skeleton3D", true, false):
		_ring = sk.find_bone("leash_attach")
		if _ring < 0: continue
		_neck = sk
		return

func _find_hand(person: Node3D):
	_hand = null
	for sk: Skeleton3D in person.find_children("*", "Skeleton3D", true, false):
		for bone in ["hand.L", "hand.R"]:
			_wrist = sk.find_bone(bone)
			if _wrist < 0 or (person.global_transform.affine_inverse() * sk.global_transform * sk.get_bone_global_rest(_wrist)).origin.x < 0.0: continue
			_hand = sk
			return

# From -.5 to .5 along Y, so that its scale is its length; the bow hangs along Z.
static func _bow(i: int) -> ArrayMesh:
	if _bows.has(i): return _bows[i]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var sides := 5
	var steps := 1 if i == 0 else 12
	for s in steps + 1:
		var t := float(s) / steps
		for k in sides:
			var round_ := Vector3(cos(TAU * k / sides), 0, sin(TAU * k / sides))
			st.set_normal(round_)
			st.add_vertex(round_ * THICK + Vector3(0, t - .5, 4.0 * t * (1.0 - t) * DEEP * i / (BOWS - 1)))
	for s in steps:
		for k in sides:
			var a := s * sides + k
			var b := s * sides + (k + 1) % sides
			for corner in [a, b, a + sides, b, b + sides, a + sides]: st.add_index(corner)
	_bows[i] = st.commit()
	return _bows[i]
