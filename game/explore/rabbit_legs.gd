extends "res://explore/rabbit_tails.gd"
# The shared collectible lifecycle keeps purchase/save/co-op rules identical to Tails.
const LEG_MISSION_GIFTS := ["q_mike_pizza", "q_steve_concert", "q_mary_parade", "q_knox_district"]
const LEG_PRICES := [250, 500, 750]
const SPEED_PER_LEG := 0.05
const LEG_CONFIG := {"node": "RabbitLegs", "group": "rabbit_legs", "key": "rabbit_legs", "prefix": "leg",
	"name": "Swamp Rabbit Legs", "effect": "+5% sprint speed", "detail": "Sprint faster on foot or on wheels. Cruising speed stays the same.",
	"prices": LEG_PRICES, "gifts": LEG_MISSION_GIFTS, "pickup_event": "park_discovered"}

func config() -> Dictionary:
	return LEG_CONFIG

static func speed_bonus(total: int) -> float:
	return 1.0 + clampi(total, 0, CAP) * SPEED_PER_LEG

func _apply_capacity(_fill_new := false):
	if main == null: return
	var coop: Node = main.get("coop")
	for rider in PARTY.riders(main):
		if not is_instance_valid(rider): continue
		var round_stats: Variant = rider.get("party_stats")
		if round_stats is Dictionary and not round_stats.is_empty(): continue
		if rider.get("rabbit_sprint_speed") != null:
			var total: int = coop.powerup_count(rider, "rabbit_legs", count()) if coop else count()
			rider.rabbit_sprint_speed = speed_bonus(total)

func pickup_model(parent: Node3D) -> Node3D:
	return legs_mesh(parent)

static func legs_mesh(parent: Node3D, at := Vector3.ZERO, size := 1.0) -> Node3D:
	var model := Node3D.new()
	model.position = at
	model.scale = Vector3.ONE * size
	parent.add_child(model)
	var ball := SphereMesh.new()
	ball.radius = 0.5
	ball.height = 1.0
	ball.radial_segments = 16
	ball.rings = 8
	var gold := GLINT.gold_mat(0.7)
	var cream := GLINT.flat_mat(Color("fff3d9"), 0.4)
	for side in [-1.0, 1.0]:
		GLINT._part(model, ball, Vector3(side*0.19,0.14,0.02), gold, Vector3(0,0,side*0.2), Vector3(0.28,0.64,0.32))
		GLINT._part(model, ball, Vector3(side*0.19,-0.16,-0.19), gold, Vector3.ZERO, Vector3(0.29,0.20,0.70)).name = "RabbitFoot"
		GLINT._part(model, ball, Vector3(side*0.19,-0.16,-0.40), cream, Vector3.ZERO, Vector3(0.22,0.12,0.23))
	return model
