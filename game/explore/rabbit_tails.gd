extends Node3D
const WALLET := preload("res://ride_wallet.gd")
# Permanent sprint capacity. The cap is an implementation detail, never a player-facing target.
const GLINT = preload("res://explore/glint.gd")
const DISCOVERY = preload("res://explore/discovery.gd")
const PARTY = preload("res://explore/party_pickup.gd")  # b52 COLLECT
const CAP := 10
const MISSION_GIFTS := ["q_mike_pizza", "q_shannon_tour", "q_tima_daycare", "q_knox_district"]
const PRICES := [350, 700, 1050]
const CONFIG := {"node": "RabbitTails", "group": "rabbit_tails", "key": "rabbit_tails", "prefix": "tail",
	"name": "Swamp Rabbit tail", "effect": "+1 sprint ring", "detail": "Sprint farther. Your energy perks work on every ring.",
	"prices": PRICES, "gifts": MISSION_GIFTS, "pickup_event": "coin_pickup"}
var sec: Node
var main: Node
var hidden: Array = []
var pickups := {}
var _tick := 0.0
var _time := 0.0

func _ready():
	name = config().node
	add_to_group(config().group)

func config() -> Dictionary:
	return CONFIG

func st() -> Dictionary:
	return main.econ.get(multiplayer.get_unique_id(), main.save) if main else {}

func owned() -> Array:
	var v = st().get(config().key, [])
	return v if v is Array else []

func count() -> int:
	var unique := []
	for id in owned():
		if id not in unique: unique.append(id)
	return mini(unique.size(), CAP)

func next_price() -> int:
	if count() >= CAP: return -1
	for i in config().prices.size():
		if "%s_shop_%d" % [config().prefix, i + 1] not in owned(): return config().prices[i]
	return -1

func grant(source_id: String) -> bool:
	if main == null or source_id == "" or source_id in owned() or count() >= CAP: return false
	var s := st()
	var list := owned().duplicate()
	list.append(source_id)
	s[config().key] = list
	_apply_capacity(true)
	sec.commit(s, "")   # the card says it
	if "_mission_" not in source_id: sec.toast(config().name, config().effect, config().detail)   # a mission's card names it already
	return true

func buy() -> bool:
	var price := next_price()
	if price < 0 or main == null: return false
	var s := st()
	if WALLET.available(main, s) < price:
		main.msg = "This %s costs %d Rabbit Bucks." % [config().name, price]
		return false
	for i in config().prices.size():
		var id := "%s_shop_%d" % [config().prefix, i + 1]
		if id in owned(): continue
		WALLET.adjust(main, s, -price)
		s.get_or_add("rabbit_powerup_purchases", []).append(id)
		return grant(id)
	return false

func mission_gift(id: String):
	if id in config().gifts: grant(config().prefix + "_mission_" + id)

func _apply_capacity(fill_new := false):
	if main == null: return
	var coop: Node = main.get("coop")
	var host_count := count()
	for p in PARTY.riders(main):
		if not is_instance_valid(p) or p.get("stamina_rings") == null: continue
		var total: int = coop.powerup_count(p, "rabbit_tails", host_count) if coop else host_count
		var rings := 1 + clampi(total, 0, CAP)
		if p.stamina_rings != rings:
			# Keep the energy already stored and fill the newly earned ring.
			if fill_new: p.stamina = clampf((p.stamina * p.stamina_rings + maxi(0, rings - p.stamina_rings)) / rings, 0.0, 1.0)
			p.stamina_rings = rings

# Index zero is the inner reserve; the outermost available ring drains first.
static func ring_fill(energy: float, rings: int, index: int) -> float:
	return clampf(clampf(energy, 0.0, 1.0) * rings - index, 0.0, 1.0)

