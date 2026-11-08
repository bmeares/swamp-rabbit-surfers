extends Node3D
# b35 Swamp Rabbit ears (A Short Hike's golden feathers for Greenville). Fourteen ears: six from story missions
# (STORY: get_tree().call_group("rabbit_ears", "grant", quest_id)), five hidden in the world (secrets.json "ears"),
# three sold at the Ear Keeper's Cart outside Reedy Rides (rising prices; UI may also call buy()). On foot each ear
# is one more midair hop (player.gd air_hops_max), so 0 ears = the single jump, 14 = 15 chained hops.
# b35 put the ears on the rider's head (one gold bead per hop); b40 replaced them with HUD icons while airborne. Saved as save.rabbit_ears = [source ids]. Group "rabbit_ears" API: grant / count / max_hops /
# buy / next_price / entries.
const GLINT = preload("res://explore/glint.gd")
const PARTY = preload("res://explore/party_pickup.gd")  # b52 COLLECT
const PLAYER = preload("res://player/player.gd")
const TOTAL := 14
const PICK_R := 1.65
const DRAW_M := 650.0
const FUR := Color("8f7a62")
const INNER := Color("e9a99c")

var sec: Node            # explore/secrets.gd
var main: Node
var hidden: Array = []   # secrets.json "ears"
var shop: Dictionary = {}
var pickups := {}        # id -> Node3D
var _tick := 0.0
var _t := 0.0
var _rider: Node3D       # the rider whose signals are connected
var _ears: Node3D        # the head attachment
var _ears_skel: Skeleton3D
var _ears_count := -1
var _beads: Array[MeshInstance3D] = []
var _flash := 0.0
var _audio: AudioStreamPlayer
var _bead_on: StandardMaterial3D
var _bead_off: StandardMaterial3D
var _inner: StandardMaterial3D

func _ready():
	name = "RabbitEars"
	add_to_group("rabbit_ears")
	_audio = AudioStreamPlayer.new()
	_audio.stream = _puff_stream()
	_audio.volume_db = -9.0
	if AudioServer.get_bus_index("SFX") >= 0: _audio.bus = "SFX"
	add_child(_audio)
	_bead_on = GLINT.gold_mat(2.6)
	_bead_off = GLINT.flat_mat(Color("6b5a3a"))
	_inner = StandardMaterial3D.new()
	_inner.albedo_color = INNER
	_inner.roughness = 0.8
	_inner.emission_enabled = true
	_inner.emission = Color("ffc35a")
	_inner.emission_energy_multiplier = 0.0

# --- state ---------------------------------------------------------------------------------------------

func st() -> Dictionary:
	if main == null: return {}
	return main.econ.get(multiplayer.get_unique_id(), main.save)

func owned() -> Array:
	var v = st().get("rabbit_ears", [])
	return v if v is Array else []

func has(source_id: String) -> bool:
	return source_id in owned()

func count() -> int:
	return mini(owned().size(), TOTAL)

func max_hops() -> int:  # the ground jump + one midair hop per ear
	return 1 + count()

func grant(source_id) -> void:
	source_id = str(source_id)
	if source_id == "" or main == null or has(source_id) or owned().size() >= TOTAL: return
	var s := st()
	var list := owned().duplicate()
	list.append(source_id)
	s.rabbit_ears = list
	var n := mini(list.size(), TOTAL)
	var line := "You found a Swamp Rabbit ear! %d/%d" % [n, TOTAL]
	sec.commit(s, line)
	sec.toast("Swamp Rabbit ear", "%d / %d" % [n, TOTAL], "One more hop in the air. Press Jump again while airborne." if n == 1 else "Now %d hops in the air." % n)
	var au := get_node_or_null("/root/Audio")
	if au and au.has_method("play_event"): au.play_event("park_discovered", null, -2.0, 1.1)
	_flash = 1.6

# --- the Ear Keeper's Cart ------------------------------------------------------------------------------

func shop_bought() -> int:
	return owned().filter(func(k): return str(k).begins_with("shop_")).size()

func next_price() -> int:  # -1 when all three are sold
	if count() >= TOTAL: return -1
	var prices: Array = shop.get("prices", [300, 600, 900])
	var i := shop_bought()
	return int(prices[i]) if i < prices.size() else -1

