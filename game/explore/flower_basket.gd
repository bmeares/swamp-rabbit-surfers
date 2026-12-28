extends RefCounted
# The wicker basket on the rack behind her saddle, with what she has picked beside the trail (explore/trail_finds.gd). Five
# bunches fill it. Leave room at the back for a gift from the garden, and yield the rack to a delivery.
const ART := "res://explore/art/"
const KIT = preload("res://home/decor_kit.gd")
const BLOSSOMS = preload("res://explore/blossoms.gdshader")
const FULL := 5
const FRAME := {"kind":"frame","id":"pressed_flowers","name":"Pressed flowers",
	"border":"#fff0d4","rule":"#c47856","ink":"#563c30"}
const PLACE := Vector3(0, .80, .69)      # on the rack of the touring bike (player.show_bread_bag puts the bread there)
const SPOTS := [Vector3(.052, .105, .058), Vector3(-.060, .105, .040), Vector3(.008, .112, -.066), Vector3(.076, .100, -.040), Vector3(-.052, .100, -.036)]
const WITH_FRUIT := [Vector3(.075,.105,.018), Vector3(-.081,.105,.009), Vector3(.004,.112,-.092), Vector3(.074,.100,-.061), Vector3(-.066,.100,-.059)]
static var _art := {}
static var _soft: ShaderMaterial

# Saves keep whole bouquets followed by the unfinished one. The last
# complete set is a keepsake even after the actual gift changes hands.
static func last_bouquet(save: Dictionary) -> Array:
	var finds = save.get("trail_finds")
	if not finds is Dictionary or not finds.get("stems") is Array: return []
	var stems: Array = finds.stems
	var end := stems.size() - stems.size() % FULL
	if end == 0: return []
	return stems.slice(end - FULL, end)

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
	_place(b, i, basket.has_node("Tomato"))
	basket.add_child(b)
	return b

static func _place(b: Node3D, i: int, tomato: bool):
	var spot: Vector3 = WITH_FRUIT[i] if tomato else SPOTS[i]
	b.position = spot
	b.rotation = Vector3(spot.z * 4.4, i * 1.9, -spot.x * 4.4)

static func on(p: Node3D) -> Node3D:
	return p.visual.get_node_or_null("FlowerBasket") if is_instance_valid(p.get("visual")) else null

static func invite(p: Node3D, season: String, sunny: bool):
	var basket := on(p)
	if not basket or basket.is_queued_for_deletion() or not basket.has_node("Bunch0"): return
	var visitor := basket.get_node_or_null("Visitor")
	if not sunny or season not in ["spring", "summer"] or absf(p.speed) > .32:
		if visitor: visitor.depart()
	elif visitor == null:
		visitor = preload("res://explore/basket_visitor.gd").new()
		visitor.wait_by(p, season)
		basket.add_child(visitor)

# Bring her rack up to date. The body on her wheels is built anew now and then, and the basket goes with it.
static func dress(p: Node3D, stems: Array, room: bool, tomato := false):
	if not is_instance_valid(p.get("visual")): return
	var there := on(p)
	var wanted: bool = room and (tomato or not stems.is_empty()) and p.visual.has_meta("touring") \
		and p.mode in ["bike", "ebike"] and not p.visual.has_node("BreadBag") \
		and not p.visual.has_node("Gear_tomato") and not p.visual.has_node("Gear_pizza")
	if not wanted:
		if there:
			p.visual.remove_child(there)
			there.queue_free()
		return
	if there == null:
		there = build(stems)
		there.position = PLACE
		p.visual.add_child(there)
	elif there.has_node("Bunch0") and stems.is_empty():
		var visitor := there.get_node_or_null("Visitor")
		if visitor: visitor.depart()
		fill(p, stems, true)
	elif not there.has_node("Bunch0") and not stems.is_empty():
		fill(p, stems, true)
	# A tomato can travel alongside the flowers. Giving away either gift
	# leaves the other in the basket.
	var ripe: MeshInstance3D = there.get_node_or_null("Tomato")
	var repack := tomato != (ripe != null)
	if tomato:
		if not ripe:
			ripe = preload("res://home/tomato_plant.gd").fruit()
			ripe.name = "Tomato"
			there.add_child(ripe)
		# The woven rim is 15 cm high. Rest the fruit on the moss beneath it.
		ripe.position = Vector3(0,.181,.026) if stems.is_empty() else Vector3(-.010,.178,.088)
	elif ripe:
		there.remove_child(ripe)
		ripe.queue_free()
	if repack:
		for i in FULL:
			var flowers := there.get_node_or_null("Bunch%d" % i)
			if flowers: _place(flowers, i, tomato)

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
