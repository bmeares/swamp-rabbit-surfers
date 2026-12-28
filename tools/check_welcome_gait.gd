extends SceneTree
# The Main Street leg alone, on flat ground. Sprint in a zigzag and let the group catch up just
# short of the photo. The full Story check averages all four legs and sees only the nearer body.
# tools/run_check.sh --fps check_welcome_gait
const RULES = preload("res://content/greenville_welcome/rules.gd")
const LOCO = preload("res://player/locomotion.gd")
const DT := 1.0 / 30.0   # Basic

class Trail extends Node3D:
	var main = self
	var hud = self
	var voices = self
	var players := Node3D.new()
	var guide := Node3D.new()
	var actors = load("res://content/delegates.gd").new()
	func _ready():
		add_child(players)
		players.add_child(guide)
		actors.content = self
	func progress():
		var gw := RULES.new_progress()
		gw.at = RULES.PHOTO - 1
		return gw
	func rider(): return guide
	func me(): return guide
	func delegates(): return actors
	func ground(at: Vector2): return Vector3(at.x, 0, at.y)
	func _walk_y(at: Vector2): return ground(at)
	func speaking(_a): return false
	func show_group(_on, _close, _text): pass

func _initialize(): call_deferred("run")

func run():
	var trail := Trail.new()
	root.add_child(trail)
	var tour = load("res://content/greenville_welcome/tour.gd").new()
	tour.setup(trail)
	tour.phase = "lead"
	tour.leg_pts = RULES.leg(RULES.PHOTO)
	tour.leg_len = RULES.length(tour.leg_pts)
	var stop: float = tour.leg_len - 10.0
	var samples := 0
	var missed := 0
	var steps := 0.0
	var slip := 0.0
	var peak := 0.0
	var max_gap := 0.0
	for frame in ceili(tour.leg_len / RULES.GROUP_V / DT):
		var seconds := frame * DT
		var at := minf(4.0 + 8.0 * seconds, stop)
		var dir := RULES.dir_at(tour.leg_pts, at)
		var side := 1.3 * sin(2.2 * seconds) if at < stop else 0.0
		trail.guide.position = trail.ground(RULES.point_at(tour.leg_pts, at) + Vector2(-dir.y, dir.x) * side)
		var before: Array = tour.group.map(func(a): return a.position)
		tour._lead(DT)
		max_gap = maxf(max_gap, tour.gap)
		if at == stop and tour.gap <= RULES.TRAIL_M + .01: break
		if tour.s_group < 12.0: continue   # allow all three pairs to set off
		for i in tour.group.size():
			var a: Node3D = tour.group[i]
			var speed := a.position.distance_to(before[i]) / DT
			var sk: Skeleton3D = a.get_meta("gait_skeleton")
			for body in a.get_children():
				if not body.has_meta("anim"): continue
				var ap: AnimationPlayer = body.get_meta("anim")
				if not ap.current_animation in ["motion/walk", "motion/run"] or speed <= 0:
					missed += 1
					continue
				var gait := ap.current_animation.trim_prefix("motion/")
				var plant := ap.speed_scale * sk.global_basis.z.length() / LOCO.cadence(sk, gait, 1.0)
				var rate := 2.0 * ap.speed_scale / ap.current_animation_length
				slip += absf(plant - speed) / speed
				steps += rate
				peak = maxf(peak, rate)
				samples += 1
	var together: bool = tour.group.size() == RULES.GROUP and tour.group.all(
		func(a): return a.position.distance_to(trail.guide.position) <= RULES.CLOSE_M)
	var caught: bool = max_gap > RULES.CATCH_M and tour.gap <= RULES.TRAIL_M + .01 and together
	var ok := caught and samples > 0 and missed == 0 and steps / samples <= 3.8 and peak <= 4.5 and slip / samples < .12
	print("WELCOME_GAIT ", "PASS" if ok else "FAIL", " caught=", caught, " missed=", missed, " samples=", samples,
		" steps/s=%.3f peak=%.3f slip=%.4f" % [steps / maxi(1, samples), peak, slip / maxi(1, samples)])
	trail.actors.undirect()
	trail.actors.free()
	trail.free()
	quit(int(not ok))
