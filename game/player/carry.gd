extends RefCounted
# b52 CARRY: local co-op riders (player 1 + coop/coop.gd's riders 2-6 on this device) ride along with each other.
# - Trishaw seat: a rider on foot within 3 m of another local rider's trishaw presses Interact (their own pad's "use")
#   and sits in the seat (the online version is net.gd riding_with; online peers still use that).
# - Jetpack carry: the same next to a local rider on the jetpack: the passenger hangs below the pilot and flies along;
#   the pilot climbs a little slower (player.gd JET_CLIMB * CARRY_CLIMB). One passenger per ride.
# The passenger is `parked` (no driving), glued to the host every physics tick; Interact or Jump lets go.
# Called from player.gd _physics_process_body on the passenger's own instance (authority only). Returns true while carried.
const RANGE := 3.0
const HANG := Vector3(0.0, -1.15, 0.12)  # passenger origin below the pilot's, a touch behind (the jetpack side)

static func _main(p: Node) -> Node:
	return p.get_node_or_null("/root/Main")

static func _locals(p: Node) -> Array:
	var out: Array = p.get_tree().get_nodes_in_group("coop_riders").duplicate()
	var m := _main(p)
	var me: Node = m.me() if m and m.has_method("me") else null
	if me and not me in out: out.append(me)
	return out

static func _name(r: Node) -> String:
	return "P%d" % (r.coop_index if r.coop_index > 0 else 1)

static func _say(p: Node, text: String):
	var m := _main(p)
	if m and "msg" in m: m.msg = text

# Somebody else than `by` sits in this seat: a friend, or the guest of a ride (content/trishaw_ride.gd, trail_network/trishaw_task.gd).
static func taken(r: Node3D, by: Node3D = null) -> bool:
	return is_instance_valid(r.carrying) and r.carrying != by or Engine.get_physics_frames() - int(r.get_meta("seat_taken", -99)) < 20

static func tick(p: Node3D, _dt: float) -> bool:
	var host = p.carried_by
	# A freed Object compares equal to null, but still represents an attachment
	# that needs to clear parked/hold_clip after a carrier leaves.
	if typeof(host) == TYPE_OBJECT:
		var now := Engine.get_physics_frames()
		var riding: bool = now - int(p.get_meta("rode_along", 0)) == 1      # else a menu has just closed, perhaps with this same press
		p.set_meta("rode_along", now)
		if not is_instance_valid(host) or not host.is_inside_tree() or host.mode not in ["trishaw", "jetpack"] or p.mode != "walk" or taken(host, p) \
				or riding and (p._ijp("dive") or p._ijp("interact") if host.mode == "trishaw" else p._ijp("use") or p._ijp("jump")):  # in the seat X, Y and A are for ringing, waving and picking (coop/seat.gd)
			release(p)
			return false
		if host.mode == "trishaw":
			p.global_transform = host.global_transform * Transform3D(Basis(), p.trishaw_seat() + Vector3.DOWN * p.SEAT_HIP)
		else:
			p.global_transform = Transform3D(host.global_basis, host.global_position + host.global_basis * HANG)
		p.velocity = Vector3.ZERO
		p.speed = 0.0
		return true
	if p.mode != "walk" or p.parked or not p._ijp("use"):
		return false
	for r: Node3D in _locals(p):
		if r == p or not is_instance_valid(r) or r.mode not in ["trishaw", "jetpack"] or taken(r) or r.carried_by != null:
			continue
		if r.global_position.distance_to(p.global_position) <= RANGE:
			board(p, r)
			if r.mode == "jetpack": _say(p, "%s holds on to %s. Interact or Jump to let go." % [_name(p), _name(r)])
			return true
	return false

static func board(p: Node3D, r: Node3D):
	p.carried_by = r
	r.carrying = p
	p.parked = true
	p.hold_clip = "sit" if r.mode == "trishaw" else ("fly" if p.rider_anim and p.rider_anim.has_animation("fly") else "idle")

static func release(p: Node3D):
	var host = p.carried_by
	p.carried_by = null
	if is_instance_valid(host) and host.carrying == p: host.carrying = null
	p.parked = false
	p.hold_clip = ""
	p.velocity = Vector3.ZERO
	if is_instance_valid(host) and host.mode == "trishaw":
		var m := _main(p)
		p.global_position = m.coop.step_down(p, host) if m and m.get("coop") else p.global_position + p.global_basis.x * 1.5
