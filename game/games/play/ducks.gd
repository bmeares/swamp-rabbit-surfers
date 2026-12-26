extends "res://games/stage.gd"
## Duck Derby: ride a big duck down 300 m of the winding Reedy River and fly over Reedy River Falls!
const COURSE := preload("res://games/play/ducks_course.gd")

const DUCK_R := 0.72
const HOP_V := 8.5
const GRAV := 22.0
const PLUNGE_GRAV := 17.5
const LATERAL_SPEED := 6.8
const BOOST_SPEED := 2.05
const OFF_CAM_DROP := 16.2      # m behind the pack before bubble rescue begins

var course: COURSE
var ducks := {}                 # seat id -> duck state dictionary
var _gate_drop := 0.0           # 0 = closed, 1 = dropped below water
var _falls_t := -1.0            # real seconds since first duck hit the waterfall lip (-1 = not yet)
var _slow := 1.0                # internal sim speed multiplier for slow-mo waterfall plunge
var _finish_order: Array = []   # seat ids in exact crossing order
var _finish_times := {}         # seat id -> race time s
var _wheel_ang := 0.0
var _sim_t := 0.0               # animated world time (pauses/slows cleanly with slow-mo)
var _calm := false
var _mind := {}                 # CPU AI state per seat id

# Camera smoothing state
var _cam_s := -2.0
var _cam_u := 0.0
var _cam_yaw := 0.0
var _cam_dist := 14.5
var _cam_ready := false
var _cam_pos := Vector3.ZERO
var _cam_look := Vector3.ZERO

var _mist_t := 0.0
var _bubble_mat: StandardMaterial3D
var _pip_mesh: Mesh

func build():
	_calm = preload("res://player/feel_prefs.gd").reduce_motion()
	light(Color("8dc9ea"), Color("fff0cf"), Vector3(-48, -32, 0), 1.25, 0.72, Color("e6f2db"))
	course = COURSE.new()
	course.build_world(self)

	_bubble_mat = StandardMaterial3D.new()
	_bubble_mat.albedo_color = Color(0.76, 0.96, 1.0, 0.18)
	_bubble_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_bubble_mat.roughness = 0.05
	_bubble_mat.metallic = 0.14
	_bubble_mat.rim_enabled = true
	_bubble_mat.rim = 1.0
	_bubble_mat.rim_tint = 0.12
	_bubble_mat.emission_enabled = true
	_bubble_mat.emission = Color(0.55, 0.88, 1.0)
	_bubble_mat.emission_energy_multiplier = 0.16
	_bubble_mat.cull_mode = BaseMaterial3D.CULL_BACK
	_pip_mesh = KIT.box(Vector3(0.78, 0.09, 0.14), 0.035)

	# Place guests in neat rows just behind the drop gate at s = 0
	var spots := []
	for i in seats.size():
		var row: int = i / 4
		var col: int = i % 4
		var in_row := mini(4, seats.size() - row * 4)
		var u := lerpf(-4.2, 4.2, (float(col) + 0.5) / float(maxi(1, in_row))) if in_row > 1 else 0.0
		var s_pos := -2.4 - row * 2.4
		spots.append(course.to_world(s_pos, u, 0.45))
	guests(spots, course.to_world(12.0, 0.0, 0.45))

	for i in seats.size():
		var s = seats[i]
		var a = av[s.id]
		var row: int = i / 4
		var col: int = i % 4
		var in_row := mini(4, seats.size() - row * 4)
		var u := lerpf(-4.2, 4.2, (float(col) + 0.5) / float(maxi(1, in_row))) if in_row > 1 else 0.0
		var s_pos := -2.4 - row * 2.4

		a.frozen = true
		a.clip = "sit"
		a.anim.play("sit")
		a.anim.advance(0.0)
		a.ring.visible = false
		# Straddle the wings, with both hands on the sides of the duck's head.
		a.reach("hand_l", Vector3(.245, .74, -.49))
		a.reach("hand_r", Vector3(-.245, .74, -.49))
		a.reach("foot_l", Vector3(.53, .18, -.31))
		a.reach("foot_r", Vector3(-.53, .18, -.31))

		# Both transforms are driven together in frame(), after the physics ticks.
		a.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		var duck_root := Node3D.new()
		duck_root.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		duck_root.name = "Duck%d" % s.id
		add_child(duck_root)
		var model: Node3D = KIT.own(duck_root, "duck", Vector3.ZERO, 0.0, 1.0, s.color())
		if model == null:
			model = COURSE.make_fallback_duck(s.color())
			duck_root.add_child(model)
		var body_n: Node3D = model.find_child("body", true, false)
		var head_n: Node3D = model.find_child("head", true, false)
		var wl_n: Node3D = model.find_child("wing_l", true, false)
		var wr_n: Node3D = model.find_child("wing_r", true, false)

		# Waterline seat-color ring so every player is readable at a glance
		var w_ring := KIT.put(duck_root, KIT.ring(0.86, 0.08), Vector3(0.0, 0.06, 0.0), KIT.mat(s.color(), 0.55, 0.35))
		w_ring.scale.y = 0.25
		w_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

		# Clean glowing aqua paddle-energy bar trailing neatly behind the duck tail (1 draw call per duck!)
		var pip := KIT.put(duck_root, _pip_mesh, Vector3(0.0, 0.45, 1.32), KIT.mat(Color("7cf7e4"), 0.2, 1.25))
		pip.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

		# Bubble rescue sphere (hidden unless rescuing an off-camera duck)
		var bub := KIT.put(duck_root, KIT.ball(1.32), Vector3(0.0, 0.98, 0.0), _bubble_mat)
		bub.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		bub.visible = false

		ducks[s.id] = {
			"s": s_pos, "u": u, "h": 0.0,
			"vs": 0.0, "vu": 0.0, "vy": 0.0,
			"yaw": 0.0, "roll": 0.0, "pitch": 0.0,
			"energy": 1.0, "boost_t": 0.0, "hop_buf": 0.0,
			"spin_t": 0.0, "spin_dir": 1.0, "spin_ang": 0.0,
			"stun_t": 0.0, "off_cam_t": 0.0,
			"bubble": 0.0, "b_from": Vector2.ZERO, "b_to": Vector2.ZERO,
			"finished": false, "finish_t": 0.0, "plunge": false, "splashed": false,
			"plunge_pos": Vector3.ZERO, "plunge_vel": Vector3.ZERO,
			"flap": 0.0, "wing_phase": s.id * 1.7, "quack_t": 0.0, "squash": 0.0, "squash_v": 0.0, "wake_t": 0.0,
			"node": duck_root, "model": model,
			"body": body_n, "head": head_n, "wl": wl_n, "wr": wr_n,
			"ring": w_ring, "pip": pip, "bub": bub,
			"world_pos": course.to_world(s_pos, u, 0.0),
		}
		score[s.id] = 12 - i

	cam = preload("res://games/cam.gd").new()
	cam.hold = true
	cam.fov = 44.0
	add_child(cam)
	cam.current = true
	_sync_visuals(0.0)
	_update_camera(0.0, true)

