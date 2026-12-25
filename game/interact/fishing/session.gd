extends RefCounted
# One person with a line in the water: the cast, the quiet, a shadow that comes and nudges, the float that goes under, a
# short pull, and then she turns round and holds it up. Nobody can lose anything here: whoever is too late waits a few
# seconds for the next one, and moving the stick puts the rod away at any time.
const ANGLER = preload("res://interact/fishing/angler.gd")
const TACKLE = preload("res://interact/fishing/tackle.gd")
const SOUND = preload("res://interact/fishing/sounds.gd")
const SHOT = preload("res://interact/fishing/shot.gd")
const FACE = preload("res://home/face.gd")
const FX = preload("res://content/handwork/fx.gd")

enum {NOTE, CAST, WAIT, BITE, PULL, LAND, SHOW, BACK, READY, OUT}
const REST := .60              # rad: how the rod is held while nothing happens
const LET_FLY := .47           # s into the cast
const BITE_S := 2.6            # s to answer, a little more for the great ones
const SMALL_M := .24
const STICK := .42

var host: Node                 # fishing.gd
var p: CharacterBody3D
var guest := false
var spot := {}                 # water.gd: {at, place, dir}
var step := CAST
var t := 0.0                   # s in this step
var tackle: Node3D
var hands := ANGLER.new()
var shot: RefCounted
var over := false

# for signs.gd
var words := ""
var words_key := false
var bubble := Vector3.INF
var pulling := -1.0
var held := false
var card := {}

var _mode := "walk"            # what she got off
var _marker: Node3D            # her ride, beside her
var _marker_in := 0            # frames until it stands there: getting off is enough work for one frame
var _yaw := 0.0                # where she turns to
var _stood := Vector3.ZERO
var _float := Vector3.ZERO     # where the float really is
var _flight := Vector3.ZERO
var _flown := false
var _wait := 4.0               # s until it bites
var _nudges: Array = []
var _dip := 0.0
var _rock := 0.0               # the wave of a great one
var _came := Vector3.FORWARD   # from where the fish comes, seen from the float
var _nose := 9.0               # m from its nose to the float
var _next := {}                # what is on its way
var _sign := {}                # a great one that only passes by
var _sign_said := false
var _tap := 0.0
var _splash_in := 0.0
var _wake_in := 0.0
var _hook := Vector3.ZERO
var _thing := Transform3D()    # the catch
var _thing_from := Transform3D()
var _rod_from := Transform3D()
var _rod_t := 9.0
var _casts := 0
var _told := 0.0               # s the words at the bottom still stand
var _look := false
var _seat := {}                # where the camera sits while she waits
var _leave := 0.0              # s of a swimming shadow after she let it go
var _gone := 0.0               # m, how long that shadow is
var lens: Camera3D             # who looks at it (fishing.gd)
var narrow := false            # their picture is higher than wide: a divided screen, a phone on end
var _n := 0

# note: she has just taken the rod off Frank's fence; {name, letter, go, rod: where it leaned}
func start(host_: Node, p_: CharacterBody3D, spot_: Dictionary, tackle_: Node3D, note := {}):
	host = host_
	p = p_
	spot = spot_
	tackle = tackle_
	guest = p.coop_index > 0
	_mode = p.mode
	_stood = p.global_position
	_seat = _find_seat()
	if _mode != "walk":
		p.mode = "walk"
		_marker_in = 3
	p.parked = true
	p.hold_clip = "idle"
	p.velocity = Vector3.ZERO
	p.speed = 0.0
	_yaw = _yaw_of(spot.dir)
	p.set_meta("own_view", true)
	_open_view()
	if note.is_empty():
		_cast()
		return
	_go(NOTE)
	tackle.rod.global_transform = note.rod
	tackle.rod.visible = true
	_hand_over_rod()
	_n += 1
	card = note.duplicate()
	card.n = _n

static func _yaw_of(dir: Vector3) -> float: return atan2(-dir.x, -dir.z)

# Somebody has come to fish beside her: her bike rolls out of their picture.
func make_room():
	if not is_instance_valid(_marker) or not host.in_picture(_marker.global_position): return
	var side: Vector3 = (spot.dir as Vector3).cross(Vector3.UP).normalized() * -float(_seat.side)
	_marker.create_tween().tween_property(_marker, "global_position", host.room_for_ride(p, side, spot.dir), .7).set_trans(Tween.TRANS_SINE)

# Player 1 looks at once. A friend does as soon as they have a picture of their own: one for everybody is divided first.
func _open_view():
	var own: Dictionary = host.own_picture(p)
	if own.is_empty(): return
	shot = SHOT.new()
	shot.begin(p, own.where, own.now)
	if step in [LAND, SHOW]: _look_at_her()
	else: _look_over_shoulder(54.0)

func _go(what: int):
	step = what
	t = 0.0
	held = false

func say(line: String, secs := 0.0, key := false):
	words = line
	words_key = key
	_told = secs

