extends RefCounted
# Which pictures are quiet? People, traffic and physics move 30 times a second, the screen shows 60 or more pictures.
# So every second picture or so carries a whole step of the world on top of its own work and is slower than the others.
# Work that can wait a picture (tiles of the city, the small map, far labels) asks here and moves into the quiet ones.
#   now()    this picture carries no step of the world
#   share()  how much of its usual time background work takes in this picture: little next to a step, more without one.
#            Over a second it adds up to the usual amount; where (nearly) every picture carries a step (30 pictures a
#            second, or a fast desktop) nothing is moved
#   due(t)   true once a wait t (seconds left, counted down by the caller) is over and the picture is quiet; after LATE
#            seconds it no longer waits for one
const BUSY_SHARE := 0.4
const QUIET_MOST := 2.0
const LATE := 0.08
static var off: bool = "--quiet-off" in OS.get_cmdline_user_args()  # every picture alike, as before (to compare, and in checks)
static var _frame := -1
static var _steps := -1
static var _quiet := true
static var _run := 0      # pictures with a step in a row
static var _calm := 0.5   # how many of the last pictures were quiet

static func now() -> bool:
	if off: return true
	var f := Engine.get_process_frames()
	if f != _frame:
		_frame = f
		var s := Engine.get_physics_frames()
		_quiet = s == _steps
		_steps = s
		_run = 0 if _quiet else _run + 1
		_calm = lerpf(_calm, float(_quiet), 0.05)
	return _quiet

static func share() -> float:
	if off: return 1.0
	var quiet := now()
	if _calm < 0.2 or _run > 3: return 1.0
	var more := minf(QUIET_MOST, (1.0 - (1.0 - _calm) * BUSY_SHARE) / _calm)
	return more if quiet else (1.0 - _calm * more) / maxf(1.0 - _calm, 0.05)

static func due(left: float) -> bool:
	return left <= 0.0 and (now() or _run >= 3 or left < -LATE)