func start():
	sound("splash", course.to_world(0.0, 0.0, 0.0), -2.0)
	sound("quack", course.to_world(0.0, 0.0, 0.0), -4.0)
	cheer_crowd(2.2)
	for s in seats:
		var d: Dictionary = ducks[s.id]
		d.vs = 2.6
		d.flap = 1.0
		d.quack_t = 0.35

func steer(s, _a, dt: float):
	if not ducks.has(s.id): return
	var d: Dictionary = ducks[s.id]
	if d.plunge or d.splashed or d.bubble > 0.0:
		return
	var eff_dt := dt * _slow
	# A = Hop (buffered for crisp same-frame feel!)
	if s.hit("a"):
		d.hop_buf = 0.14
	else:
		d.hop_buf = maxf(0.0, d.hop_buf - eff_dt)
	if d.hop_buf > 0.0 and d.h <= 0.06:
		d.hop_buf = 0.0
		d.vy = HOP_V
		d.h = 0.08
		d.flap = 1.4
		d.quack_t = 0.32
		d.squash_v = 5.5
		# Hopping out of a whirlpool breaks the spin immediately!
		if d.spin_t > 0.0:
			d.spin_t = 0.0
			d.vs = maxf(d.vs, 3.6)
		var wp: Vector3 = d.world_pos
		sound("hop", wp, -5.0, 1.05)
		sound("quack", wp, -8.0, rng.randf_range(0.92, 1.12))
		splash(wp, 10)
		s.rumble(0.22, 0.35, 0.11)
	if s.let("a") and d.vy > 4.2 and d.h < 1.2:
		d.vy = 4.2

	# X = Paddle hard (short burst from small store that refills by itself + eating bread!)
	var want_boost: bool = s.hit("x") or (s.held("x") and float(d.boost_t) > 0.0)
	if s.hit("x") and d.energy >= 0.16:
		d.boost_t = maxf(d.boost_t, 0.42)
		d.flap = 1.6
		d.quack_t = 0.25
		if d.spin_t > 0.0:
			d.spin_t = 0.0
		var wp: Vector3 = d.world_pos
		sound("splash", wp, -5.0, 1.15)
		sound("boost", wp, -8.0, 1.08)
		burst(wp + Vector3.UP * 0.2, Color("dff7f3"), 10, 4.5)
		s.rumble(0.3, 0.45, 0.14)
	elif want_boost and d.energy > 0.02:
		d.boost_t = maxf(d.boost_t, 0.08)

	# Stick: crisp left/right steering across river + subtle forward/back trim (NEVER icy!)
	var mx: float = s.move.x
	var my: float = s.move.y
	if d.spin_t > 0.0:
		mx *= 0.25
		my *= 0.25
	var want_vu := mx * LATERAL_SPEED
	var air_k := 0.68 if d.h > 0.1 else 1.0
	var accel := (44.0 if absf(want_vu) > absf(d.vu) else 54.0) * air_k
	if d.stun_t > 0.0:
		accel *= 0.45
	d.vu = move_toward(d.vu, want_vu, accel * eff_dt)

	# Forward/back trim stored directly via temporary speed bias in tick()
	d.trim = clampf(-my, -1.0, 1.0)

func tick(dt: float):
	# Gate drops cleanly at start
	if _gate_drop < 1.0:
		_gate_drop = minf(1.0, _gate_drop + dt * 2.8)

	# Slow-motion arc during Reedy River Falls plunge!
	if _falls_t >= 0.0:
		_falls_t += dt
		if _falls_t < 1.85:
			_slow = lerpf(_slow, 0.36, 1.0 - exp(-9.0 * dt))
		else:
			_slow = lerpf(_slow, 1.0, 1.0 - exp(-4.5 * dt))
	else:
		_slow = 1.0
	var edt := dt * _slow

	# Update crossing Canada geese
	for g in course.geese:
		g.phase += edt * g.speed
		var span: float = g.u1 - g.u0
		var cycle := fmod(g.phase, span * 2.0)
		var prev_u: float = g.u
		g.u = g.u0 + cycle if cycle < span else g.u1 - (cycle - span)
		g.dir = 1.0 if g.u >= prev_u else -1.0

	# Respawn eaten bread slices after a while (useful if trailing ducks pass later)
	for br in course.breads:
		if br.respawn > 0.0:
			br.respawn = maxf(0.0, br.respawn - edt)
			if br.respawn <= 0.0:
				br.taken_by.clear()

	# Find leader s for rubber-banding and bubble rescue cutoff
	var lead_s := -10.0
	for s in seats:
		var d: Dictionary = ducks[s.id]
		if not d.finished:
			lead_s = maxf(lead_s, d.s)
	if _falls_t >= 0.0:
		lead_s = COURSE.FALLS_S

	# Step each duck
	for s in seats:
		var d: Dictionary = ducks[s.id]
		_step_duck(s, d, edt, lead_s)

	# Duck-to-duck bumping (sideways push + rubber duck squeak!)
	for i in seats.size():
		var si = seats[i]
		var di: Dictionary = ducks[si.id]
		if di.plunge or di.splashed or di.bubble > 0.0: continue
		for j in range(i + 1, seats.size()):
			var sj = seats[j]
			var dj: Dictionary = ducks[sj.id]
			if dj.plunge or dj.splashed or dj.bubble > 0.0: continue
			if absf(di.h - dj.h) > 1.0: continue
			var ds: float = dj.s - di.s
			var du: float = dj.u - di.u
			var dist := Vector2(ds, du).length()
			var min_d := DUCK_R * 1.95
			if dist < min_d and dist > 0.001:
				var nx := ds / dist
				var ny := du / dist
				var push := (min_d - dist) * 0.52
				di.s -= nx * push
				di.u -= ny * push
				dj.s += nx * push
				dj.u += ny * push
				# Stronger lateral shove when one duck steers or paddles into the other
				var rel_u: float = di.vu - dj.vu
				var bump_u := clampf(absf(rel_u) * 0.55 + 2.6, 2.4, 6.4)
				var boost_i := 1.35 if di.boost_t > 0.0 else 1.0
				var boost_j := 1.35 if dj.boost_t > 0.0 else 1.0
				di.vu -= ny * bump_u * boost_j
				dj.vu += ny * bump_u * boost_i
				di.vs -= nx * 1.1
				dj.vs += nx * 1.1
				if absf(ny) > 0.35:
					var mid: Vector3 = (di.world_pos + dj.world_pos) * 0.5
					sound("squeak", mid, -6.0, rng.randf_range(0.9, 1.18))
					puff(mid + Vector3.UP * 0.5, 4)
					si.rumble(0.2, 0.35, 0.09)
					sj.rumble(0.2, 0.35, 0.09)

	# Update live race scores (12 for 1st, 11 for 2nd, ...; ties impossible!)
	_update_scores()

	# Check finale completion
	if _falls_t >= 0.0:
		var all_done := true
		for s in seats:
			if not ducks[s.id].splashed:
				all_done = false
				break
		if (all_done and _falls_t > 2.9) or _falls_t > 4.6:
			_slow = 1.0
			_update_scores()
			finish()

