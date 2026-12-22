extends RefCounted
# One hand leaves the handlebar: to wave, or to take a cup. While it is up, this stands in for player/ride_contact.gd, which
# holds both hands to the grips: the same questions, another answer for that one hand.
const CONTACT = preload("res://player/ride_contact.gd")
static var _up := {}      # rider -> {k: 0 on the grip .. 1 up, side: 1 or -1 (x of the hand), at: Vector3 in her own meters, open: palm up in the air}

# Call it while the hand is on its way, and once with k 0 at the end.
static func lift(rider: Node3D, k: float, side: float, at: Vector3, open: bool):
	if k <= 0.0:
		if _up.erase(rider): _lend(rider, CONTACT)
		return
	if not _up.has(rider): _lend(rider, load("res://events/christmas/arm.gd"))
	_up[rider] = {"k": k, "side": side, "at": at, "open": open}

static func _lend(rider: Node3D, solver: Script):
	if not is_instance_valid(rider) or not is_instance_valid(rider.visual): return
	for sk: Skeleton3D in rider.visual.find_children("*", "Skeleton3D", true, false):
		var controls := sk.get_node_or_null("RideControls")
		if controls: controls.solver = solver

static func grip_world(rider: Node3D, side: float) -> Vector3:
	var grip := CONTACT.grip_world(rider, side)
	var u: Dictionary = _up.get(rider, {})
	if u.is_empty() or u.side != side: return grip
	return grip.lerp(rider.visual.global_transform * (u.at as Vector3), u.k)

static func pedal_world(rider: Node3D, side: float) -> Vector3:
	return CONTACT.pedal_world(rider, side)

static func chain(sk: Skeleton3D, indices: Dictionary, rests: Dictionary, names: Array, target: Vector3, pole: Vector3, end_direction: Vector3, end_basis := Basis.IDENTITY):
	if names[0] in ["upper_arm.L", "upper_arm.R"]:
		for rider: Node3D in _up:
			var u: Dictionary = _up[rider]
			if (names[0] == "upper_arm.L") != (u.side > 0.0) or not is_instance_valid(rider) or not rider.is_ancestor_of(sk): continue
			var turn: Basis = sk.global_basis.inverse() * rider.visual.global_basis
			pole = pole.lerp(turn * Vector3(u.side, -.5, .2), u.k)
			if u.open: end_direction = end_direction.slerp((turn * Vector3(u.side * .12, 1, .05)).normalized(), u.k)
			break
	CONTACT.chain(sk, indices, rests, names, target, pole, end_direction, end_basis)