# --- the button --------------------------------------------------------------------------------------------------------------
func press():
	match step:
		NOTE: if t > .6: _cast()
		WAIT: _too_soon()
		BITE: _strike()
		PULL: _tap = .38
		SHOW: if t > .6: _let_go()
		READY: if t > .2: _cast()

func _pressed() -> bool:
	return p._ijp("jump") or p._ijp("use")

func _held() -> bool:
	return held or p._ip("jump") or p._ip("use") or _tap > 0.0

func _wants_out() -> bool:
	return (p._walk_stick().length() > STICK or p._ijp("gear") or p._ijp("cycle_mode")) and not (step == CAST and t < .3)

# --- every drawn frame ------------------------------------------------------------------------------------------------------------
func tick(dt: float, deaf := false):
	t += dt
	_tap = maxf(0.0, _tap - dt)
	if _marker_in > 0 and step != OUT:
		_marker_in -= 1
		if _marker_in == 0: _marker = host.leave_ride(_mode, p, spot.dir, _seat.side)
	if _told > 0.0:
		_told -= dt
		if _told <= 0.0 and step in [WAIT, BITE]: say("")
	if hands.rig() != p.rider_skel: hands.attach(p.rider_skel)
	if not deaf and _wants_out() and step != OUT:
		if step == SHOW and t > .8: _let_go(true)
		elif step not in [SHOW, LAND, BACK]: _leave_now()
		elif step == BACK: _look = true
	if not deaf and _pressed() and (t > .12 or step == BITE): press()
	if shot == null and step != OUT: _open_view()
	if absf(wrapf(_yaw - p.rotation.y, -PI, PI)) > .002: p._face(lerp_angle(p.rotation.y, _yaw, 1.0 - exp(-9.0 * dt)))
	match step:
		NOTE: _ready_again()
		CAST: _casting()
		WAIT: _waiting(dt)
		BITE: _biting(dt)
		PULL: _pull(dt)
		LAND: _landing()
		SHOW: _showing()
		BACK: _going_back()
		READY: _ready_again()
		OUT: _putting_away()
	_swim_off(dt)
	tackle.tick(dt)
	if shot: shot.tick(dt)

# --- how she stands -----------------------------------------------------------------------------------------------------------------
func _feet() -> Vector3: return p.get_global_transform_interpolated().origin
func _fwd() -> Vector3: return -p.global_basis.z.normalized()
func _right() -> Vector3: return p.global_basis.x.normalized()

# angle: of the rod over the ground, past 90 degrees it is behind her. side, up, ahead: where its butt is.
func _hold_rod(angle: float, side: float, up: float, ahead: float, lean_in := -.05):
	var f := _fwd()
	var r := _right()
	var base := _feet() + r * side + Vector3.UP * up + f * ahead
	var along := (f * cos(angle) + Vector3.UP * sin(angle) + r * lean_in).normalized()
	var want := Transform3D(Basis(), base)
	if _rod_t < 1.0:          # out of the grass and into her hands
		tackle.hold(base, along, (Vector3.UP * cos(angle) - f * sin(angle)))
		want = tackle.rod.global_transform
		tackle.rod.global_transform = _rod_from.interpolate_with(want, smoothstep(0.0, 1.0, _rod_t))
	else: tackle.hold(base, along, (Vector3.UP * cos(angle) - f * sin(angle)))
	base = tackle.rod.global_position
	along = tackle.rod.global_basis.y
	hands.reach("L", base + along * .17, (f * .55 - r * .62 - Vector3.UP * .22).normalized())
	hands.reach("R", base + along * .40, (f * .50 + r * .62 - Vector3.UP * .28).normalized())

# The rod stands in the grass beside her while both hands are full.
func _plant_rod():
	var side := spot.dir.cross(Vector3.UP).normalized() as Vector3
	var foot := _feet() + side * .50 - (spot.dir as Vector3) * .10
	tackle.hold(foot, (Vector3.UP + side * .16 + (spot.dir as Vector3) * .10), spot.dir)
	var stands: Transform3D = tackle.rod.global_transform
	if _rod_t < 1.0: tackle.rod.global_transform = _rod_from.interpolate_with(stands, smoothstep(0.0, 1.0, _rod_t))

func _hand_over_rod():
	_rod_from = tackle.rod.global_transform
	_rod_t = 0.0

static func _along(x: float, keys: Array) -> float:
	for i in keys.size() - 1:
		if x <= keys[i + 1][0]: return lerpf(keys[i][1], keys[i + 1][1], smoothstep(keys[i][0], keys[i + 1][0], x))
	return keys[-1][1]

# --- the cast --------------------------------------------------------------------------------------------------------------------------
func _cast():
	_go(CAST)
	_casts += 1
	_flown = false
	bubble = Vector3.INF
	pulling = -1.0
	card = {}
	say("")
	_next = {}
	_nose = 9.0
	hands.back = 0.0
	tackle.rod.visible = true
	tackle.bob.visible = true
	tackle.line.visible = true
	_look_over_shoulder(50.0)