func buy() -> bool:
	var price := next_price()
	if price < 0 or main == null:
		return false
	var s := st()
	if int(s.get("bucks", 0)) < price:
		main.msg = "The Ear Keeper smiles: \"That one's %d Rabbit Bucks, hon.\"" % price
		return false
	s.bucks = int(s.get("bucks", 0)) - price
	s.get_or_add("rabbit_powerup_purchases", []).append("shop_%d" % (shop_bought() + 1))
	grant("shop_%d" % (shop_bought() + 1))
	return true

# b39 difficulty: on Medium / Hard some story chapters also bring the Ear Keeper's gift, her next cart ear for free
# (content/difficulty.gd EAR_GIFTS; the total stays 14). Once her cart is sold out the gift is its lowest price in
# Rabbit Bucks instead. Idempotent per chapter (save.ear_gifts).
func gift(quest_id) -> void:
	quest_id = str(quest_id)
	if main == null or quest_id == "": return
	var s := st()
	var given: Array = s.get_or_add("ear_gifts", [])
	if quest_id in given: return
	given.append(quest_id)
	if next_price() >= 0 and owned().size() < TOTAL:
		grant("shop_%d" % (shop_bought() + 1))
		main.msg = "The Ear Keeper heard about your ride and sends a Swamp Rabbit ear from her cart, free."
	else:
		sec.pay(int(shop.get("prices", [300])[0]), "The Ear Keeper's cart is sold out, so she tips you instead.")

# Collection / journal rows: {id, source story|hidden|shop, name, place, hint, found, price}
func entries() -> Array:
	var out := []
	var mine := owned()
	var story := mine.filter(func(k): return not str(k).begins_with("ear_") and not str(k).begins_with("shop_"))
	for i in int(sec.data.get("story_ears", 6)):
		out.append({"id": story[i] if i < story.size() else "story_%d" % (i + 1), "source": "story", "name": "Story ear %d" % (i + 1),
			"place": "", "hint": "Finish a story mission.", "found": i < story.size(), "price": 0})
	for e in hidden:
		if not preload("res://content/difficulty.gd").pickup_available(main, e): continue
		out.append({"id": e.id, "source": "hidden", "name": e.name, "place": e.place, "hint": e.hint, "found": e.id in mine, "price": 0})
	var prices: Array = shop.get("prices", [])
	for i in prices.size():
		out.append({"id": "shop_%d" % (i + 1), "source": "shop", "name": "Ear Keeper's ear %d" % (i + 1), "place": "Outside Reedy Rides",
			"hint": "%d Rabbit Bucks at the Ear Keeper's Cart." % int(prices[i]), "found": "shop_%d" % (i + 1) in mine, "price": int(prices[i])})
	return out

# --- per frame -----------------------------------------------------------------------------------------

func hidden_pos(e: Dictionary) -> Vector3:
	var p: Array = e.pos
	if p[1] == null:
		return main.ground(Vector2(float(p[0]), float(p[2])))
	return Vector3(float(p[0]), float(p[1]), float(p[2]))

func _apply_capacity():
	if main == null: return
	var coop: Node = main.get("coop")
	var host_count := count()
	for rider in PARTY.riders(main):
		if not is_instance_valid(rider) or rider.get("air_hops_max") == null: continue
		# Match loadouts own their budget; Story resumes from the saved collection afterward.
		var round_stats: Variant = rider.get("party_stats")
		if round_stats is Dictionary and not round_stats.is_empty(): continue
		var total: int = coop.powerup_count(rider, "rabbit_ears", host_count) if coop else host_count
		rider.air_hops_max = clampi(total, 0, TOTAL)