func _step_duck(s, d: Dictionary, dt: float, lead_s: float):
	# ---- 1. Waterfall Plunge & Pool state
	if d.splashed:
		d.plunge_vel.x *= maxf(0.0, 1.0 - 2.6 * dt)
		d.plunge_vel.z *= maxf(0.0, 1.0 - 2.6 * dt)
		d.plunge_pos.x += d.plunge_vel.x * dt
		d.plunge_pos.z += d.plunge_vel.z * dt
		d.world_pos = d.plunge_pos
		d.flap = maxf(0.0, d.flap - dt * 1.6)
		return

	if d.plunge:
		d.plunge_vel.y -= PLUNGE_GRAV * dt
		d.plunge_pos += d.plunge_vel * dt
		d.world_pos = d.plunge_pos
		d.flap = 1.5
		var pool_y: float = course.sample(COURSE.POOL_S + 8.0).y
		if d.plunge_pos.y <= pool_y:
			d.plunge_pos.y = pool_y
			d.plunge_vel.y = 0.0
			d.world_pos = d.plunge_pos
			d.plunge = false
			d.splashed = true
			d.squash_v = -8.0
			var wp: Vector3 = d.plunge_pos
			splash(wp, 34)
			burst(wp + Vector3.UP * 0.6, Color("e6f9f6"), 24, 9.5)
			sound("splash", wp, 2.0, rng.randf_range(0.82, 0.96))
			shake(0.32 if _finish_order.size() > 0 and _finish_order[0] == s.id else 0.16)
			s.rumble(0.5, 0.85, 0.25)
			if _finish_order.size() > 0 and _finish_order[0] == s.id:
				confetti(wp + Vector3.UP * 2.2, 75, 5.5)
				pop(s.name + "!", wp + Vector3.UP * 3.2, KIT.GOLD, 84)
				sound("win", null, -2.0)
				av[s.id].cheer(true)
			else:
				confetti(wp + Vector3.UP * 1.6, 22, 3.0)
				av[s.id].cheer(false)
		return

	# ---- 2. Bubble rescue (for any duck that fell out of the camera picture!)
	if d.bubble > 0.0:
		d.bubble = minf(1.0, d.bubble + dt / 1.15)
		var k: float = float(d.bubble) * float(d.bubble) * (3.0 - 2.0 * float(d.bubble))
		# Aim just behind the current pack (always costs places, never skips ahead!)
		var target_s := clampf(lead_s - 6.8, (d.b_from as Vector2).x + 2.0, COURSE.FALLS_S - 14.0)
		var q_t: Dictionary = course.sample(target_s)
		var safe_u := 0.0
		if q_t.isl.x < q_t.isl.y:
			safe_u = 7.2
		d.b_to = Vector2(target_s, safe_u)
		d.s = lerpf(d.b_from.x, d.b_to.x, k)
		d.u = lerpf(d.b_from.y, d.b_to.y, k)
		d.h = 1.6 + sin(d.bubble * PI) * 2.4
		d.world_pos = course.to_world(d.s, d.u, d.h)
		if d.bubble >= 1.0:
			d.bubble = 0.0
			d.h = 1.2
			d.vy = -2.0
			d.vs = course.current_speed(d.s, d.u)
			d.vu = 0.0
			d.spin_t = 0.0
			d.off_cam_t = 0.0
			sound("pop", d.world_pos, -3.0)
			burst(d.world_pos + Vector3.UP * 0.8, Color("d8f4ff"), 14, 5.0)
		return

	# ---- 3. Normal river racing physics
	d.stun_t = maxf(0.0, d.stun_t - dt)
	d.quack_t = maxf(0.0, d.quack_t - dt)
	d.flap = maxf(0.0, d.flap - dt * 2.2)

	# Paddle energy & boost
	var boosting := false
	if d.boost_t > 0.0 and d.energy > 0.0:
		boosting = true
		d.boost_t = maxf(0.0, d.boost_t - dt)
		d.energy = maxf(0.0, d.energy - dt * 0.62)
		d.flap = maxf(d.flap, 1.35)
	else:
		d.boost_t = 0.0
		d.energy = minf(1.0, d.energy + dt * 0.16)

	# Current + rubber band + forward/back stick trim + paddle burst
	var curr: float = course.current_speed(d.s, d.u)
	var gap := maxf(0.0, lead_s - d.s)
	var rubber := clampf(gap * 0.095, 0.0, 1.15)
	if gap < 0.2 and seats.size() > 1:
		# Subtle leader drag only if way ahead of 2nd place
		var second_s := -10.0
		for q in seats:
			if q != s:
				second_s = maxf(second_s, ducks[q.id].s)
		if d.s - second_s > 6.0:
			rubber -= clampf((d.s - second_s - 6.0) * 0.035, 0.0, 0.30)
	if _falls_t >= 0.0:
		# Once the leader goes over the falls, pull the whole pack briskly over the crest!
		rubber += 3.8

	var trim: float = d.get("trim", 0.0)
	var trim_v := trim * (0.55 if trim > 0.0 else 0.50)
	var target_vs := curr + rubber + trim_v + (BOOST_SPEED if boosting else 0.0)
	if d.stun_t > 0.0:
		target_vs *= 0.55

	# Lily pad gentle drag (when floating, not hopping!)
	if d.h <= 0.12:
		for pd in course.pads:
			if Vector2(d.s - pd.s, d.u - pd.u).length() < pd.r + 0.45:
				target_vs *= 0.62
				break

	# Mill wheel splash wash near right bank at s = 148
	if absf(d.s - course.mill_s) < 6.5 and d.u > 2.2:
		d.vu -= 7.5 * dt
		target_vs += 0.7

	var vs_rate := 10.5 if target_vs > d.vs else 7.5
	d.vs = move_toward(d.vs, target_vs, vs_rate * dt)

	# Whirlpool spin & gentle pull
	for wp in course.whirlpools:
		var dv := Vector2(d.s - wp.s, d.u - wp.u)
		var dist := dv.length()
		if dist < wp.r and d.h < 0.55:
			if d.spin_t <= 0.0:
				d.spin_t = 0.85
				d.spin_dir = wp.dir
				sound("squeak", d.world_pos, -4.0, 1.2)
				splash(d.world_pos, 10)
				s.rumble(0.25, 0.4, 0.15)
			var tang_v: Vector2 = Vector2(-dv.y, dv.x).normalized() * float(wp.dir)
			d.vu += (tang_v.y * 5.0 - dv.y * 1.8) * dt
			d.vs = maxf(1.8, d.vs - 2.4 * dt)
	if d.spin_t > 0.0:
		d.spin_t = maxf(0.0, d.spin_t - dt)
		d.spin_ang += d.spin_dir * dt * 11.5
	else:
		d.spin_ang = move_toward(wrapf(d.spin_ang, -PI, PI), 0.0, dt * 10.0)

	# Integrate (s, u) using real curved-river metric: inside of a bend has shorter arc length!
	var q_now: Dictionary = course.sample(d.s)
	var metric := clampf(1.0 + d.u * q_now.kappa, 0.62, 1.45)
	d.s += (d.vs / metric) * dt
	d.u += d.vu * dt

	# Vertical hop / gravity / ramp launch
	var ramp_h := _ramp_height(d.s, d.u)
	if ramp_h > 0.0 and d.h <= ramp_h + 0.25:
		d.h = maxf(d.h, ramp_h)
		# Near the lip of the ramp -> big joyful launch!
		for rm in course.ramps:
			if absf(d.u - rm.u) < rm.w * 0.55 and d.s > rm.s + rm.len * 0.2 and d.s < rm.s + rm.len * 0.62 and d.vy < 6.5:
				d.vy = 9.4 + (1.2 if boosting else 0.0)
				d.vs = maxf(d.vs, curr + 2.6)
				d.flap = 1.6
				sound("hop", d.world_pos, -3.0, 1.18)
				splash(d.world_pos, 12)
				s.rumble(0.25, 0.45, 0.12)
	if d.h > ramp_h or d.vy > 0.0:
		d.vy -= GRAV * dt
		d.h += d.vy * dt
		if d.h <= ramp_h:
			d.h = ramp_h
			if d.vy < -3.0:
				d.squash_v = clampf(d.vy * 0.55, -7.0, -2.0)
				if ramp_h <= 0.01:
					splash(course.to_world(d.s, d.u, 0.0), 12)
					sound("splash", course.to_world(d.s, d.u, 0.0), -8.0, rng.randf_range(0.95, 1.15))
			d.vy = 0.0

	# Bank & Fork Island soft cushioned bounds
	var q_after: Dictionary = course.sample(d.s)
	var lim_u: float = q_after.hw - 0.95
	if d.u < -lim_u:
		d.u = -lim_u
		d.vu = maxf(d.vu, 2.2)
	elif d.u > lim_u:
		d.u = lim_u
		d.vu = minf(d.vu, -2.2)
	var isl: Vector2 = q_after.isl
	if isl.x < isl.y:
		var pad_lo: float = isl.x - 0.85
		var pad_hi: float = isl.y + 0.85
		if d.u > pad_lo and d.u < pad_hi:
			var mid_isl := (pad_lo + pad_hi) * 0.5
			if d.u < mid_isl:
				d.u = pad_lo
				d.vu = minf(d.vu, -2.4)
			else:
				d.u = pad_hi
				d.vu = maxf(d.vu, 2.4)

	d.world_pos = course.to_world(d.s, d.u, d.h)

	# Obstacles: rocks, logs, crossing geese
	for r in course.rocks:
		var dv := Vector2(d.s - r.s, d.u - r.u)
		var dist := dv.length()
		var min_d: float = r.r + DUCK_R * 0.85
		if dist < min_d and d.h < r.r * 0.85:
			var n := dv.normalized() if dist > 0.01 else Vector2(-1.0, 0.0)
			d.s = r.s + n.x * (min_d + 0.05)
			d.u = r.u + n.y * (min_d + 0.05)
			d.vu += n.y * 5.2
			d.vs = maxf(1.2, d.vs * 0.48)
			d.stun_t = 0.32
			d.quack_t = 0.35
			sound("bonk", d.world_pos, -5.0)
			sound("squeak", d.world_pos, -6.0, 1.15)
			burst(d.world_pos + Vector3.UP * 0.4, KIT.PAPER, 8, 4.5)
			s.rumble(0.3, 0.55, 0.14)

	for l in course.logs:
		if absf(d.u - l.u) < l.half_len + 0.5 and absf(d.s - l.s) < l.r + 0.65:
			if d.h < 0.52:
				d.s = l.s - (l.r + 0.68) if d.s < l.s else l.s + (l.r + 0.68)
				d.vs = maxf(1.0, d.vs * 0.38)
				d.vy = maxf(d.vy, 3.2)
				d.h = maxf(d.h, 0.08)
				d.stun_t = 0.35
				d.quack_t = 0.35
				sound("thud", d.world_pos, -4.0)
				sound("quack", d.world_pos, -6.0, 1.15)
				splash(d.world_pos, 10)
				s.rumble(0.25, 0.5, 0.14)

	for g in course.geese:
		if Vector2(d.s - g.s, d.u - g.u).length() < 1.15 and d.h < 0.72:
			var push_u := 1.0 if d.u >= g.u else -1.0
			d.vu += push_u * 6.2
			d.vs = maxf(1.5, d.vs * 0.55)
			d.stun_t = 0.32
			d.quack_t = 0.4
			sound("quack", d.world_pos, -2.0, 0.78)
			burst(d.world_pos + Vector3.UP * 0.6, Color("f4efe4"), 10, 5.0)
			s.rumble(0.25, 0.5, 0.12)

	# Pickups: floating bread slices & golden derby hoops
	for br in course.breads:
		if br.respawn <= 0.0 and Vector2(d.s - br.s, d.u - br.u).length() < 1.35 and d.h < 1.35:
			br.respawn = 5.5
			d.energy = minf(1.0, d.energy + 0.48)
			d.vs += 0.9
			d.quack_t = 0.3
			sound("pick", d.world_pos, -4.0, 1.12)
			sound("quack", d.world_pos, -9.0, 1.15)
			burst(d.world_pos + Vector3.UP * 0.5, KIT.GOLD, 12, 5.0)
			s.rumble(0.15, 0.25, 0.08)

	for hp in course.hoops:
		if not hp.hit_by.has(s.id) and absf(d.s - hp.s) < 1.25 and absf(d.u - hp.u) < hp.r + 0.45 and absf(d.h + 0.75 - hp.h) < hp.r + 0.35:
			hp.hit_by[s.id] = true
			d.energy = 1.0
			d.boost_t = maxf(d.boost_t, 0.72)
			d.vs = maxf(d.vs + 2.0, 5.8)
			d.flap = 1.8
			sound("power", d.world_pos, -3.0)
			burst(d.world_pos + Vector3.UP * 0.8, KIT.GOLD, 18, 6.5)
			pop("BOOST!", d.world_pos + Vector3.UP * 2.2, KIT.GOLD, 64)
			cheer_crowd(1.8)
			s.rumble(0.3, 0.6, 0.15)

	# Out-of-camera bubble rescue check (if lagging behind the camera cutoff for > 1.0 s)
	if _falls_t < 0.0 and lead_s - d.s > OFF_CAM_DROP:
		d.off_cam_t += dt
		if d.off_cam_t >= 1.0:
			d.bubble = 0.01
			d.b_from = Vector2(d.s, d.u)
			d.b_to = Vector2(lead_s - 6.8, 0.0)
			d.off_cam_t = 0.0
			sound("pop", d.world_pos, -5.0, 0.82)
	else:
		d.off_cam_t = maxf(0.0, d.off_cam_t - dt * 2.0)

	# ---- 4. Crossing Reedy River Falls lip (s >= 300 m)!
	if d.s >= COURSE.FALLS_S and not d.finished:
		d.finished = true
		d.finish_t = time + float(s.id) * 0.0001
		_finish_order.append(s.id)
		_finish_times[s.id] = time
		d.plunge = true
		d.plunge_pos = course.to_world(COURSE.FALLS_S, d.u, d.h + 0.25)
		# A slow or descending duck must still clear the last shelf and the foam.
		# Aim at the pool using this duck's flight time, preserving steering and speed.
		var lift := clampf(3.8 + d.vy * .35, 2.8, 6.4)
		var drop: float = d.plunge_pos.y - course.sample(COURSE.POOL_S).y
		var flight := (lift + sqrt(lift * lift + 2.0 * PLUNGE_GRAV * drop)) / PLUNGE_GRAV
		# Finishers in the same lane spread out in the pool.
		var landing_s := COURSE.POOL_S + 3. + clampf((d.vs - 3.) * .5, 0., 2.)
		var landing_u := clampf(d.u + d.vu * .32, -8.0, 8.0)
		if _finish_order.size() == 1:
			landing_s += 1.25
		d.plunge_vel = (course.to_world(landing_s, landing_u) - d.plunge_pos) / flight
		d.plunge_vel.y = lift
		sound("quack", d.plunge_pos, -2.0, 1.18)
		sound("whoosh", d.plunge_pos, -3.0)
		if _falls_t < 0.0:
			_falls_t = 0.0
			banner("OVER THE FALLS!", KIT.GOLD, 1.35)
			cheer_crowd(5.0)