func _casting():
	_rod_t += p.get_process_delta_time() / .22
	var a := _along(t, [[0.0, REST], [.34, 2.30], [.42, 2.36], [.60, .30], [.95, REST]])
	_hold_rod(a, _along(t, [[0.0, .12], [.34, .27], [.45, .25], [.62, .12]]), _along(t, [[0.0, .93], [.34, 1.20], [.44, 1.20], [.62, 1.02], [.95, .93]]), _along(t, [[0.0, .20], [.34, .04], [.44, .10], [.60, .40], [.95, .20]]))
	hands.turn = _along(t, [[0.0, 0.0], [.32, -.34], [.44, -.30], [.60, .16], [.95, 0.0]])
	hands.nod = _along(t, [[.4, 0.0], [1.0, .12]])
	var f := _fwd()
	if t < .60: tackle.pull(_along(t, [[.1, 0.0], [.36, .16], [.50, .46], [.60, .05]]), -f + Vector3.DOWN * .4)
	else: tackle.pull(_along(t, [[.60, .05], [.68, .30], [.84, .02], [1.0, .06]]), f + Vector3.DOWN)
	var tip: Vector3 = tackle.tip()
	if t < LET_FLY:
		_float = tip + Vector3.DOWN * .30 - f * .10 * sin(t * 8.0)
		_flight = _float
		tackle.bob.global_transform = Transform3D(Basis.from_scale(Vector3.ONE * _float_m()), _float)
		tackle.thread(_float, 0.0)
		return
	if not _flown:
		_flown = true
		SOUND.play(host, "cast", tip)
		_flight = _float
	var far: float = _flight.distance_to(spot.at)
	var u := clampf((t - LET_FLY) / (.46 + far * .040), 0.0, 1.0)
	_float = _flight.lerp(spot.at, u) + Vector3.UP * sin(u * PI) * (.75 + far * .10)
	tackle.bob.global_transform = Transform3D(Basis(_right(), u * 9.0).scaled(Vector3.ONE * _float_m()), _float)
	tackle.thread(_float, .12 + .35 * u)
	if u >= 1.0: _landed_float()

# From far away it is drawn larger, so that nobody has to look for it.
func _float_m() -> float:
	return TACKLE.FLOAT_M * (clampf(lens.global_position.distance_to(_float) * .21, 1.0, 3.4) if is_instance_valid(lens) else 1.6)

func _landed_float():
	_float = spot.at
	SOUND.play(host, "plop", _float)
	tackle.ring(_float, 2.3)
	tackle.ring(_float, 1.2, .7, .9)
	FX.drops(host, _float, 7)
	p.rumble.give("bell", .7)
	_await(false)

# --- the quiet -------------------------------------------------------------------------------------------------------------------------
# soon: after a miss the next one is already on its way.
func _await(soon: bool):
	_go(WAIT)
	bubble = Vector3.INF
	pulling = -1.0
	hands.back = 0.0
	hands.turn = 0.0
	hands.nod = .12
	var what: Dictionary = host.what_comes(self)
	_next = what.fish
	_sign = what.get("sign", {})
	_sign_said = false
	var count := randi_range(1, 3) if not soon else 1
	_wait = randf_range(1.9, 3.0) if soon else randf_range(2.7, 5.4)
	if host.catches() == 0 and _casts == 1: _wait = 3.4; count = 2
	if not _sign.is_empty(): _wait = 6.6; count = 1
	if _next.kind == "great": _wait = 5.6; count = 3
	_nudges = []
	for i in count: _nudges.append(_wait - (count - i) * randf_range(.62, .80))
	_came = _from_where()
	_nose = 9.0
	if host.catches() < 2 and not soon: say("Wait until the float goes under.", 6.0)

# Out of the open water, not through the bank.
func _from_where() -> Vector3:
	for i in 9:
		var dir: Vector3 = (spot.dir as Vector3).rotated(Vector3.UP, randf_range(-1.9, 1.9))
		if host.water.wet(spot.at + dir * 2.7): return dir
	return spot.dir

static func long_of(f: Dictionary) -> float:
	if f.get("kind", "") == "finds": return 0.0
	if f.get("kind", "") == "great": return 2.7 if f.id == "professor" else 2.2
	return clampf(.34 + float(f.show) * 1.75, .55, 1.5)

func _waiting(dt: float):
	_hold_rod(REST + .02 * sin(t * 1.3), .12, .93, .20)
	_rock = move_toward(_rock, 0.0, dt * .05)
	_dip = lerpf(_dip, 0.0, 1.0 - exp(-7.0 * dt))
	var first: float = _nudges[0]
	_nose = _along(t, [[first - 1.9, 3.4], [first, .10]])
	for k in _nudges.size():
		var u: float = t - float(_nudges[k])
		if u < 0.0: break
		if u < dt:
			_dip = .045
			SOUND.play(host, "nibble", _float, randf_range(.9, 1.15) if long_of(_next) < 1.2 else .72)
			tackle.ring(_float, 1.0, .55, 1.1)
			p.rumble.give("bell", .8)
		_nose = .10 - .10 * sin(clampf(u / .16, 0.0, 1.0) * PI) + .24 * sin(clampf((u - .12) / .5, 0.0, 1.0) * PI)
	if not _sign.is_empty() and t < first - 1.9: _pass_by()
	else: _draw_shadow(long_of(_next), smoothstep(first - 1.9, first - 1.1, t))
	_wake_in -= dt
	if _wake_in < 0.0 and _nose < 3.2 and _nose > .4 and long_of(_next) > 0.0:
		_wake_in = .42
		tackle.ring((spot.at as Vector3) + _came * _nose, .5 + .35 * long_of(_next), .45, .9)
	_bob()
	tackle.pull(.06 + _dip * 1.6, _float - tackle.tip())
	if t >= _wait: _bite()