func _physics_process(dt: float):
	_t += dt
	_apply_capacity()
	var p: Node3D = main.me() if main else null
	if p == null: return
	if p != _rider:
		_rider = p
		if p.has_signal("air_hopped"):
			p.air_hopped.connect(_on_hop)
			p.hops_refreshed.connect(_on_refresh)
	_head(p)
	for id in pickups:
		var n: Node3D = pickups[id]
		n.get_node("Ear").rotation.y = _t * 1.4
		n.get_node("Ear").position.y = 1.05 + sin(_t * 2.0) * 0.12
	_tick -= dt
	if _tick > 0.0: return
	_tick = 0.1
	var mine := owned()
	var can: bool = sec.can_collect(p)
	for e in hidden:
		var q := Vector2(float(e.pos[0]), float(e.pos[2]))
		var d := PARTY.nearest_xz(main, q)  # b52 COLLECT: the nearest local rider (player 1 or a co-op rider)
		if e.id in mine or d > DRAW_M or not preload("res://content/difficulty.gd").pickup_available(main, e):
			if pickups.has(e.id):
				pickups[e.id].queue_free()
				pickups.erase(e.id)
			continue
		var at := hidden_pos(e) if d < 160.0 or e.pos[1] != null else Vector3(q.x, main.get_node("World").terrain.height(q.x, q.y), q.y)
		if not at.is_finite(): continue
		if not pickups.has(e.id): pickups[e.id] = _make_pickup(at)
		pickups[e.id].position = at
		for r in PARTY.riders(main):  # b52 COLLECT: any local rider picks it up
			if (can if r == p else sec.can_collect(r)) and reach(r.global_position, at):
				grant(e.id)
				PARTY.announce(main, r, "a Swamp Rabbit ear")
				break

static func reach(feet: Vector3, at: Vector3) -> bool:
	return Vector2(feet.x - at.x, feet.z - at.z).length() <= PICK_R and feet.y > at.y - 1.8 and feet.y < at.y + 1.8

func _make_pickup(at: Vector3) -> Node3D:
	var n := Node3D.new()
	n.name = "EarPickup"
	add_child(n)
	n.position = at
	var ear := Node3D.new()
	ear.name = "Ear"
	n.add_child(ear)
	GLINT.ear_mesh(ear)
	GLINT.star(n, Vector3.UP * 1.45, Color(1.0, 0.84, 0.4), 700.0, 0.8)
	GLINT.beam(n, Vector3.ZERO, Color(1.0, 0.8, 0.35), 24.0, 700.0)
	return n

# --- the ears on the rider's head -------------------------------------------------------------------------

# b40 MOVE (Bennett): no ears on the rider any more. The hops left show as small ear icons in the HUD while airborne
# (ui/hud.gd _draw_hops). HEAD_EARS = true brings the b35 head ears back.
static var HEAD_EARS := false

func _head(p: Node3D):
	var sk: Skeleton3D = p.get("rider_skel")
	var n := count()
	if not HEAD_EARS or n == 0 or sk == null or not is_instance_valid(sk):
		if is_instance_valid(_ears): _ears.queue_free()
		_ears = null
		_beads.clear()
		_ears_count = -1
		return
	if not is_instance_valid(_ears) or _ears_skel != sk or _ears_count != n:
		if is_instance_valid(_ears): _ears.queue_free()
		_ears = _build_ears(sk, n)
		_ears_skel = sk
		_ears_count = n
	if _ears == null: return
	var left := n - int(p.get("air_hops_used")) if p.get("air_hops_used") != null else n
	for i in _beads.size():
		var want: Material = _bead_on if i < left else _bead_off
		if _beads[i].material_override != want: _beads[i].material_override = want
	_flash = maxf(0.0, _flash - get_physics_process_delta_time())
	_inner.emission_energy_multiplier = _flash * 1.5

