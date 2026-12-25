extends Node
# What a neighbor's errand carries, to be seen: it waits at the pickup, rides on the rack (or in her arms) and stays
# where she brought it. The models: assets-src/gigs/build.py. A child of content; looks five times a second.
const PIZZA = preload("res://content/pizza_prop.gd")
const MODELS = preload("res://content/gigs/parcels.glb")
const ORDERS = preload("res://content/gigs/orders.glb")   # pack, map, biscuits, peanuts: assets-src/gigs/orders.py
const COURIER = preload("res://content/gigs/courier.glb")   # rush: assets-src/gigs/courier.py
const PAINT = preload("res://content/room_to_grow/art/paint.gdshader")
const FIT = preload("res://player/ride_contact.gd")
const NEAR_M := 160.0
# item: the model, whether it waits on the stool, how it is held at the chest, and on a rack
const ITEMS := {
	"parcel": {"model": "rush", "chest": Vector3(0, .88, -.37), "grip": Vector3(.205, .10, .02)},
	"produce_crate": {"model": "crate", "chest": Vector3(0, .84, -.40), "grip": Vector3(.255, .06, .02)},
	"welcome_pack": {"model": "pack", "chest": Vector3(0, .84, -.36), "grip": Vector3(.165, .15, .02)},
	"route_map": {"model": "map", "stool": true, "chest": Vector3(0, 1.0, -.31), "grip": Vector3(.13, .035, .04)},
	"biscuits": {"model": "biscuits", "stool": true, "chest": Vector3(0, .88, -.37), "grip": Vector3(.185, .10, .02)},
	"peanut_crate": {"model": "peanuts", "chest": Vector3(0, .84, -.38), "grip": Vector3(.245, .06, .02)},
	"library_book": {"model": "book", "stool": true, "chest": Vector3(0, 1.1, -.29), "tilt": .65, "grip": Vector3(.12, .02, .05)}}

# Both hands on it, whatever the legs do.
class Hands extends SkeletonModifier3D:
	var thing: Node3D
	var grip := Vector3.ZERO
	var _i := {}
	var _rest := {}
	func learn(sk: Skeleton3D):
		for i in sk.get_bone_count():
			_i[sk.get_bone_name(i)] = i
			_rest[sk.get_bone_name(i)] = sk.get_bone_global_rest(i)
	func _process_modification_with_delta(_dt: float):
		if not is_instance_valid(thing) or not thing.is_inside_tree() or _i.is_empty(): return
		var sk := get_skeleton()
		var spine: Transform3D = sk.get_bone_global_pose(_i.spine) * _rest.spine.affine_inverse()
		var at: Transform3D = spine * thing.transform
		for side in ["L", "R"]:
			var s := signf(_rest["hand." + side].origin.x)
			var toward := (at.basis * Vector3(-s * .25, .1, -1.0)).normalized()
			FIT.chain(sk, _i, _rest, ["upper_arm." + side, "forearm." + side, "hand." + side], at * Vector3(grip.x * s, grip.y, grip.z) - toward * FIT.PALM_LENGTH,
				Vector3(s * .7, -.7, .35), toward)

var content: Node
var _hands: Hands
var carried: Node3D
var standing: Node3D
var left := {}                # quest -> [item, place]: brought today, still standing there
var _carry := ""
var _stand := ""
var _slot := ""
var _t := 0.0
var _settled := false
static var _paint: ShaderMaterial

static func model(id: String) -> MeshInstance3D:
	if _paint == null:
		_paint = ShaderMaterial.new()
		_paint.shader = PAINT
	var scene: Node = (COURIER if id == "rush" else ORDERS if id in ["pack", "map", "biscuits", "peanuts"] else MODELS).instantiate()
	var mesh: MeshInstance3D = scene.find_child(id, true, false)
	var out := MeshInstance3D.new()
	out.mesh = mesh.mesh
	out.material_override = _paint
	scene.free()
	return out

# The parcel as it stands on the ground.
static func set_down(item: String) -> Node3D:
	var n := Node3D.new()
	var it: Dictionary = ITEMS[item]
	var thing := model(it.model)
	if it.get("stool", false):
		n.add_child(model("stool"))
		thing.position.y = .45
		thing.rotation.y = .3
	n.add_child(thing)
	return n