func _bob():
	_float = (spot.at as Vector3) + Vector3.UP * (.018 + .011 * sin(t * 2.1) + _rock * sin(t * 4.4) - _dip)
	tackle.bob.global_transform = Transform3D(Basis(_right(), .10 * sin(t * 1.7) + _rock * 3.0 * sin(t * 4.4 + .8)).scaled(Vector3.ONE * _float_m()), _float)
	tackle.thread(_float + Vector3.UP * _float_m() * 1.22, .22)

func _draw_shadow(long: float, fade: float):
	if long <= 0.0:
		tackle.shade.visible = false
		return
	var side := _came.cross(Vector3.UP) * .55 * sin(clampf(_nose, 0.0, 3.4) * .9)
	var way := -(_came * maxf(_nose, .3) + side).normalized()
	tackle.swim((spot.at as Vector3) + _came * _nose + side - way * long * .5, way, long, fade, 5.0 + 5.0 * clampf(_nose, 0.0, 1.0))

# One of the two great ones goes by. The water rises and falls again, and the small fish wait.
func _pass_by():
	var u := clampf((t - .4) / 3.3, 0.0, 1.0)
	var across := _came.cross(Vector3.UP)
	var at: Vector3 = (spot.at as Vector3) + _came * .55 + across * lerpf(-3.2, 3.2, u)
	tackle.swim(at, across, long_of(_sign), smoothstep(0.0, .22, u) * (1.0 - smoothstep(.76, 1.0, u)), 3.0, .07)
	if u > .42 and not _sign_said:
		_sign_said = true
		_rock = .055
		tackle.ring(at, 4.4, 1.0, 2.4)
		tackle.ring(_float, 2.6, .8, 1.9)
		SOUND.play(host, "bite", at, .55)
		p.rumble.give("splash", .5)
		say(host.sign_line(_sign), 4.2)

func _too_soon():
	if t < .5: return
	_dip = .03
	tackle.ring(_float, .9, .5, 1.0)
	_wait = maxf(_wait, t + 1.3)
	if not _nudges.is_empty() and t > float(_nudges[0]) - .6: _nudges = [_wait - .7]
	say(host.early_line(), 2.6)

func _bite():
	_go(BITE)
	say("")
	bubble = _float
	SOUND.play(host, "bite", _float, .7 if long_of(_next) > 1.6 else 1.0)
	tackle.ring(_float, 2.6, 1.0, 1.3)
	tackle.ring(_float, 1.4, .9, .8)
	FX.drops(host, _float, 9)
	p.rumble.give("splash", 1.2)
	hands.nod = .2
	_look_over_shoulder(44.0)

func _biting(dt: float):
	var under := smoothstep(0.0, .12, t)
	_dip = .30 * under + .05 * sin(t * 13.0)
	_float = (spot.at as Vector3) + Vector3.DOWN * _dip + Vector3(sin(t * 5.0), 0, cos(t * 4.0)) * .10
	tackle.bob.global_transform = Transform3D(Basis.from_scale(Vector3.ONE * _float_m()), _float)
	_hold_rod(REST - .16 + .03 * sin(t * 17.0), .12, .93, .22)
	tackle.pull(.34 + .07 * sin(t * 15.0), _float - tackle.tip())
	tackle.thread(Vector3(_float.x, spot.at.y, _float.z), .03)
	_nose = -.15
	_draw_shadow(long_of(_next), 1.0)
	bubble = spot.at
	if t > .3 and _held():      # the button was down already
		_strike()
		return
	_splash_in -= dt
	if _splash_in < 0.0:
		_splash_in = .55
		tackle.ring(spot.at, 1.5, .8, 1.0)
		p.rumble.give("planks", 2.0)
	if t > (BITE_S if _next.kind != "great" else BITE_S + .8): _miss()

func _miss():
	_dip = -.10
	SOUND.play(host, "plop", spot.at, 1.2)
	tackle.ring(spot.at, 1.6)
	say(host.miss_line(), 3.4)
	_look_over_shoulder(50.0)
	_await(true)

# --- the pull ------------------------------------------------------------------------------------------------------------------------------
func _strike():
	_go(PULL)
	say("")
	pulling = 0.0
	_tap = .38
	_hook = spot.at
	_splash_in = 0.0
	tackle.bob.visible = false
	p.rumble.give("bump", .7)
	SOUND.play(host, "reel", tackle.tip())