func _ramp_height(s_pos: float, u_pos: float) -> float:
	for rm in course.ramps:
		if absf(u_pos - rm.u) < rm.w * 0.55:
			var t: float = (s_pos - (rm.s - rm.len * 0.5)) / rm.len
			if t >= 0.0 and t <= 1.0:
				return t * 0.92
	return 0.0

func _update_scores():
	var order := seats.duplicate()
	order.sort_custom(func(a, b):
		var da: Dictionary = ducks[a.id]
		var db: Dictionary = ducks[b.id]
		if da.finished != db.finished:
			return da.finished
		if da.finished:
			return da.finish_t < db.finish_t
		if absf(da.s - db.s) > 0.0001:
			return da.s > db.s
		return a.id < b.id
	)
	for i in order.size():
		score[order[i].id] = 12 - i

func result_text(s) -> String:
	if _finish_times.has(s.id):
		return "%.1f s" % _finish_times[s.id]
	var d: Dictionary = ducks.get(s.id, {})
	return "%d ft" % clampi(int(d.get("s", 0.0) * 3.28), 0, int(COURSE.FALLS_S * 3.28))

# ==============================================================================
# VISUALS & SHARED CAMERA (runs every frame, also before start and after end)
# ==============================================================================
func frame(dt: float):
	if course == null: return
	# Visual time also runs on clients, where the host is the only one ticking physics.
	var vdt := minf(dt, 0.05) * _slow
	_sim_t += vdt
	course.water_mat.set_shader_parameter("river_time", _sim_t)
	course.foam_mat.set_shader_parameter("river_time", _sim_t)
	# Start gate drops down into the water
	if course.gate_node:
		var q0: Dictionary = course.sample(0.0)
		course.gate_node.position.y = q0.y + lerpf(0.42, -1.6, _gate_drop * _gate_drop)
		course.gate_node.visible = _gate_drop < 0.99
	# Mill waterwheel spins continuously & kicks up white water!
	if course.wheel_node:
		_wheel_ang += vdt * 1.45
		course.wheel_node.rotation.x = _wheel_ang
	# Ambient local mist at the base of Reedy River Falls + mill wheel spray
	_mist_t -= dt
	if _mist_t <= 0.0 and fx:
		_mist_t = 0.14
		if _cam_s > 115.0 and _cam_s < 175.0:
			fx.puff(course.wheel_pos + Vector3(randf_range(-0.6, 0.6), 0.15, randf_range(-0.6, 0.6)), 2, Color("e6f8f5"), 0.42)
		if _cam_s > 245.0 or _falls_t >= 0.0:
			var q_base: Dictionary = course.sample(COURSE.POOL_S + 0.6)
			var mp: Vector3 = (q_base.pos as Vector3) + (q_base.right as Vector3) * randf_range(-7.5, 7.5) + Vector3.UP * 0.35
			fx.puff(mp, 3, Color("eefaf7"), 0.85)
	# Whirlpools spin
	for wp in course.whirlpools:
		if wp.node:
			wp.node.rotation.y += vdt * 2.8 * wp.dir
	# Bread slices bob & gently rotate
	for br in course.breads:
		if br.node:
			br.node.visible = br.respawn <= 0.0
			if br.node.visible:
				var p: Vector3 = course.to_world(br.s, br.u, 0.22 + course.wave_height(br.s, br.u, _sim_t) + sin(_sim_t * 3.5 + float(br.s)) * 0.05)
				br.node.position = p
				br.node.rotation.y = _sim_t * 1.3 + br.s
				br.node.rotation.z = sin(_sim_t * 2.8 + br.u) * 0.16
	# Hoops gently bob & shimmer
	for hp in course.hoops:
		if hp.node:
			var q: Dictionary = course.sample(hp.s)
			hp.node.position = course.to_world(hp.s, hp.u, hp.h + sin(_sim_t * 2.6 + hp.s) * 0.14)
			hp.node.rotation.y = q.yaw + sin(_sim_t * 1.6 + hp.s) * 0.12
	# Crossing geese swim & flap
	for g in course.geese:
		if g.node:
			var q: Dictionary = course.sample(g.s)
			g.node.position = course.to_world(g.s, g.u, 0.06 + course.wave_height(g.s, g.u, _sim_t))
			var face_yaw: float = q.yaw + (-PI * 0.5 if g.dir > 0.0 else PI * 0.5)
			g.node.rotation.y = lerp_angle(g.node.rotation.y, face_yaw, 1.0 - exp(-10.0 * dt))
			var fl := sin(_sim_t * 9.0 + g.s) * 0.35
			if g.wl: g.wl.rotation.z = fl
			if g.wr: g.wr.rotation.z = -fl

	_sync_visuals(vdt)
	_update_camera(dt, false)