func _process(dt: float):
	_t -= dt
	if _t > 0.0 or content == null or content.main == null: return
	_t = .2
	var m: Node = content.main
	var p: Node3D = m.me()
	var at_title: bool = p == null or (m.get("menus") != null and m.menus.title_ui != null)
	var slot_key := str(m.get("SAVE"))
	if at_title or slot_key != _slot:
		_slot = "" if at_title else slot_key
		left.clear()
		if _stand != "" or is_instance_valid(standing): _put("")
		if _carry != "" or is_instance_valid(carried) or is_instance_valid(_hands): _hold(p, "")
		if at_title: return
	if p.get("visual") == null: return
	var story_coop: Node = m.get_node_or_null("StoryCoop")
	if m.free_play() or (story_coop != null and story_coop.guest() and story_coop.shared()):
		if _stand != "" or is_instance_valid(standing): _put("")
		if _carry != "" or is_instance_valid(carried) or is_instance_valid(_hands): _hold(p, "")
		return
	var carry := ""
	var stand := ""
	var item := ""
	var quests: Dictionary = content.st().get("quests", {})
	for id in quests:
		if not content.data.quests.has(id) or int(quests[id].get("step", 0)) >= content.data.quests[id].steps.size(): continue
		var sp: Dictionary = content.step(id)
		if sp.type != "deliver" or not ITEMS.has(sp.item): continue
		left[id] = [str(sp.item), str(sp.to)]
		if float(quests[id].get("n", 0.0)) >= 1.0:
			carry = "%s|%s" % [sp.item, p.mode]
		elif _near(p, sp.from): stand = "%s|%s" % [sp.item, sp.from]
		item = sp.item
		break
	if item == "":
		for id in left:
			if _near(p, left[id][1]): stand = "%s|%s" % left[id]
	if stand != _stand or (stand != "" and not is_instance_valid(standing)): _put(stand)
	if not _settled and is_instance_valid(standing) and p.global_position.distance_to(standing.global_position) < 40.0: _settle(p)
	if carry != _carry or (carry != "" and not (is_instance_valid(carried) and carried.is_inside_tree())): _hold(p, carry)

func _near(p: Node3D, place: String) -> bool:
	var at = content.place(place)
	return at != null and p.global_position.distance_to(at) < NEAR_M

# Pavers and platforms lie higher than the ground the map knows: once she is near, it stands on what is really there.
func _settle(p: Node3D):
	var at := standing.global_position
	var ray := PhysicsRayQueryParameters3D.create(at + Vector3.UP * 1.3, at + Vector3.DOWN * .6, p.collision_mask, [p.get_rid()])
	var hit := standing.get_world_3d().direct_space_state.intersect_ray(ray)
	if hit.is_empty(): return
	_settled = true
	standing.global_position.y = hit.position.y

func _put(what: String):
	_settled = false
	if is_instance_valid(standing): standing.queue_free()
	standing = null
	_stand = what
	if what == "": return
	standing = set_down(what.get_slice("|", 0))
	standing.name = "Parcel"
	content.add_child(standing)
	standing.global_position = content.place(what.get_slice("|", 1))

func _hold(p: Node3D, what: String):
	if is_instance_valid(carried):
		if carried.get_parent(): carried.get_parent().remove_child(carried)
		carried.queue_free()
	carried = null
	if is_instance_valid(_hands): _hands.queue_free()
	_hands = null
	_carry = what
	if what == "": return
	var it: Dictionary = ITEMS[what.get_slice("|", 0)]
	var mode := what.get_slice("|", 1)
	var thing := model(it.model)
	if mode in ["bike", "ebike", "cargo_bike"]:
		carried = Node3D.new()
		carried.position = PIZZA.RACK_AT
		if mode == "cargo_bike": carried.position = Vector3(0, .95, -.75)
		thing.position.y = .012
		thing.rotation.y = PI
		carried.add_child(thing)
		carried.name = "Gear_parcel"
		p.visual.add_child(carried)
		return
	var sk: Skeleton3D = p.get("rider_skel")
	var bone := sk.find_bone("spine") if sk else -1
	if bone < 0:
		_carry = ""
		return
	var held := BoneAttachment3D.new()      # goes along with her chest; authored in the rider's rest space, front to -Z
	held.name = "Gear_parcel"
	held.bone_name = "spine"
	sk.add_child(held)
	var frame := Node3D.new()
	frame.transform = sk.get_bone_global_rest(bone).affine_inverse()
	held.add_child(frame)
	frame.add_child(thing)
	thing.position = it.chest
	thing.rotation.x = float(it.get("tilt", 0.0))
	carried = held
	_hands = Hands.new()
	_hands.thing = thing
	_hands.grip = it.grip
	_hands.learn(sk)
	sk.add_child(_hands)