func _pull(dt: float):
	var great: bool = _next.kind == "great"
	var long := 5.2 if great else (1.0 if _next.kind == "finds" else clampf(.55 + long_of(_next) * .95, .95, 2.0))
	pulling = minf(1.0, pulling + dt / long * (1.0 if _held() else .34))
	# a great one takes the line back three times, and three times it comes again
	var surge := maxf(0.0, sin(pulling * PI * 6.0)) if great else 0.0
	var strain := (.55 + .10 * sin(t * 11.0) + .16 * sin(t * 6.3)) * (1.0 if _held() else .72) + surge * .32 + (.18 if great else 0.0)
	if _next.kind == "finds": strain = .42 + .03 * sin(t * 5.0)
	var side: Vector3 = (spot.dir as Vector3).cross(Vector3.UP)
	var wide := (.55 if great else .34) if _next.kind != "finds" else .05
	var want: Vector3 = (spot.at as Vector3) - (spot.dir as Vector3) * pulling * 1.7 + side * wide * sin(t * 3.4) + side * wide * .4 * sin(t * 7.1)
	if host.water.wet(want): _hook = _hook.lerp(want, 1.0 - exp(-9.0 * dt))
	_hold_rod(REST + .30 + .10 * sin(t * 6.3) - surge * .22, .12, .90, .24)
	tackle.pull(strain, _hook - tackle.tip())
	tackle.thread(_hook, .0)
	hands.back = (.10 if not great else .20) * (.6 + strain * .6)
	hands.turn = .10 * sin(t * 3.4)
	var way: Vector3 = ((spot.dir as Vector3) + side * .8 * sin(t * 4.2)).normalized()
	if _next.kind != "finds": tackle.swim(_hook + way * long_of(_next) * .5, way, long_of(_next), 1.0, 15.0, .17)
	else: tackle.shade.visible = false
	bubble = _hook
	_splash_in -= dt
	if _splash_in < 0.0:
		_splash_in = randf_range(.22, .42)
		tackle.ring(_hook, randf_range(1.3, 2.1) * (1.5 if great else 1.0), .9, 1.1)
		if _next.kind != "finds": FX.drops(host, _hook + Vector3.UP * .05, 8 if not great else 14)
		if _held(): SOUND.play(host, "reel", tackle.tip(), randf_range(.94, 1.08))
		p.rumble.give("planks", 3.0 + 2.0 * strain)
		if surge > .5: p.rumble.give("bump", .6)
	if pulling >= 1.0: _pull_out()

# --- up it comes ---------------------------------------------------------------------------------------------------------------------------
func _pull_out():
	_go(LAND)
	bubble = Vector3.INF
	pulling = -1.0
	tackle.shade.visible = false
	tackle.line.visible = false
	tackle.hang(_next.id)
	tackle.fish.visible = true
	tackle.fish.set_instance_shader_parameter("pace", 17.0)
	_thing_from = Transform3D(Basis(Vector3.UP, 1.2) * Basis(Vector3.BACK, 1.3), _hook)
	_hand_over_rod()
	hands.back = 0.0
	hands.turn = 0.0
	hands.nod = 0.0
	hands.rest()
	SOUND.play(host, "splash", _hook)
	FX.drops(host, _hook, 22)
	tackle.ring(_hook, 3.0)
	tackle.ring(_hook, 1.7, .9, 1.0)
	p.rumble.give("splash", 1.0)
	_yaw = _yaw_to_lens()
	if shot: _look_at_her()

# She holds it up to whoever is looking, with the water behind her.
func _yaw_to_lens() -> float:
	if shot: return _yaw_of(-(spot.dir as Vector3)) + .10
	if not is_instance_valid(lens): return p.rotation.y
	var to := lens.global_position - p.global_position
	return _yaw_of(Vector3(to.x, 0, to.z).normalized())

func _show_size() -> float: return float(_next.show)

# Where it is in her hands.
func _in_hands() -> Transform3D:
	var f := _fwd()
	var r := _right()
	var u := Vector3.UP
	var big := _show_size()
	var b: Basis
	match str(_next.get("hold", "across")):
		"front": b = Basis(f, u, f.cross(u)) * Basis(Vector3.UP, .62)
		"flat": b = Basis(u, f, u.cross(f)) * Basis(Vector3.BACK, .16)
		_: b = Basis(-r, u, (-r).cross(u)) * Basis(Vector3.UP, .16) * Basis(Vector3.BACK, .15)
	var up := 1.17 - .10 * clampf(big - .4, 0.0, .8) if big >= SMALL_M else 1.24
	return Transform3D(b, _feet() + u * up + f * (.36 + .10 * big))

