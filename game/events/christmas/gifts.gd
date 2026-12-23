extends RefCounted
# What is in the presents: how it looks when it rises out of the box, and how it becomes hers. The hat goes into the wardrobe,
# the cat and the little bridge are pieces of the Cottage Catalog, the feeder and the star stay on the porch.
const ART := "res://events/christmas/art/"
const GEAR = preload("res://player/gear_visuals.gd")
const KIT = preload("res://home/decor_kit.gd")
const HAT := {"id": "hat_bobble", "name": "Red Pom-Pom Hat", "price": 0, "kind": "accessory", "slot": "head", "value": "hat_bobble", "color": "b5262f",
	"description": "Knitted by Hattie Sims. The pom-pom does nothing. It is there for morale. On wheels, your helmet goes on instead."}

const GARLAND := {"id": "garland_santa", "name": "Bicycle Garland", "price": 0, "kind": "accessory", "slot": "streamers", "value": "garland_santa", "color": "2f5f3a",
	"modes": ["bike", "ebike", "cargo_bike", "trishaw"],
	"description": "From Santa's sleigh. The little lights run on good manners. He says that is why they never go out."}

# The hat joins the town's other hats. At the start of the game it does so when one of the saves has it, so that a rider who
# wears it is not undressed on loading.
static func learn_hat():
	GEAR._festival_meshes[HAT.id] = load(ART + "bobble_hat.res")
	GEAR.items()[HAT.id] = HAT

static func learn():
	for file: String in ["save.json"] + range(1, 7).map(func(i): return "slot_%d.json" % i):
		var text := FileAccess.get_file_as_string("user://" + file) if FileAccess.file_exists("user://" + file) else ""
		if text.contains(HAT.id): learn_hat()
		if text.contains(GARLAND.id): GEAR.items()[GARLAND.id] = GARLAND

# In the Collection, under Gear, once it is hers.
static func shelve_hat(life: Node):
	if life == null or life.catalog.store.has(HAT): return
	learn_hat()
	life.catalog.store.append(HAT)

static func shelve_garland(life: Node):
	if life == null or life.catalog.store.has(GARLAND): return
	GEAR.items()[GARLAND.id] = GARLAND
	life.catalog.store.append(GARLAND)

# Fastened at once, on whichever bicycle she rides (player/gear_visuals.gd draws it).
static func give_garland(home: Node):
	var s: Dictionary = home.st()
	if not s.get("owned") is Array: s.owned = []
	if GARLAND.id not in s.owned: s.owned.append(GARLAND.id)
	shelve_garland(home.main.lifestyle)
	home.main.lifestyle._wear(s, GARLAND, true)
	var rider: Node = home.main.me()
	if rider: rider.appearance = home.main.PLAYER.saved_look(s)

# A piece she already has is not given twice.
static func wanted(home: Node, gift: String) -> bool:
	return not home.items.has(gift) or home.owned_n(gift) == 0

static func model(home: Node, letter: Dictionary) -> Node3D:
	var root := Node3D.new()
	var gift := str(letter.get("gift", ""))
	match gift:
		"cat_bed":
			root.add_child(KIT.build(home.items.cat_bed))
			var cat: Node3D = preload("res://home/cat.gd").new()
			cat.position.y = .055
			root.add_child(cat)
			root.set_meta("size", .92)
		"liberty_model":
			root.add_child(KIT.build(home.items.liberty_model))
			root.set_meta("size", .95)
		"bobble_hat":
			var hat := _mesh("bobble_hat")
			hat.material_override = preload("res://content/char_kit.gd").material()
			hat.position = -hat.mesh.get_aabb().get_center() + Vector3.UP * .10
			root.add_child(hat)
			root.set_meta("size", 1.1)
		"bird_feeder", "paper_star":
			var piece := _mesh(gift)
			if gift == "paper_star": piece.position.y = .16
			root.add_child(piece)
			root.set_meta("size", .62)
		_:
			var cookie := _mesh("cookie_" + str(letter.get("cookie", "star")))
			cookie.position.y = .11
			root.add_child(cookie)
			root.set_meta("size", 1.65)
			root.set_meta("cookie", true)
	return root

static func _mesh(id: String) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	m.mesh = load(ART + id + ".res")
	m.visibility_range_end = 70.0
	return m

static func give(home: Node, gift: String):
	match gift:
		"bobble_hat":
			var s: Dictionary = home.st()
			if not s.get("owned") is Array: s.owned = []
			if HAT.id not in s.owned: s.owned.append(HAT.id)
			shelve_hat(home.main.lifestyle)
		"cat_bed", "liberty_model":
			var h: Dictionary = home.state()
			h.owned[gift] = int(h.owned.get(gift, 0)) + 1
			home.make_room(gift)

# She puts it on at once.
static func wear_hat(home: Node):
	home.main.lifestyle._wear(home.st(), HAT, true)
	home.commit("")
	var rider: Node = home.main.me()
	if rider: rider.appearance = home.main.PLAYER.saved_look(home.st())