func _sync_visuals(dt: float):
	for s in seats:
		if not ducks.has(s.id) or not av.has(s.id): continue
		var d: Dictionary = ducks[s.id]
		var a = av[s.id]
		var q: Dictionary = course.sample(clampf(d.s, COURSE.S_MIN, COURSE.S_MAX))

		# Squash & stretch spring
		d.squash_v += (-d.squash * 220.0 - d.squash_v * 15.0) * dt
		d.squash = clampf(d.squash + d.squash_v * dt, -0.26, 0.28)

		var pos: Vector3
		var yaw: float
		var pitch: float
		var roll: float

		if d.plunge or d.splashed:
			pos = d.plunge_pos
			if d.splashed:
				var pool := course.sample(COURSE.POOL_S)
				var offset: Vector3 = pos - pool.pos
				pos.y += course.wave_height(COURSE.POOL_S + offset.dot(pool.tang), offset.dot(pool.right), _sim_t)
			var vel: Vector3 = d.plunge_vel
			yaw = atan2(-vel.x, -vel.z) if Vector2(vel.x, vel.z).length() > 0.3 else q.yaw
			pitch = clampf(vel.y * 0.075, -0.55, 0.45) if d.plunge else sin(_sim_t * 3.2 + s.id) * 0.07
			roll = sin(_sim_t * 5.0 + s.id) * 0.12 if d.plunge else cos(_sim_t * 2.5 + s.id) * 0.06
		else:
			var wave: float = course.wave_height(d.s, d.u, _sim_t) * (1.0 - smoothstep(0., .35, d.h))
			pos = course.to_world(d.s, d.u, float(d.h) + wave)
			d.world_pos = pos
			var want_yaw: float = float(q.yaw) + atan2(-float(d.vu), maxf(2.4, float(d.vs))) * 0.65
			d.yaw = lerp_angle(d.yaw, want_yaw, 1.0 - exp(-14.0 * maxf(dt, 0.016)))
			yaw = float(d.yaw) + float(d.spin_ang)
			var want_roll := clampf(-float(d.vu) * 0.055 - float(q.kappa) * float(d.vs) * 0.12, -0.34, 0.34)
			d.roll = lerpf(d.roll, want_roll, 1.0 - exp(-12.0 * maxf(dt, 0.016)))
			roll = float(d.roll) + sin(_sim_t * 3.8 + s.id * 1.9) * (0.045 + float(q.rapids) * 0.05)
			var want_pitch: float = clampf(float(d.vy) * 0.055, -0.32, 0.36) if float(d.h) > 0.08 else cos(_sim_t * 4.6 + float(d.s) * 0.5) * (0.04 + float(q.rapids) * 0.055)
			if d.boost_t > 0.0:
				want_pitch += 0.08
			d.pitch = lerpf(d.pitch, want_pitch, 1.0 - exp(-12.0 * maxf(dt, 0.016)))
			pitch = d.pitch

		var duck_n: Node3D = d.node
		duck_n.position = pos
		duck_n.rotation = Vector3(pitch, yaw, roll)
		var sc_y: float = 1.0 + d.squash
		var sc_xz: float = 1.0 - d.squash * 0.4
		d.model.scale = Vector3(sc_xz, sc_y, sc_xz)

		# Animate duck wings & head!
		var flap_amp: float = 0.14 + minf(1.0, d.flap) * 0.72
		var flap_spd: float = 6.0 + minf(1.0, d.flap) * 14.0
		d.wing_phase += dt * flap_spd
		var wing_a := sin(d.wing_phase) * flap_amp + (0.25 if d.h > 0.25 or d.plunge else 0.0)
		if d.wl: d.wl.rotation.z = wing_a
		if d.wr: d.wr.rotation.z = -wing_a
		if d.head:
			var q_bob := sin(d.quack_t * 28.0) * 0.22 * minf(1.0, d.quack_t * 4.0)
			d.head.rotation.x = q_bob + sin(_sim_t * 4.5 + s.id) * 0.05

		# Waterline ring & energy pips & rescue bubble
		d.ring.visible = (d.h < .12 or d.splashed) and not d.plunge and d.bubble <= 0.0
		if d.ring.visible:
			var slope := 0.0 if d.splashed else course._elev_at(d.s + .5) - course._elev_at(d.s - .5)
			d.ring.global_rotation = Vector3(slope, q.yaw, 0.)
			d.ring.global_position = pos + Vector3.UP * .09
		# Two small wakes from the wing tips. Use local pooled spray, so a
		# paddling guest doesn't send a stream of particle cues over the network.
		if fx and d.ring.visible and not d.finished and d.vs > 1. and not _calm:
			d.wake_t -= dt
			if d.wake_t <= 0.0:
				var paddling: bool = d.boost_t > 0.
				d.wake_t = .065 if paddling else .14
				for side in [-1., 1.]:
					var tip := Vector3(side * .66, .09, .63)
					fx.trail(pos + Basis(Vector3.UP, yaw) * tip, Color("dff7f3"), .24 if paddling else .145)
		d.bub.visible = d.bubble > 0.0
		if d.bub.visible:
			var pulse := 1.0 + sin(_sim_t * 8.0) * 0.04
			d.bub.scale = Vector3.ONE * pulse
		var pip: MeshInstance3D = d.pip
		pip.visible = not d.finished and d.bubble <= 0.0 and float(d.energy) > 0.06
		if pip.visible:
			pip.scale = Vector3(clampf(float(d.energy), 0.08, 1.0), 1.35 if float(d.boost_t) > 0.0 else 1.0, 1.0)

		# Seat the rider squarely on the duck's saddle, leaning into bends & bouncing with the waves!
		var basis := Basis.from_euler(Vector3(pitch, yaw, roll))
		# The seated rig's hips are .71 m up. Keep the seat in contact as the
		# duck squashes without scaling the rider or their legs.
		a.position = pos + basis * Vector3(0.0, .725 * sc_y - .60, .16 * sc_xz)
		a.body.rotation = Vector3(pitch * 0.85, yaw, roll * 1.25)
		a.facing = yaw