func _carry(at: Transform3D, wag: float):
	var big := _show_size()
	var tilt := Basis(_fwd(), wag * .10)
	tackle.fish.global_transform = Transform3D((tilt * at.basis).scaled(Vector3.ONE * big), at.origin)
	var r := _right()
	var f := _fwd()
	var kind := str(_next.get("hold", "across"))
	var half := clampf(big * (.30 if kind == "across" else .36), .06, .30)
	var low := -.17 * big - .015 if kind == "across" else -.10 * big
	var lift: Vector3 = tilt * r
	hands.reach("L", at.origin + lift * half + Vector3.UP * low - f * .02, (f * .74 - r * .26 + Vector3.UP * .22).normalized())
	hands.reach("R", at.origin - lift * half + Vector3.UP * low - f * .02, (f * .74 + r * .26 + Vector3.UP * .22).normalized())

func _landing():
	_rod_t += p.get_process_delta_time() / .34
	_plant_rod()
	tackle.pull(0.0, Vector3.UP)
	var u := clampf(t / .62, 0.0, 1.0)
	var goal := _in_hands()
	var at := _thing_from.interpolate_with(goal, smoothstep(0.0, 1.0, u))
	at.origin = _thing_from.origin.lerp(goal.origin, u) + Vector3.UP * sin(u * PI) * .85
	if _next.kind != "finds": tackle.fish.set_instance_shader_parameter("beat", .32)
	tackle.fish.global_transform = Transform3D(at.basis.orthonormalized().scaled(Vector3.ONE * _show_size() * lerpf(.75, 1.0, u)), at.origin)
	if u > .35:
		var b := at
		at = goal
		_carry(goal, 0.0)
		tackle.fish.global_transform = Transform3D(b.basis.orthonormalized().scaled(Vector3.ONE * _show_size() * lerpf(.75, 1.0, u)), b.origin)
	if u >= 1.0: _hold_up()

func _hold_up():
	_go(SHOW)
	FACE.wear(p, "happy")
	hands.tip_head = .12
	if _show_size() > .7: hands.back = .13
	_n += 1
	card = host.caught(self, _next)
	card.n = _n
	card.go = "Keep it" if _next.kind == "finds" else "Back you go"
	SOUND.play(host, "great" if _next.kind == "great" else "new" if card.new else "catch", null)
	if card.new or _next.kind == "great": FX.stars(host, _in_hands().origin + Vector3.UP * .28)
	p.rumble.give("find")

func _showing():
	_plant_rod()
	_rod_t += p.get_process_delta_time() / .34
	var alive: bool = _next.kind != "finds"
	var burst := maxf(0.0, sin(t * 2.6)) ** 6.0 if alive else 0.0        # it wriggles, then thinks about it
	if t < .7 and alive: burst = 1.0
	tackle.fish.set_instance_shader_parameter("beat", .03 + .20 * burst if str(_next.get("hold", "across")) == "across" and alive else 0.0)
	_carry(_in_hands(), burst * sin(t * 21.0) + .25 * sin(t * 1.4))

# --- back you go ----------------------------------------------------------------------------------------------------------------------------
func _let_go(and_leave := false):
	_go(BACK)
	_look = and_leave
	card = {}
	hands.tip_head = 0.0
	hands.back = 0.0
	_thing = _in_hands()
	_leave = 0.0
	if _next.kind == "finds": SOUND.play(host, "plop", null, 1.5)
	else: _yaw = _yaw_of(spot.dir)
	_look_over_shoulder(50.0)

func _going_back():
	_plant_rod()
	if _next.kind == "finds":              # into her bag
		var u := clampf(t / .5, 0.0, 1.0)
		var hip := _feet() + Vector3.UP * .95 - _fwd() * .16 + _right() * .16
		var from := _in_hands()
		tackle.fish.global_transform = Transform3D(from.basis.scaled(Vector3.ONE * _show_size() * (1.0 - u * .96)), from.origin.lerp(hip, smoothstep(0.0, 1.0, u)) + Vector3.UP * sin(u * PI) * .22)
		if u > .3: hands.rest()
		if u >= 1.0: _after()
		return
	if t < .42:                            # she turns to the water with it
		_thing = _in_hands()
		_carry(_thing, 0.0)
		return
	hands.rest()
	var u := clampf((t - .42) / .50, 0.0, 1.0)
	var to: Vector3 = _home_water()
	var at := _thing.origin.lerp(to, u) + Vector3.UP * sin(u * PI) * .45
	var dive := Basis(_right(), -u * 1.0) * _thing.basis
	tackle.fish.set_instance_shader_parameter("beat", .26)
	tackle.fish.global_transform = Transform3D(dive.orthonormalized().scaled(Vector3.ONE * _show_size()), at)
	if u < 1.0: return
	SOUND.play(host, "splash", to, 1.15 if _show_size() < .5 else .85)
	FX.drops(host, to, 14)
	tackle.ring(to, 2.6)
	tackle.ring(to, 1.4, .9, .9)
	p.rumble.give("bell")
	_hook = to
	_leave = 1.9
	_gone = long_of(_next)
	_after()

func _home_water() -> Vector3:
	for k in [.45, .62, .8]:
		var q: Vector3 = _stood.lerp(spot.at, k)
		if host.water.wet(q): return Vector3(q.x, spot.at.y, q.z)
	return spot.at

