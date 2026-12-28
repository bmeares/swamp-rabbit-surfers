extends RefCounted
## Glazed stoneware cottage keepsake vase holding the player's latest Swamp Rabbit
## Trail bouquet, or a freshly arranged garden or front-yard bunch.
const ID := "trail_vase"
const GIFT := {"name": "Trail flower vase", "kind": "shelf", "color": "5f97a6",
	"desc": "A glazed stoneware vase that holds your latest Swamp Rabbit Trail bouquet."}
const BASKET := preload("res://explore/flower_basket.gd")
const FLOWERS := preload("res://home/flowers.gd")
const TRAIL_STEMS := ["daffodil", "tulip", "pansy", "susan", "coneflower", "zinnia", "sunflower", "cosmos", "camellia", "holly"]
const LABELS := {
	"daffodil": "daffodils", "tulip": "tulips", "pansy": "pansies", "susan": "black-eyed Susans",
	"coneflower": "coneflowers", "zinnia": "zinnias", "sunflower": "sunflowers", "cosmos": "cosmos",
	"camellia": "camellias", "holly": "holly",
}

static func kind_for(save: Dictionary) -> String:
	var h = save.get("home")
	if h is Dictionary:
		var explicit := str(h.get("vase_kind", "")).strip_edges()
		if not explicit.is_empty(): return explicit
	var latest: Array = BASKET.last_bouquet(save)
	if not latest.is_empty():
		var parts := PackedStringArray()
		for stem in latest: parts.append(str(stem))
		return "trail " + " ".join(parts)
	if h is Dictionary:
		var bunch := str(h.get("bunch", "")).strip_edges()
		if not bunch.is_empty(): return bunch
		var legacy = h.get("vase")
		if legacy is Dictionary and not legacy.is_empty():
			var lk := str(legacy.get("kind", "")).strip_edges()
			return lk if not lk.is_empty() else "mixed"
	return ""

static func stems_for(save: Dictionary) -> PackedStringArray:
	return _stems_from_kind(kind_for(save))

static func _stems_from_kind(kind: String) -> PackedStringArray:
	var out := PackedStringArray()
	var k := kind.strip_edges()
	if k.is_empty(): return out
	if k.begins_with("trail "):
		for raw in k.substr(6).split(" ", false):
			if raw in TRAIL_STEMS: out.append(raw)
		return out
	out.append(k)
	return out

static func current_kind() -> String:
	var tree := Engine.get_main_loop() as SceneTree
	if tree == null: return ""
	var home := tree.get_first_node_in_group("home")
	if home != null and home.has_method("st"):
		var s = home.st()
		if s is Dictionary: return kind_for(s)
	var main := tree.root.get_node_or_null("Main")
	if main != null and main.get("save") is Dictionary:
		return kind_for(main.save)
	return ""

static func describe(save: Dictionary) -> String:
	var kind := kind_for(save)
	if kind in ["mixed", "wildflowers"]:
		return "Holding mixed wildflowers."
	var stems := _stems_from_kind(kind)
	if stems.is_empty(): return str(GIFT.desc)
	var names: Array[String] = []
	for stem in stems:
		var label := str(LABELS.get(stem, "wildflowers"))
		if label not in names: names.append(label)
	var joined := ""
	if names.size() == 1: joined = names[0]
	elif names.size() == 2: joined = "%s and %s" % [names[0], names[1]]
	else: joined = "%s and %s" % [", ".join(PackedStringArray(names.slice(0, names.size() - 1))), names[-1]]
	return ("Holding %s from the trail." if kind.begins_with("trail ") else "Holding %s.") % joined

static func _fit_bounds(vase: Node3D):
	var mesh := vase.get_node_or_null("Mesh") as MeshInstance3D
	if mesh == null or mesh.mesh == null: return
	var total: AABB = mesh.mesh.get_aabb()
	for child in vase.get_children():
		if child != mesh and child is MeshInstance3D and child.mesh != null:
			total = total.merge(child.transform * child.mesh.get_aabb())
	mesh.custom_aabb = total

static func build(kind = null) -> Node3D:
	var k_str: String = current_kind() if kind == null else str(kind).strip_edges()
	if k_str.begins_with("trail "):
		var stems := _stems_from_kind(k_str)
		if not stems.is_empty():
			var kit = load("res://home/decor_kit.gd").new()
			FLOWERS._vessel(kit, true)
			var vase: Node3D = kit.finish()
			BASKET.bouquet(vase, stems, .15)
			_fit_bounds(vase)
			return vase
	elif k_str in ["camellia", "holly"]:
		var kit = load("res://home/decor_kit.gd").new()
		FLOWERS._vessel(kit, true)
		var vase: Node3D = kit.finish()
		BASKET.bouquet(vase, PackedStringArray([k_str, k_str, k_str, k_str, k_str]), .15)
		_fit_bounds(vase)
		return vase
	elif not k_str.is_empty():
		return FLOWERS.bunch(k_str if k_str in FLOWERS.KINDS else "", true)
	var empty_kit = load("res://home/decor_kit.gd").new()
	FLOWERS._vessel(empty_kit, true)
	return empty_kit.finish()