func _build_ears(sk: Skeleton3D, n: int) -> Node3D:
	var b := sk.find_bone("head")
	if b < 0: return null
	var ba := BoneAttachment3D.new()
	ba.name = "RabbitEars"
	ba.bone_name = "head"
	sk.add_child(ba)
	var holder := Node3D.new()
	holder.transform = sk.get_bone_global_rest(b).affine_inverse()  # rider rest space (head bone at y 1.55, faces -Z)
	ba.add_child(holder)
	_beads.clear()
	var s := SphereMesh.new()
	s.radius = 0.5
	s.height = 1.0
	s.radial_segments = 10
	s.rings = 5
	var bead := SphereMesh.new()
	bead.radius = 0.016
	bead.height = 0.032
	bead.radial_segments = 6
	bead.rings = 3
	var fur := GLINT.flat_mat(FUR)
	var per := [ceili(n / 2.0), n / 2]  # beads on the left, right ear
	var made := [[], []]
	# measured from this skeleton (builds differ): the head bone's rest origin, scaled like locomotion.gd (hips / 0.98)
	var head: Vector3 = sk.get_bone_global_rest(b).origin
	var hb := sk.find_bone("hips")
	var ks: float = sk.get_bone_global_rest(hb).origin.y / 0.98 if hb >= 0 else 1.0
	for side in 2:
		var sx := -1.0 if side == 0 else 1.0
		var ear := Node3D.new()
		ear.position = head + Vector3(0.055 * sx, 0.17, 0.0) * ks
		ear.scale = Vector3.ONE * ks
		ear.rotation_degrees = Vector3(10, 0, -13 * sx)
		holder.add_child(ear)
		GLINT._part(ear, s, Vector3(0, 0.17, 0), fur, Vector3.ZERO, Vector3(0.078, 0.34, 0.036))
		GLINT._part(ear, s, Vector3(0, 0.165, -0.013), _inner, Vector3.ZERO, Vector3(0.046, 0.27, 0.014))
		for k in per[side]:
			var y := 0.06 + 0.24 * (float(k) / maxf(1.0, 6.0))
			made[side].append(GLINT._part(ear, bead, Vector3(0, y, -0.022), _bead_off))
	# bottom-up, alternating ears: bead i is lit while hop i is unspent, so the topmost beads dim first
	for k in maxi(made[0].size(), made[1].size()):
		for side in 2:
			if k < made[side].size(): _beads.append(made[side][k])
	return ba

# --- hop feel ------------------------------------------------------------------------------------------------

func _on_hop(index: int):
	if _rider == null: return
	_audio.pitch_scale = 1.0 + 0.045 * index
	_audio.play()
	_puff(_rider.global_position, index)

func _on_refresh():
	_flash = maxf(_flash, 0.5)

func _puff(at: Vector3, index: int):
	var fx := CPUParticles3D.new()
	fx.one_shot = true
	fx.amount = 14
	fx.lifetime = 0.55
	fx.explosiveness = 0.95
	fx.direction = Vector3.DOWN
	fx.spread = 80.0
	fx.initial_velocity_min = 1.2
	fx.initial_velocity_max = 2.4
	fx.gravity = Vector3(0, 0.6, 0)
	fx.damping_min = 2.0
	fx.damping_max = 3.0
	fx.scale_amount_min = 0.6
	fx.scale_amount_max = 1.1
	var q := SphereMesh.new()
	q.radius = 0.07
	q.height = 0.14
	q.radial_segments = 6
	q.rings = 3
	fx.mesh = q
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.vertex_color_use_as_albedo = true
	fx.material_override = m
	var g := Gradient.new()
	g.set_color(0, Color(1.0, 0.95, 0.78, 0.85))
	g.set_color(1, Color(1.0, 0.85, 0.45, 0.0))
	fx.color_ramp = g
	fx.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(fx)
	fx.global_position = at + Vector3.UP * 0.1
	fx.emitting = true
	get_tree().create_timer(1.2).timeout.connect(fx.queue_free)

# A soft "fwump": low-passed noise under a short rising chirp, made once (no asset).
func _puff_stream() -> AudioStreamWAV:
	var rate := 22050
	var n := int(rate * 0.24)
	var data := PackedByteArray()
	data.resize(n * 2)
	var lp := 0.0
	var ph := 0.0
	var rng := RandomNumberGenerator.new()
	rng.seed = 35
	for i in n:
		var t := float(i) / rate
		var env := (1.0 - exp(-t * 90.0)) * exp(-t * 16.0)
		lp += (rng.randf_range(-1.0, 1.0) - lp) * 0.12
		ph += TAU * lerpf(380.0, 720.0, minf(1.0, t / 0.16)) / rate
		var v := (lp * 0.9 + sin(ph) * 0.28 * exp(-t * 10.0)) * env
		data.encode_s16(i * 2, int(clampf(v, -1.0, 1.0) * 26000.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = rate
	w.data = data
	return w