# Its shadow turns once and is gone.
func _swim_off(dt: float):
	if _leave <= 0.0 or step not in [READY, CAST, BACK, OUT]: return
	_leave -= dt
	var u := 1.0 - _leave / 1.9
	var side: Vector3 = (spot.dir as Vector3).cross(Vector3.UP)
	var way: Vector3 = ((spot.dir as Vector3) + side * (.9 - u * 1.4)).normalized()
	if _gone > 0.0: tackle.swim(_hook + way * (.3 + u * u * 4.2), way, _gone, (1.0 - u) * .95, 11.0, .15)
	if _leave <= 0.0: tackle.shade.visible = false

func _after():
	tackle.fish.visible = false
	FACE.wear(p, "")
	hands.rest()
	if _look:
		_leave_now()
		return
	_go(READY)
	_yaw = _yaw_of(spot.dir)
	_hand_over_rod()
	say("Cast again", 0.0, true)

func _ready_again():
	_rod_t += p.get_process_delta_time() / .38
	_hold_rod(REST + .25 + .02 * sin(t * 1.3), .14, .93, .20)
	tackle.pull(.02, Vector3.DOWN)
	var tip: Vector3 = tackle.tip()
	_float = tip + Vector3.DOWN * .42 + _right() * .03 * sin(t * 2.4)
	var on := _rod_t >= 1.0
	tackle.bob.visible = on
	tackle.line.visible = on
	tackle.bob.global_transform = Transform3D(Basis.from_scale(Vector3.ONE * _float_m()), _float)
	tackle.thread(_float + Vector3.UP * _float_m() * 1.22, 0.0)

# --- the views ---------------------------------------------------------------------------------------------------------------------------------
func _look_over_shoulder(fov: float):
	if shot == null: return
	var dir: Vector3 = spot.dir
	var side := dir.cross(Vector3.UP).normalized()
	var k: float = float(_seat.get("side", 1.0))
	var mix := .58 if float(_seat.from.y - p.global_position.y) > 3.2 else .66
	shot.aim(_seat.from, (p.global_position + side * .30 * k + Vector3.UP * 1.15).lerp(spot.at, mix), fov)

# Beside her and a little higher, on the side from which nothing hides her or the float: neither the bank nor a tree nor tall bank plants.
func _find_seat() -> Dictionary:
	var dir: Vector3 = spot.dir
	var side := dir.cross(Vector3.UP).normalized()
	var space := p.get_world_3d().direct_space_state
	var plants := _bank_plants()
	var aims: Array[Vector3] = [p.global_position + Vector3.UP * 1.15, spot.at + Vector3.UP * .2]
	var candidates := []
	for up in [2.9, 3.5, 4.2]:
		for k in [1.0, -1.0]:
			candidates.append({"from": p.global_position - dir * 2.0 + side * 1.55 * k + Vector3.UP * up, "side": k})
	# If tall bank reeds crowd the default seats, step slightly farther back/wider or higher so both rider and float stay clear.
	for cfg in [[2.4, 2.25, 3.4], [2.4, 2.25, 4.2], [1.5, 2.35, 3.6], [2.2, 1.25, 4.6], [2.8, 2.4, 4.8]]:
		for k in [1.0, -1.0]:
			candidates.append({"from": p.global_position - dir * float(cfg[0]) + side * float(cfg[1]) * k + Vector3.UP * float(cfg[2]), "side": k})
	var best := {}
	var best_cost := INF
	for c: Dictionary in candidates:
		var from: Vector3 = c.from
		var clear := true
		for way in [[p.global_position + Vector3.UP * 1.5, from], [from, spot.at + Vector3.UP * .2]]:
			var ray := PhysicsRayQueryParameters3D.create(way[0], way[1])
			ray.exclude = [p.get_rid()]
			if not space.intersect_ray(ray).is_empty(): clear = false; break
		if not clear: continue
		var cost := _foliage_cost(from, aims, plants)
		if cost <= 0.0: return c
		if cost < best_cost:
			best_cost = cost
			best = c
	return best if not best.is_empty() else {"from": p.global_position - dir * 2.0 + side * 1.55 + Vector3.UP * 2.9, "side": 1.0}

# Tall bank plants and shrubs (MultiMeshInstance3D without physics bodies) near the rider.
func _bank_plants() -> Array:
	var out := []
	var world: Node = host.main.get_node_or_null("World") if host and host.main else null
	if world == null: return out
	var origin := p.global_position
	var near_box := AABB(origin - Vector3(11.0, 6.0, 11.0), Vector3(22.0, 14.0, 22.0))
	for node in world.find_children("nature_*", "MultiMeshInstance3D", true, false):
		var mmi := node as MultiMeshInstance3D
		if mmi == null or not mmi.visible or mmi.multimesh == null or mmi.multimesh.mesh == null: continue
		var nm := String(mmi.name)
		if not (nm.contains("river_cane") or nm.contains("switchgrass") or nm.contains("winterberry") or nm.contains("shrub_")): continue
		var gaabb := mmi.global_transform * mmi.get_aabb()
		if not gaabb.intersects(near_box): continue
		var maabb := mmi.multimesh.mesh.get_aabb()
		var base_r := maxf(maabb.size.x, maabb.size.z) * 0.5
		var mm := mmi.multimesh
		var count := mm.visible_instance_count if mm.visible_instance_count >= 0 else mm.instance_count
		var gxf := mmi.global_transform
		for i in count:
			var xf := gxf * mm.get_instance_transform(i)
			if xf.origin.distance_squared_to(origin) > 100.0: continue
			var sx := maxf(xf.basis.x.length(), xf.basis.z.length())
			var sy := xf.basis.y.length()
			var h := maabb.size.y * sy
			if h < 0.45: continue
			var y0 := xf.origin.y + maabb.position.y * sy
			out.append([xf.origin, maxf(0.55, base_r * sx), y0, y0 + h])
	return out