func _update_camera(dt: float, snap: bool):
	if cam == null: return
	# Cut to the far bank. Flying through the pack to get there sends the
	# winner off screen. Ease back and down with the dive, or hold a wide shot.
	if _falls_t >= 0.0:
		var dive := smoothstep(.85, 2.8, _falls_t)
		var pullback := 1.0 if _calm else dive
		_cam_pos = course.to_world(COURSE.POOL_S + lerpf(15., 25., pullback), 4.8, 8.6)
		var crest := course.to_world(COURSE.FALLS_S, 0., -1.1)
		var pool := course.to_world(COURSE.POOL_S + 2., 0., 3.6)
		_cam_look = crest.lerp(pool, .64 if _calm else dive)
		cam.global_position = _cam_pos
		cam.look_at(_cam_look, Vector3.UP)
		return

	# Normal river camera: behind and above the group, following the leader closely while keeping the pack in view!
	var lead_s := -10.0
	for s in seats:
		lead_s = maxf(lead_s, ducks[s.id].s)
	var sum_s := 0.0
	var sum_u := 0.0
	var cnt := 0
	var min_s := lead_s
	var lo_u := 1e9
	var hi_u := -1e9
	for s in seats:
		var d: Dictionary = ducks[s.id]
		if d.bubble > 0.0: continue
		if lead_s - d.s <= OFF_CAM_DROP + 1.0:
			sum_s += d.s
			sum_u += d.u
			min_s = minf(min_s, d.s)
			lo_u = minf(lo_u, d.u)
			hi_u = maxf(hi_u, d.u)
			cnt += 1
	if cnt == 0:
		sum_s = lead_s; sum_u = 0.0; cnt = 1; lo_u = -2.0; hi_u = 2.0
	var pack_s := lerpf(sum_s / float(cnt), lead_s, 0.45)
	var pack_u := sum_u / float(cnt)
	var spread_s := clampf(lead_s - min_s, 0.0, 12.0)
	var spread_u := clampf(hi_u - lo_u, 0.0, 22.0)
	var want_dist := clampf(11.8 + spread_s * 0.34 + spread_u * 0.22, 12.2, 17.5)
	# Leave room for both arms of the fork and the last row of a large pack.
	want_dist += maxf(spread_u - 9., 0.) * .7 + maxf(spread_s - 5., 0.) * .55
	var q_pack: Dictionary = course.sample(pack_s)
	var q_ahead: Dictionary = course.sample(minf(COURSE.FALLS_S + 4.0, pack_s + 5.8))

	if snap or not _cam_ready:
		_cam_ready = true
		_cam_s = pack_s
		_cam_u = pack_u
		_cam_yaw = q_pack.yaw
		_cam_dist = want_dist
	else:
		var rate := 3.6 if _calm else 5.5
		_cam_s = lerpf(_cam_s, pack_s, 1.0 - exp(-rate * dt))
		_cam_u = lerpf(_cam_u, pack_u, 1.0 - exp(-3.5 * dt))
		_cam_yaw = lerp_angle(_cam_yaw, q_pack.yaw, 1.0 - exp(-3.0 * dt))
		_cam_dist = lerpf(_cam_dist, want_dist, 1.0 - exp(-3.2 * dt))

	var q_cam: Dictionary = course.sample(_cam_s)
	var back := Vector3(sin(_cam_yaw), 0.0, cos(_cam_yaw))
	var right := Vector3(cos(_cam_yaw), 0.0, -sin(_cam_yaw))
	var height := lerpf(6.8, 9.2, clampf((_cam_dist - 12.2) / 5.3, 0.0, 1.0))
	# Follow the ducks under the arch, keeping the deck above the sight line.
	var crossing := _cam_s - course.bridge_s
	var under_bridge := smoothstep(-12., 2., crossing) * (1. - smoothstep(_cam_dist + 2., _cam_dist + 13., crossing))
	height = lerpf(height, 4.15, under_bridge)
	# Slight dip-look lift near Liberty Bridge so the iconic bridge spans proudly in the upper frame!
	var bridge_lift := 0.0
	if _cam_s > 235.0 and _cam_s < 276.0:
		bridge_lift = 1.6 * sin(clampf((_cam_s - 235.0) / 41.0, 0.0, 1.0) * PI)
	var desired_pos: Vector3 = (q_cam.pos as Vector3) + right * (_cam_u * 0.45) + back * _cam_dist + Vector3.UP * (height - bridge_lift * 0.35)
	var desired_look: Vector3 = (q_ahead.pos as Vector3) + (q_ahead.right as Vector3) * (_cam_u * 0.35) + Vector3.UP * (1.1 + bridge_lift)

	if snap:
		_cam_pos = desired_pos
		_cam_look = desired_look
	else:
		var pk := 1.0 - exp(-(5.2 if _calm else 8.0) * dt)
		_cam_pos = _cam_pos.lerp(desired_pos, pk)
		_cam_look = _cam_look.lerp(desired_look, pk)
	cam.global_position = _cam_pos
	cam.look_at(_cam_look, Vector3.UP)

