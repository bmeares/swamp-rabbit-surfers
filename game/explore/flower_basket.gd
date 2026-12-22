extends RefCounted
# The wicker basket on the rack behind her saddle, with what she has picked beside the trail (explore/trail_finds.gd). Five
# bunches fill it. It is only there while there are flowers in it, and it makes room for bread, a pizza or a crate.
const ART := "res://explore/art/"
const KIT = preload("res://home/decor_kit.gd")
const BLOSSOMS = preload("res://explore/blossoms.gdshader")
const FULL := 5
const PLACE := Vector3(0, .80, .69)      # on the rack of the touring bike (player.show_bread_bag puts the bread there)
const SPOTS := [Vector3(.052, .105, .058), Vector3(-.060, .105, .040), Vector3(.008, .112, -.066), Vector3(.076, .100, -.040), Vector3(-.052, .100, -.036)]
static var _art := {}
static var _soft: ShaderMaterial

static func art(id: String) -> Mesh:
	if not _art.has(id): _art[id] = load(ART + id + ".res")
	return _art[id]

static func soft() -> ShaderMaterial:
	if _soft == null:
		_soft = ShaderMaterial.new()
		_soft.shader = BLOSSOMS
	return _soft

static func _thing(id: String, paint: Material, seen := 60.0) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	m.mesh = art(id)
	m.material_override = paint
	m.visibility_range_end = seen
	return m

static func bunch(kind: String) -> MeshInstance3D: return _thing("bunch_" + kind, soft())

# As she gives it away, or in the vase on her table (home/flowers.gd): five bunches out of one hand or one neck, at that height.
static func bouquet(vessel: Node3D, stems: PackedStringArray, height: float) -> Node3D:
	for i in stems.size():
		var b := bunch(stems[i])
		var turn := i * TAU / maxi(1, stems.size() - 1)
		var out := Vector3(cos(turn), 0, sin(turn))
		b.position = Vector3(0, height, 0)
		if i: b.transform = Transform3D(Basis(Vector3.UP.cross(out), .46) * Basis(Vector3.UP, turn), b.position + out * .022 + Vector3.DOWN * .02)
		vessel.add_child(b)
	return vessel

static func build(stems: Array) -> Node3D:
	var basket := _thing("basket", KIT.materials()[0])
	basket.name = "FlowerBasket"
	for i in mini(stems.size(), FULL): _add(basket, str(stems[i]), i)
	return basket

static func _add(basket: Node3D, kind: String, i: int) -> Node3D:
	var b := bunch(kind)
	b.name = "Bunch%d" % i
	b.position = SPOTS[i]
	b.rotation = Vector3(SPOTS[i].z * 4.4, i * 1.9, -SPOTS[i].x * 4.4)
	basket.add_child(b)
	return b

static func on(p: Node3D) -> Node3D:
	return p.visual.get_node_or_null("FlowerBasket") if is_instance_valid(p.get("visual")) else null

# Bring her rack up to date. The body on her wheels is built anew now and then, and the basket goes with it.
static func dress(p: Node3D, stems: Array, room: bool):
	if not is_instance_valid(p.get("visual")): return
	var there := on(p)
	var wanted: bool = room and not stems.is_empty() and p.visual.has_meta("touring") and p.mode in ["bike", "ebike"] and not p.visual.has_node("BreadBag")
	if not wanted:
		if there: there.queue_free()
	elif there == null:
		there = build(stems)
		there.position = PLACE
		p.visual.add_child(there)

# One more bunch lands in it.
static func fill(p: Node3D, stems: Array, calm: bool):
	var there := on(p)
	if there == null: return
	for i in FULL:
		var old: MeshInstance3D = there.get_node_or_null("Bunch%d" % i)
		if old and (i >= stems.size() or old.mesh != art("bunch_" + str(stems[i]))):
			there.remove_child(old)
			old.queue_free()
			old = null
		if old == null and i < stems.size():
			var b := _add(there, str(stems[i]), i)
			if calm: continue
			b.scale = Vector3.ONE * .4
			b.create_tween().tween_property(b, "scale", Vector3.ONE, .38).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