static func _foliage_cost(from: Vector3, aims: Array[Vector3], plants: Array) -> float:
	var cost := 0.0
	for pl: Array in plants:
		var c: Vector3 = pl[0]
		var r: float = pl[1]
		var y0: float = pl[2]
		var y1: float = pl[3]
		var dxz := Vector2(from.x - c.x, from.z - c.z).length()
		if dxz < r + 1.05 and from.y >= y0 - 0.35 and from.y <= y1 + 0.75:
			cost += 12.0 * (1.0 - dxz / (r + 1.1)) + 2.5
		for aim: Vector3 in aims:
			var seg := aim - from
			var l2 := seg.length_squared()
			if l2 < 0.01: continue
			var u := clampf((c - from).dot(seg) / l2, 0.0, 0.96)
			var q := from + seg * u
			if q.y < y0 - 0.2 or q.y > y1 + 0.35: continue
			var d := Vector2(q.x - c.x, q.z - c.z).length()
			if d < r + 0.55:
				cost += (6.5 if u < 0.55 else 4.0) * (1.0 - d / (r + 0.6))
	return cost

func _look_at_her():
	var dir: Vector3 = spot.dir
	var side := dir.cross(Vector3.UP).normalized()
	var big := maxf(0.0, _show_size() - .4)
	var plants := _bank_plants()
	if narrow:          # she stands in the middle and the card under her
		shot.aim(p.global_position - dir * (3.1 + big * 1.7) + side * .28 + Vector3.UP * 1.46, p.global_position + Vector3.UP * (1.04 - big * .14), 40.0)
		return
	var target := p.global_position + Vector3.UP * (1.20 - big * .12) + side * (.46 + big * .24)
	var aims: Array[Vector3] = [p.global_position + Vector3.UP * 1.25]
	var best_from := p.global_position - dir * (2.6 + big * 1.2) + side * .28 + Vector3.UP * 1.46
	var best_cost := INF
	for s_off in [.28, -.28, .95, -.95]:
		var cand := p.global_position - dir * (2.6 + big * 1.2) + side * float(s_off) + Vector3.UP * 1.46
		var c := _foliage_cost(cand, aims, plants)
		if c < best_cost:
			best_cost = c
			best_from = cand
			if c <= 0.0: break
	shot.aim(best_from, target, 40.0)

# --- away with it -------------------------------------------------------------------------------------------------------------------------------
func _leave_now():
	_go(OUT)
	card = {}
	say("")
	bubble = Vector3.INF
	hands.rest()
	hands.turn = 0.0
	hands.back = 0.0
	hands.nod = 0.0
	hands.tip_head = 0.0
	tackle.bob.visible = false
	tackle.line.visible = false
	tackle.shade.visible = false
	tackle.fish.visible = false
	end_view()
	free_her()

# She walks at once; the rod is put over her shoulder and gone.
func _putting_away():
	tackle.rod.scale = Vector3.ONE * maxf(.01, 1.0 - t / .22)
	if t > .22: tackle.rod.visible = false
	if t > .5: over = true

func end_view():
	if shot: shot.end()
	shot = null
	if is_instance_valid(p): p.remove_meta("own_view")

func free_her():
	if not is_instance_valid(p): return
	FACE.wear(p, "")
	p.hold_clip = ""
	p.parked = false
	p.speed = 0.0
	if is_instance_valid(_marker): _marker.queue_free()
	_marker = null
	if _mode != "walk" and p.mode == "walk": p.mode = _mode
	_mode = "walk"

# Somebody else needs her this very moment (a scene, a trip): everything is put down where it is.
func drop():
	card = {}
	bubble = Vector3.INF
	words = ""
	end_view()
	var still_mine: bool = is_instance_valid(p) and p.parked and p.hold_clip == "idle" and p.global_position.distance_to(_stood) < 1.0
	if still_mine: free_her()
	elif is_instance_valid(p):
		FACE.wear(p, "")
		if p.hold_clip == "idle": p.hold_clip = ""
		if is_instance_valid(_marker): _marker.queue_free()
		if p.mode == "walk" and not p.indoors: p.mode = _mode
	hands.release()
	tackle.away()
	over = true

func close():
	hands.release()
	tackle.away()
	if is_instance_valid(tackle): tackle.rod.scale = Vector3.ONE
