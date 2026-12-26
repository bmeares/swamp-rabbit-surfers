extends RefCounted
## One rider's free riding streak. Only the rider's own physics ticks advance it.
const RIDES := ["bike", "ebike", "cargo_bike", "bmx", "scooter", "longboard", "skates"]
const LINK_SECONDS := 3.0
const WHEELIE_TENTHS := 20  # Two seconds rolling on the back wheel earns one link.
const AIR_SECONDS := 0.18
const CLEAN_IMPACT := 9.5  # m/s down. A bunny hop lands at about 6, a double hop at 8.
const CUE := preload("res://player/trick_cue.gd")

var chain := 0
var _left := 0.0
var _wheelie := 0.0
var _tenths := 0
var _wheelie_best := false
var _manual := false
var _moves := 0
var _pose := ""
var _pose_time := 0.0

func active() -> bool:
	return chain > 0 or _moves > 0 or _wheelie > 0.0

func reset():
	chain = 0
	_left = 0.0
	_wheelie = 0.0
	_tenths = 0
	_wheelie_best = false
	_moves = 0
	_pose = ""
	_pose_time = 0.0

func tick(rider: CharacterBody3D, floor: bool, dt: float):
	# Scripted tricks (including Trick Jam) and the replicated pose never score.
	if rider.mode not in RIDES or rider.air_tricks or not rider.is_multiplayer_authority() \
			or (rider.trick_kind != "" and not rider.trick_controlled) \
			or rider.speed < 1.5 or rider.is_on_wall() or rider._blocked_move_s > 0.0:
		reset()
		return
	if floor and rider.trick_kind in ["wheelie", "manual"] and rider._ip("trick") and _moves == 0:
		_manual = rider.trick_kind == "manual"
		_hold(rider, dt)
		return
	if _wheelie > 0.0:
		if _tenths >= WHEELIE_TENTHS:
			_show_wheelie(rider)
			_left = LINK_SECONDS
		_wheelie = 0.0
		_tenths = 0
		_wheelie_best = false
	if not floor and rider._trick_airborne and rider.trick_kind in ["tabletop", "superman", "twirl"]:
		if _pose != rider.trick_kind:
			# A collision can interrupt scoring while the animation keeps playing.
			if rider.trick_time > 0.0: return
			_moves += 1
			_pose = rider.trick_kind
			_pose_time = 0.0
		_pose_time += dt
	if _moves > 0:
		if not floor: return
		# Called before _feel_tick clears the last airborne velocity.
		if _pose_time < AIR_SECONDS or -rider._fall_vy > CLEAN_IMPACT:
			reset()
			return
		var best := _link(rider, _moves)
		CUE.show_on(rider, "Clean landing" if chain == 1 else "Clean ×%d" % chain, best)
		_moves = 0
		_pose = ""
		_pose_time = 0.0
		return
	_left -= dt
	if _left <= 0.0: chain = 0

func _link(rider: Node, count: int) -> bool:
	chain += count
	_left = LINK_SECONDS
	return _record(rider, "best_chain", chain) and chain > 1

func _hold(rider: Node, dt: float):
	var previous := _tenths
	_wheelie += dt
	# Completed tenths only. Allow for accumulated precision error at the frame boundary.
	_tenths = floori(_wheelie * 10 + 1e-6)
	if _tenths < WHEELIE_TENTHS or _tenths == previous: return
	var first := previous < WHEELIE_TENTHS
	if first: _wheelie_best = _link(rider, 1)
	# Keep the slot current even when quitting mid-wheelie. Only the usual autosave writes to disk.
	if _record(rider, "best_manual_tenths" if _manual else "best_wheelie_tenths", _tenths): _wheelie_best = true
	if first or _tenths % 50 == 0: _show_wheelie(rider)

func _show_wheelie(rider: Node):
	var words := ("Manual" if _manual else "Wheelie") + " %.1f s" % (_tenths / 10.0)
	if chain > 1: words += " ×%d" % chain
	CUE.show_on(rider, words, _wheelie_best)

# A Guest's empty save is also how co-op recognizes a temporary rider. Keep their
# best on the membership itself, leaving that save empty and the host's untouched.
static func _record(rider: Node, key: String, value: int) -> bool:
	var main := rider.get_node_or_null("/root/Main")
	if main == null: return false
	var profile: Dictionary
	var member := {}
	if rider.coop_index > 0:
		for m in main.coop.members:
			if m.rider == rider:
				member = m
				break
		if member.is_empty(): return false
		profile = member.save if member.slot > 0 else member
	elif main.has_method("me") and main.me() == rider:
		profile = main.save
	else:
		return false
	var records: Dictionary = profile.get_or_add("bike_tricks", {})
	if value <= int(records.get(key, 0)): return false
	records[key] = value
	if not member.is_empty() and member.slot > 0: member.dirty = true
	return true