# ==============================================================================
# CPU AI (3 skill levels, human-like reactions, takes ramps/bread/shortcut!)
# ==============================================================================
func think(s, _a, dt: float):
	if not ducks.has(s.id): return
	var d: Dictionary = ducks[s.id]
	if d.plunge or d.splashed or d.bubble > 0.0:
		s.put(Vector2.ZERO)
		return
	var m: Dictionary = _mind.get_or_add(s.id, {"t": 0.0, "want_u": d.u, "short": rng.randf() < [0.22, 0.52, 0.85][s.level], "err": 0.0})
	m.t -= dt
	var q_ahead: Dictionary = course.sample(d.s + 8.0)
	var btn := []

	if m.t <= 0.0:
		m.t = [0.34, 0.20, 0.11][s.level] * rng.randf_range(0.8, 1.25)
		m.err = rng.randfn(0.0, [1.15, 0.55, 0.22][s.level])
		var target_u: float = q_ahead.fast_u
		# Decide fork arm before the island!
		if d.s > COURSE.FORK_S0 - 16.0 and d.s < COURSE.FORK_S1 - 4.0:
			target_u = -7.2 if m.short else 7.8
		# Seek nearby bread slices or jump ramps ahead
		var best_u := target_u
		var best_val := 0.0
		for rm in course.ramps:
			var ds: float = rm.s - d.s
			if ds > 1.5 and ds < 14.0 and absf(rm.u - d.u) < 5.5 and s.level >= 1:
				best_u = rm.u; best_val = 2.0
		if best_val < 1.5:
			for br in course.breads:
				if br.respawn > 0.0: continue
				var ds: float = br.s - d.s
				if ds > 1.5 and ds < 13.0 and absf(br.u - d.u) < 4.5 and d.energy < 0.85:
					best_u = br.u; best_val = 1.2; break
		m.want_u = best_u + m.err

	var want_u: float = m.want_u
	# Immediate obstacle avoidance (rocks, whirlpools, geese, fork island prow)
	for r in course.rocks:
		var ds: float = r.s - d.s
		if ds > -0.5 and ds < 8.5 and absf(r.u - want_u) < r.r + 1.35:
			want_u = r.u + (2.4 if d.u >= r.u else -2.4)
	for wp in course.whirlpools:
		var ds: float = wp.s - d.s
		if ds > 0.0 and ds < 9.0 and absf(wp.u - want_u) < wp.r + 0.8 and s.level >= 1:
			want_u = wp.u + (wp.r + 1.4 if d.u >= wp.u else -(wp.r + 1.4))
	for g in course.geese:
		var ds: float = g.s - d.s
		if ds > 0.0 and ds < 7.0 and absf(g.u - d.u) < 1.6:
			if ds < 3.0 and rng.randf() < [0.3, 0.6, 0.9][s.level]:
				btn.append("a")
			else:
				want_u = g.u + (-2.4 if g.dir > 0.0 else 2.4)
	# Keep clear of island & river banks
	var lim_u: float = q_ahead.hw - 1.5
	want_u = clampf(want_u, -lim_u, lim_u)
	if q_ahead.isl.x < q_ahead.isl.y and want_u > q_ahead.isl.x - 1.1 and want_u < q_ahead.isl.y + 1.1:
		want_u = q_ahead.isl.x - 2.0 if d.u < 0.0 else q_ahead.isl.y + 2.0

	# Hop over floating logs, through the low final hoop, or out of whirlpools!
	for l in course.logs:
		var ds: float = l.s - d.s
		if ds > 0.6 and ds < 3.4 and absf(d.u - l.u) < l.half_len + 0.6:
			if rng.randf() < [0.45, 0.78, 0.96][s.level]:
				btn.append("a")
	for hp in course.hoops:
		var ds: float = hp.s - d.s
		if hp.h < 1.7 and ds > 0.8 and ds < 3.6 and absf(d.u - hp.u) < 2.2:
			btn.append("a")
	if d.spin_t > 0.15 and rng.randf() < [0.05, 0.25, 0.6][s.level]:
		btn.append("a")

	# Paddle hard (X) when energy is good, on straights/rapids, or in the final Falls Park sprint!
	var boost_chance: float = [0.008, 0.022, 0.05][s.level]
	if d.s > 250.0: boost_chance *= 2.8
	if d.energy > 0.55 and d.boost_t <= 0.0 and rng.randf() < boost_chance:
		btn.append("x")

	var sx := clampf((want_u - d.u) * 0.55, -1.0, 1.0)
	var sy: float = [-0.55, -0.82, -1.0][s.level]
	s.put(Vector2(sx, sy), btn)