func _physics_process(dt: float):
	_apply_capacity()
	_time += dt
	for id in pickups:
		var icon: Node3D = pickups[id].get_node("Rabbit")
		icon.rotation.y = _time * 1.25
		icon.position.y = 1.0 + sin(_time * 2.0) * 0.12
	_tick -= dt
	if _tick > 0: return
	_tick = 0.1
	var p = main.me() if main else null
	if p == null: return
	for e in hidden:
		var q := Vector2(float(e.pos[0]), float(e.pos[2]))
		var distance := PARTY.nearest_xz(main, q)  # b52 COLLECT: the nearest local rider
		if e.id in owned() or count() >= CAP or distance > 650.0:
			if pickups.has(e.id):
				pickups[e.id].queue_free()
				pickups.erase(e.id)
			continue
		var at: Vector3 = main.ground(q) if e.pos[1] == null else Vector3(float(e.pos[0]), float(e.pos[1]), float(e.pos[2]))
		if not at.is_finite(): continue
		if not pickups.has(e.id):
			var n := Node3D.new()
			add_child(n)
			n.position = at
			var icon := pickup_model(n)
			icon.name = "Rabbit"
			GLINT.star(n, Vector3.UP * 1.7, Color("a6f0c6"), 700.0, 0.8)
			GLINT.beam(n, Vector3.ZERO, Color("8de6bd"), 24.0, 700.0)
			pickups[e.id] = n
		pickups[e.id].position = at
		for r in PARTY.riders(main):  # b52 COLLECT: player 1 or any local co-op rider
			if sec.can_collect(r) and preload("res://explore/rabbit_ears.gd").reach(r.global_position, at) and grant(e.id):
				_play_pickup_jingle()
				DISCOVERY.pickup(self, at, config().prefix)
				PARTY.announce(main, r, "a " + config().name)
				break

# The world-pickup jingle ("" = silent): a hidden collectible plays it when a rider takes it. The shop and
# mission-gift paths call grant() directly, so they stay as they were.
func pickup_event() -> String:
	return str(config().get("pickup_event", ""))

func _play_pickup_jingle():
	var ev := pickup_event()
	if ev == "": return
	var au := get_node_or_null("/root/Audio")
	if au and au.has_method("play_event"): au.play_event(ev, null, -5.0, 1.32 if ev == "coin_pickup" else .92)

func pickup_model(parent: Node3D) -> Node3D:
	return rabbit_mesh(parent)

# Side-profile rabbit BODY, with a distinct round cotton tail, shared by pickups and the store.
static func rabbit_mesh(parent: Node3D, at := Vector3.ZERO, size := 1.0) -> Node3D:
	var n := Node3D.new()
	n.position = at
	n.scale = Vector3.ONE * size
	parent.add_child(n)
	var ball := SphereMesh.new()
	ball.radius = 0.5
	ball.height = 1.0
	ball.radial_segments = 16
	ball.rings = 8
	var fur := GLINT.gold_mat(0.7)
	var cream := GLINT.flat_mat(Color("fff3d9"), 0.4)
	GLINT._part(n, ball, Vector3.ZERO, fur, Vector3.ZERO, Vector3(0.76, 0.55, 0.38)).name = "RabbitBody"
	GLINT._part(n, ball, Vector3(0.30, 0.22, 0), fur, Vector3.ZERO, Vector3(0.35, 0.33, 0.30))
	for z in [-0.07, 0.07]:
		GLINT._part(n, ball, Vector3(0.30, 0.50, z), fur, Vector3(0, 0, -0.18), Vector3(0.11, 0.42, 0.09))
		GLINT._part(n, ball, Vector3(0.18, -0.22, z), fur, Vector3.ZERO, Vector3(0.36, 0.12, 0.12))
	GLINT._part(n, ball, Vector3(-0.40, 0.10, 0), cream, Vector3.ZERO, Vector3(0.25, 0.25, 0.25)).name = "CottonTail"
	GLINT._part(n, ball, Vector3(0.38, 0.25, 0.139), GLINT.flat_mat(Color("453322")), Vector3.ZERO, Vector3.ONE * 0.04)
	return n