# ==============================================================================
# ONLINE SYNC (small plain values)
# ==============================================================================
func save_state() -> Dictionary:
	var ds := []
	for s in seats:
		var d: Dictionary = ducks[s.id]
		ds.append([s.id, d.s, d.u, d.h, d.vs, d.vu, d.vy, d.yaw, d.energy, d.boost_t, d.spin_ang, d.bubble, d.finished, d.plunge, d.splashed, d.plunge_pos, d.plunge_vel, d.flap])
	var brs: Array = course.breads.map(func(b): return b.respawn)
	var gs: Array = course.geese.map(func(g): return [g.u, g.dir])
	return {"d": ds, "g": _gate_drop, "f": _falls_t, "sl": _slow, "br": brs, "gs": gs, "sc": score.duplicate(), "ft": _finish_times.duplicate()}

func load_state(d: Dictionary):
	_gate_drop = float(d.get("g", 0.0))
	_falls_t = float(d.get("f", -1.0))
	_slow = float(d.get("sl", 1.0))
	if d.has("sc"): score = d.sc.duplicate()
	if d.has("ft"): _finish_times = d.ft.duplicate()
	for row in d.get("d", []):
		var id: int = int(row[0])
		if not ducks.has(id): continue
		var dk: Dictionary = ducks[id]
		dk.s = row[1]; dk.u = row[2]; dk.h = row[3]
		dk.vs = row[4]; dk.vu = row[5]; dk.vy = row[6]
		dk.yaw = row[7]; dk.energy = row[8]; dk.boost_t = row[9]
		dk.spin_ang = row[10]; dk.bubble = row[11]
		dk.finished = row[12]; dk.plunge = row[13]; dk.splashed = row[14]
		dk.plunge_pos = row[15]; dk.plunge_vel = row[16]; dk.flap = row[17]
	var brs: Array = d.get("br", [])
	for i in mini(brs.size(), course.breads.size()):
		course.breads[i].respawn = brs[i]
	var gs: Array = d.get("gs", [])
	for i in mini(gs.size(), course.geese.size()):
		course.geese[i].u = gs[i][0]; course.geese[i].dir = gs[i][1]
