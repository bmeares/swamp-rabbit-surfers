extends RefCounted
## Course geometry, river math, scenery, and procedural models for Duck Derby (Reedy River -> Falls Park).
const KIT := preload("res://games/kit.gd")

const S_MIN := -32.0
const S_MAX := 356.0
const FALLS_S := 300.0
const POOL_S := 312.0
const STEP := 0.5
const BRIDGE_RISE := 2.15
const FORK_S0 := 174.0
const FORK_S1 := 224.0

var samples: Array = []          # indexed by int((s - S_MIN) / STEP)
var rocks: Array = []            # {s, u, r}
var logs: Array = []             # {s, u, half_len, r}
var ramps: Array = []            # {s, u, w, len}
var hoops: Array = []            # {s, u, h, r, node, hit_by: {}}
var whirlpools: Array = []       # {s, u, r, dir, node}
var pads: Array = []             # {s, u, r}
var breads: Array = []           # {s, u, node, taken_by: {}, respawn: float}
var geese: Array = []            # {s, u0, u1, speed, phase, u, dir, node, wl, wr}
var water_mat: ShaderMaterial
var foam_mat: ShaderMaterial
var gate_node: Node3D
var wheel_node: Node3D
var wheel_pos := Vector3.ZERO
var mill_s := 148.0
var bridge_s := 92.0
var liberty_s := 274.0

func _init():
	_build_spine()
	_populate_features()

# ---- river spline math
func _yaw_at(s: float) -> float:
	# Smooth winding Reedy River bends (bounded curvature <= 0.0155 rad/m so wide banks never fold)
	var y := 0.0
	y += -0.46 * _smooth(s, 18.0, 58.0)        # gentle bend right out of start
	y +=  0.74 * _smooth(s, 52.0, 102.0)       # sweep left toward low footbridge
	y += -0.62 * _smooth(s, 108.0, 156.0)      # curve right through Mill Rapids
	y +=  0.86 * _smooth(s, 166.0, 224.0)      # strong sweep left around the Fork Island (left arm = shorter inside!)
	y += -0.52 * _smooth(s, 232.0, 276.0)      # sweep right into Falls Park & Liberty Bridge
	y +=  0.14 * _smooth(s, 278.0, 304.0)      # straighten cleanly toward Reedy River Falls
	return y

func _smooth(x: float, a: float, b: float) -> float:
	var t := clampf((x - a) / (b - a), 0.0, 1.0)
	return t * t * (3.0 - 2.0 * t)

func _bump(x: float, a: float, b: float, edge := 8.0) -> float:
	return _smooth(x, a - edge, a + edge) * (1.0 - _smooth(x, b - edge, b + edge))

func _elev_at(s: float) -> float:
	var e := 6.0
	e -= 1.3 * _smooth(s, 0.0, 114.0)          # calm upper river
	e -= 2.4 * _smooth(s, 114.0, 166.0)        # Mill Rapids drop
	e -= 1.1 * _smooth(s, 166.0, 260.0)        # island & mid-river slope
	e -= 1.2 * _smooth(s, 260.0, 300.0)        # Falls Park final rapids into lip (y = 0.0 at s = 300)
	if s > FALLS_S:
		var t := clampf((s - FALLS_S) / (POOL_S - FALLS_S), 0.0, 1.0)
		# Real stepped Reedy River Falls cascade (4 distinct granite drops!)
		var step_wave := sin(t * TAU * 4.0) / (TAU * 4.0) * 0.55
		var plunge := clampf(t - step_wave, 0.0, 1.0)
		e -= 10.5 * plunge
	return e

func _half_w_at(s: float) -> float:
	var w := 6.7
	w += 1.0 * (1.0 - _smooth(s, -4.0, 22.0))         # wider start basin
	w -= 0.7 * _bump(s, 86.0, 98.0, 7.0)              # slight narrow under low footbridge
	w -= 0.5 * _bump(s, 126.0, 158.0, 8.0)            # tighter Mill Rapids chute
	w += 6.2 * _bump(s, FORK_S0 + 6.0, FORK_S1 - 6.0, 12.0)  # widens cleanly around the Fork Island
	w += 1.2 * _bump(s, 250.0, 294.0, 10.0)           # broad scenic Falls Park run
	if s > FALLS_S:
		w += 11.5 * _smooth(s, FALLS_S + 2.0, POOL_S + 16.0)  # wide plunge pool
	return w

func _rapids_at(s: float) -> float:
	var r := 0.0
	r = maxf(r, 0.45 * _bump(s, 42.0, 68.0, 7.0))
	r = maxf(r, 0.92 * _bump(s, 118.0, 162.0, 8.0))   # Mill Rapids
	r = maxf(r, 0.72 * _bump(s, 182.0, 218.0, 6.0))   # Fork channel rapids
	r = maxf(r, 1.00 * _bump(s, 264.0, 302.0, 8.0))   # Falls Park whitewater sprint
	if s > FALLS_S:
		r = maxf(r, 1.0 * (1.0 - _smooth(s, POOL_S + 2.0, POOL_S + 18.0)))
	return clampf(r, 0.0, 1.0)

func _fast_u_at(s: float) -> float:
	# Center u of the visible fast-current ribbon (follows bend apexes & short fork arm)
	var u := 0.0
	u +=  2.8 * _bump(s, 26.0, 56.0, 9.0)
	u += -2.8 * _bump(s, 64.0, 98.0, 9.0)
	u +=  2.2 * _bump(s, 118.0, 154.0, 9.0)
	u += -7.0 * _bump(s, 174.0, 222.0, 10.0)          # leads right into the risky short left arm!
	u +=  2.6 * _bump(s, 236.0, 264.0, 9.0)
	u += -1.4 * _bump(s, 272.0, 296.0, 8.0)
	return u

func island_bounds(s: float) -> Vector2:
	# Returns Vector2(u_lo, u_hi) of the rocky wooded island in the fork, or Vector2(1, -1) if no island at s.
	if s <= FORK_S0 + 2.0 or s >= FORK_S1 - 2.0:
		return Vector2(1.0, -1.0)
	var t := (s - (FORK_S0 + 2.0)) / ((FORK_S1 - 2.0) - (FORK_S0 + 2.0))
	var fat := sin(t * PI)
	fat = pow(maxf(0.0, fat), 0.65)
	var center := 0.45
	var half := 2.95 * fat
	if half < 0.25:
		return Vector2(1.0, -1.0)
	return Vector2(center - half, center + half)

func _build_spine():
	var n := int((S_MAX - S_MIN) / STEP) + 2
	samples.resize(n)
	var p := Vector3.ZERO
	# Integrate from s = 0 forward and backward so s = 0 is right at world origin
	var i0 := int((0.0 - S_MIN) / STEP)
	var pos := []
	pos.resize(n)
	pos[i0] = Vector3(0.0, _elev_at(0.0), 0.0)
	for i in range(i0 + 1, n):
		var s := S_MIN + i * STEP
		var ym := _yaw_at(s - STEP * 0.5)
		var dir := Vector3(-sin(ym), 0.0, -cos(ym))
		pos[i] = pos[i - 1] + dir * STEP
		pos[i].y = _elev_at(s)
	for i in range(i0 - 1, -1, -1):
		var s := S_MIN + i * STEP
		var ym := _yaw_at(s + STEP * 0.5)
		var dir := Vector3(-sin(ym), 0.0, -cos(ym))
		pos[i] = pos[i + 1] - dir * STEP
		pos[i].y = _elev_at(s)
	for i in n:
		var s := S_MIN + i * STEP
		var y := _yaw_at(s)
		var y_prev := _yaw_at(s - 0.5)
		var y_next := _yaw_at(s + 0.5)
		var kappa := wrapf(y_next - y_prev, -PI, PI)
		var tang := Vector3(-sin(y), 0.0, -cos(y))
		var right := Vector3(cos(y), 0.0, -sin(y))
		samples[i] = {
			"s": s, "pos": pos[i], "yaw": y, "kappa": kappa,
			"tang": tang, "right": right, "y": pos[i].y,
			"hw": _half_w_at(s), "rapids": _rapids_at(s),
			"fast_u": _fast_u_at(s), "isl": island_bounds(s),
		}

func sample(s: float) -> Dictionary:
	var f := clampf((s - S_MIN) / STEP, 0.0, float(samples.size() - 2))
	var i := int(f)
	var t := f - float(i)
	var a: Dictionary = samples[i]
	var b: Dictionary = samples[i + 1]
	var yaw := lerp_angle(a.yaw, b.yaw, t)
	return {
		"s": s,
		"pos": (a.pos as Vector3).lerp(b.pos, t),
		"yaw": yaw,
		"kappa": lerpf(a.kappa, b.kappa, t),
		"tang": Vector3(-sin(yaw), 0.0, -cos(yaw)),
		"right": Vector3(cos(yaw), 0.0, -sin(yaw)),
		"y": lerpf(a.y, b.y, t),
		"hw": lerpf(a.hw, b.hw, t),
		"rapids": lerpf(a.rapids, b.rapids, t),
		"fast_u": lerpf(a.fast_u, b.fast_u, t),
		"isl": island_bounds(s),
	}

func to_world(s: float, u: float, h := 0.0) -> Vector3:
	var q := sample(s)
	return (q.pos as Vector3) + (q.right as Vector3) * u + Vector3.UP * h

# Keep in step with ducks_water.gdshader. UVs use metres in both directions.
func wave_height(s: float, u: float, t: float) -> float:
	var wave := sin(s * .85 - t * 2.0 + u * .32) * .035 + cos(s * 1.5 - t * 3.6 - u * .47) * .02
	return wave + sin(s * 2.4 - t * 7.2 + u * .66) * .032 * _rapids_at(s)

func current_speed(s: float, u: float) -> float:
	var q := sample(s)
	var base: float = 2.15 + float(q.rapids) * 0.65
	# Fast line bonus (visible aqua current ribbon)
	var du := absf(u - float(q.fast_u))
	if du < 2.2:
		base += (1.0 - du / 2.2) * 0.52
	# Risky short left arm gets extra rush!
	if s > FORK_S0 and s < FORK_S1 and u < -1.8:
		base += 0.36
	# Final push into the waterfall lip
	if s > FALLS_S - 14.0 and s <= FALLS_S + 2.0:
		base += _smooth(s, FALLS_S - 14.0, FALLS_S) * 1.1
	# Bank friction near edges
	var edge := absf(u) / maxf(1.0, float(q.hw))
	if edge > 0.82:
		base -= (edge - 0.82) * 2.4
	return base

func _populate_features():
	# Carefully hand-choreographed river course along 300 m: clear lanes, rewarding risk/reward!
	rocks = [
		{"s": 24.0, "u": -3.1, "r": 1.15},
		{"s": 36.0, "u":  1.5, "r": 1.25},
		{"s": 54.0, "u": -2.4, "r": 1.15},
		{"s": 62.0, "u":  3.2, "r": 1.20},
		{"s": 115.0, "u":  2.4, "r": 1.25},
		{"s": 128.0, "u": -2.6, "r": 1.30},
		{"s": 139.0, "u":  0.6, "r": 1.15},
		{"s": 156.0, "u": -2.2, "r": 1.25},
		# Risky left fork arm hazards
		{"s": 188.0, "u": -8.2, "r": 1.15},
		{"s": 211.0, "u": -5.4, "r": 1.20},
		# Main right fork arm light obstacle
		{"s": 203.0, "u":  7.4, "r": 1.25},
		# Falls Park finale rocks
		{"s": 242.0, "u": -2.8, "r": 1.25},
		{"s": 260.0, "u":  3.0, "r": 1.20},
		{"s": 276.0, "u": -2.2, "r": 1.25},
		{"s": 284.0, "u":  2.6, "r": 1.15},
	]
	logs = [
		{"s": 45.0, "u":  1.4, "half_len": 2.3, "r": 0.42},
		{"s": 76.0, "u": -1.8, "half_len": 2.2, "r": 0.42},
		{"s": 133.0, "u":  2.0, "half_len": 2.2, "r": 0.44},
		{"s": 162.0, "u":  0.0, "half_len": 2.4, "r": 0.42},
		{"s": 195.0, "u": -6.6, "half_len": 2.0, "r": 0.42},   # risky short arm hop!
		{"s": 251.0, "u": -1.6, "half_len": 2.3, "r": 0.42},
		{"s": 280.0, "u":  0.2, "half_len": 2.4, "r": 0.42},
	]
	ramps = [
		{"s": 65.0, "u": -1.8, "w": 2.5, "len": 3.2},
		{"s": 144.0, "u": -1.4, "w": 2.5, "len": 3.2},
		{"s": 201.0, "u": -7.4, "w": 2.4, "len": 3.2},         # risky short arm jump!
		{"s": 206.0, "u":  9.2, "w": 2.5, "len": 3.2},         # main arm ramp
		{"s": 254.0, "u":  1.6, "w": 2.6, "len": 3.4},         # Liberty Bridge showcase jump!
	]
	hoops = [
		{"s": 69.5, "u": -1.8, "h": 2.05, "r": 1.65, "node": null, "hit_by": {}},
		{"s": 148.5, "u": -1.4, "h": 2.05, "r": 1.65, "node": null, "hit_by": {}},
		{"s": 205.5, "u": -7.4, "h": 2.15, "r": 1.65, "node": null, "hit_by": {}},
		{"s": 258.5, "u":  1.6, "h": 2.15, "r": 1.70, "node": null, "hit_by": {}},
		{"s": 289.0, "u": -0.6, "h": 1.45, "r": 1.75, "node": null, "hit_by": {}},  # hop right through before the falls!
	]
	whirlpools = [
		{"s": 104.0, "u":  1.8, "r": 2.4, "dir":  1.0, "node": null},
		{"s": 184.0, "u": -5.6, "r": 2.1, "dir": -1.0, "node": null},  # guards the risky short arm
		{"s": 247.0, "u":  2.4, "r": 2.4, "dir":  1.0, "node": null},
	]
	pads = [
		# Lily pad coves along river edges
		{"s": 30.0, "u": -4.6, "r": 1.4}, {"s": 33.5, "u": -5.0, "r": 1.3}, {"s": 37.0, "u": -4.4, "r": 1.35},
		{"s": 58.0, "u":  4.6, "r": 1.45}, {"s": 61.5, "u":  5.0, "r": 1.3},
		{"s": 100.0, "u": -4.4, "r": 1.4}, {"s": 104.0, "u": -4.7, "r": 1.35},
		{"s": 192.0, "u":  10.6, "r": 1.45}, {"s": 196.5, "u": 11.1, "r": 1.4}, {"s": 201.0, "u": 10.7, "r": 1.35},
		{"s": 230.0, "u": -4.8, "r": 1.4}, {"s": 234.0, "u": -5.1, "r": 1.35},
	]
	# Floating bread slices (refill paddle burst!)
	var bread_pts := [
		[16.0, 0.0], [20.0, 2.5], [29.0, 3.0], [40.0, -2.5], [50.0, 2.2],
		[60.0, -1.6], [79.0, 2.2], [95.0, 0.0], [108.0, -2.6], [122.0, 2.2],
		[136.0, -2.2], [151.0, 2.4], [168.0, -2.8],
		# Fork breads (lots on main arm, rewarding ones on short arm)
		[183.0, 6.2], [194.0, 8.2], [208.0, 6.4], [216.0, 8.4],
		[191.0, -5.8], [214.0, -7.8],
		# Final stretch breads
		[228.0, 1.4], [240.0, 3.0], [250.0, 1.4], [267.0, -1.6], [278.0, 2.2], [292.0, 0.0],
	]
	for bp in bread_pts:
		breads.append({"s": float(bp[0]), "u": float(bp[1]), "node": null, "taken_by": {}, "respawn": 0.0})

	# Crossing Canada geese gaggles (2 crossings, 2-3 geese in a neat line)
	geese = [
		{"s": 82.0, "u0": -4.8, "u1": 4.8, "speed": 2.3, "phase": 0.0, "u": -2.0, "dir": 1.0, "node": null, "wl": null, "wr": null},
		{"s": 83.6, "u0": -4.8, "u1": 4.8, "speed": 2.3, "phase": 0.55, "u": -3.2, "dir": 1.0, "node": null, "wl": null, "wr": null},
		{"s": 236.0, "u0": -5.6, "u1": 5.6, "speed": 2.6, "phase": 2.1, "u": 2.5, "dir": -1.0, "node": null, "wl": null, "wr": null},
		{"s": 237.6, "u0": -5.6, "u1": 5.6, "speed": 2.6, "phase": 2.65, "u": 3.8, "dir": -1.0, "node": null, "wl": null, "wr": null},
	]

# ==============================================================================
# WORLD BUILDER (batched MultiMeshes + sculpted river/banks/falls/landmarks)
# ==============================================================================
func build_world(stage: Node3D):
	_build_backdrop_ground(stage)
	_build_water_mesh(stage)
	_build_banks_and_paths(stage)
	_build_fork_island(stage)
	_build_waterfall_cliffs(stage)
	_build_start_gate(stage)
	_build_low_bridge(stage)
	_build_mill_and_wheel(stage)
	_build_liberty_bridge(stage)
	_build_obstacles_and_pickups(stage)
	_build_scenery_multimeshes(stage)
	_build_props_and_crowd(stage)

func _build_backdrop_ground(stage: Node3D):
	# Broad valley floor computed against true nearest river spine sample so it NEVER pokes through the river or plunge pool!
	var mid := sample(155.0).pos as Vector3
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var nx := 26
	var nz := 32
	var span_x := 380.0
	var span_z := 520.0
	var grid := []
	for j in nz + 1:
		var row := []
		var tz := float(j) / nz
		var wz := mid.z + 250.0 - tz * span_z
		for i in nx + 1:
			var tx := float(i) / nx
			var wx := mid.x - span_x * 0.5 + tx * span_x
			# Find nearest river spine sample (every 6th sample = ~3 m accuracy, super fast!)
			var best_d2 := 1e12
			var best_y := 0.0
			var best_hw := 8.0
			var k := 0
			while k < samples.size():
				var sp: Dictionary = samples[k]
				var p: Vector3 = sp.pos
				var dx := wx - p.x
				var dz := wz - p.z
				var d2 := dx * dx + dz * dz
				if d2 < best_d2:
					best_d2 = d2
					best_y = p.y
					best_hw = sp.hw
				k += 6
			var dist := sqrt(best_d2)
			var out_d := maxf(0.0, dist - (best_hw + 20.0))
			var y: float
			if out_d <= 0.01:
				# Safely tucked well underneath the riverbed and plunge pool!
				y = best_y - 6.5
			else:
				var hill := minf(24.0, pow(out_d / 35.0, 1.35) * 14.0) + sin(wx * 0.045) * cos(wz * 0.038) * 2.2
				y = best_y + 3.2 + hill
			var shade := clampf(out_d / 95.0 + 0.14 * sin(wx * 0.08 + wz * 0.06), 0.0, 1.0)
			var col := Color("739947").lerp(Color("557a36"), shade)
			row.append([Vector3(wx, y, wz), col])
		grid.append(row)
	for j in nz:
		for i in nx:
			var a = grid[j][i]; var b = grid[j][i + 1]; var c = grid[j + 1][i + 1]; var d = grid[j + 1][i]
			_emit_up_tri(st, a, b, c)
			_emit_up_tri(st, a, c, d)
	var mesh := st.commit()
	var n := KIT.put(stage, mesh, Vector3.ZERO, KIT.paint())
	n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

func _build_water_mesh(stage: Node3D):
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	const COLS := 22
	# One indexed grid with a shared normal at each crest. Continue the flat
	# pool under the curved end bank so the river never ends in a straight cut.
	var row := 0
	for r in int((S_MAX + 16.0 - S_MIN) / STEP) + 1:
		var s := S_MIN + r * STEP
		var q: Dictionary = samples[mini(r, samples.size() - 2)]
		var pos: Vector3 = q.pos + q.tang * maxf(s - S_MAX, 0.0)
		var right: Vector3 = q.right
		var hw: float = q.hw
		var isl: Vector2 = q.isl
		var slope := (_elev_at(s + STEP) - _elev_at(s - STEP)) / (2.0 * STEP)
		var normal := (Vector3.UP - (q.tang as Vector3) * slope).normalized()
		var cascade := _smooth(s, FALLS_S - 1.5, FALLS_S + 1.5) * (1.0 - _smooth(s, POOL_S - 1.0, POOL_S + 1.5))
		for i in COLS + 1:
			var frac := float(i) / COLS            # 0..1 across river
			var u := lerpf(-hw - 1.25, hw + 1.25, frac)
			var p := pos + right * u
			# Foam near banks & island shore
			var edge := clampf((absf(u) - (hw - 1.5)) / 1.7, 0.0, 1.0)
			if isl.x < isl.y:
				var d_isl := minf(absf(u - isl.x), absf(u - isl.y))
				if u > isl.x and u < isl.y:
					edge = 1.0
				elif d_isl < 1.6:
					edge = maxf(edge, 1.0 - d_isl / 1.6)
			# Interpolate the signed distance, so the crest of the current follows the
			# actual fastest route, including the wide fork, between mesh vertices.
			var lane := clampf(.5 + (u - q.fast_u) / 9., 0., 1.)
			st.set_uv(Vector2(u, s))
			st.set_color(Color(q.rapids, lane, edge, 1.0 - cascade))
			st.set_normal(normal)
			st.add_vertex(p)
			if r > 0 and i > 0:
				var c := row + i
				var a := c - COLS - 2
				st.add_index(a)
				st.add_index(c)
				st.add_index(a + 1)
				st.add_index(a)
				st.add_index(c - 1)
				st.add_index(c)
		row += COLS + 1
	water_mat = ShaderMaterial.new()
	water_mat.shader = preload("res://games/play/ducks_water.gdshader")
	var mi := KIT.put(stage, st.commit(), Vector3.ZERO, water_mat)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

func _build_banks_and_paths(stage: Node3D):
	# Sculpted riverbanks extending 26 m out on both sides: riverbed -> stone lip -> grass bank -> park path -> gentle meadow hill
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# Natural sloped mossy-stone & grass riverbanks (no flat canal walls!)
	var prof := [
		[-1.6, -1.25, Color("5a5347")],    # submerged riverbed edge
		[-0.1, -0.18, Color("726958")],    # wet shoreline pebble edge
		[ 0.85, 0.42, Color("8a806e")],    # rounded natural bank stone
		[ 1.95, 0.96, Color("7ba24b")],    # sloped grassy verge
		[ 3.6,  1.32, Color("769d49")],    # park lawn edge
		[ 4.6,  1.38, Color("cbb692")],    # Swamp Rabbit Trail park path inner edge
		[ 6.9,  1.38, Color("d4c19d")],    # Swamp Rabbit Trail park path outer edge
		[ 8.5,  1.52, Color("789f48")],    # park lawn
		[15.0,  2.85, Color("6d9442")],    # park slope
		[25.5,  5.60, Color("5d833b")],    # wooded hill rise
	]
	for side in [-1.0, 1.0]:
		var rows := []
		var s := S_MIN
		while s <= S_MAX + 0.01:
			var q := sample(s)
			var pos: Vector3 = q.pos
			var right: Vector3 = q.right
			var hw: float = q.hw
			var canyon_boost := 0.0
			if s > FALLS_S - 6.0:
				canyon_boost = _smooth(s, FALLS_S - 6.0, POOL_S + 4.0) * 6.5
			var row := []
			var shore_wob := sin(s * 0.19 + side * 1.4) * 0.42 + cos(s * 0.085 - side) * 0.28
			for k in prof.size():
				var off: float = prof[k][0] + (shore_wob if k >= 1 and k <= 4 else 0.0)
				var dy: float = prof[k][1]
				var col: Color = prof[k][2]
				var u: float = side * (hw + off)
				var wobble := sin(s * 0.13 + side * 2.1 + k * 0.7) * 0.26 * (1.0 if k >= 2 else 0.25)
				var h := dy + wobble
				if canyon_boost > 0.01 and k >= 2:
					h += canyon_boost * clampf((off + 0.5) / 8.0, 0.15, 1.45)
					if k <= 4:
						col = col.lerp(Color("8a8278"), clampf(canyon_boost / 5.0, 0.0, 0.95))
				col = col.lightened(sin(s * 0.07 + k) * 0.03)
				row.append([pos + right * u + Vector3.UP * h, col])
			rows.append(row)
			s += 2.0
		for r in rows.size() - 1:
			for k in prof.size() - 1:
				var a = rows[r][k]; var b = rows[r][k + 1]; var c = rows[r + 1][k + 1]; var d = rows[r + 1][k]
				_emit_up_tri(st, a, b, c)
				_emit_up_tri(st, a, c, d)
	# Close the far end of the plunge pool with a scenic rocky amphitheater bank so you never see an open channel end!
	var q_end := sample(S_MAX - 2.0)
	var end_c: Vector3 = q_end.pos
	var end_r: Vector3 = q_end.right
	var end_t: Vector3 = q_end.tang
	var hw_e: float = q_end.hw
	for seg in 14:
		var a0 := lerpf(-PI * 0.5, PI * 0.5, float(seg) / 14.0)
		var a1 := lerpf(-PI * 0.5, PI * 0.5, float(seg + 1) / 14.0)
		var p0 := end_c + end_r * (sin(a0) * (hw_e + 1.0)) + end_t * (cos(a0) * 14.0)
		var p1 := end_c + end_r * (sin(a1) * (hw_e + 1.0)) + end_t * (cos(a1) * 14.0)
		var q0 := end_c + end_r * (sin(a0) * (hw_e + 24.0)) + end_t * (cos(a0) * 34.0) + Vector3.UP * 11.5
		var q1 := end_c + end_r * (sin(a1) * (hw_e + 24.0)) + end_t * (cos(a1) * 34.0) + Vector3.UP * 11.5
		_emit_up_tri(st, [p0 - Vector3.UP * 1.0, Color("877e71")], [p1 - Vector3.UP * 1.0, Color("877e71")], [q1, Color("6c9342")])
		_emit_up_tri(st, [p0 - Vector3.UP * 1.0, Color("877e71")], [q1, Color("6c9342")], [q0, Color("6c9342")])
	var mesh := st.commit()
	var n := KIT.put(stage, mesh, Vector3.ZERO, KIT.paint())
	n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

func _build_fork_island(stage: Node3D):
	# Sculpted rocky wooded island splitting the river into risky short left arm & wide right arm
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rows := []
	var s := FORK_S0 + 1.5
	while s <= FORK_S1 - 1.5:
		var q := sample(s)
		var isl: Vector2 = q.isl
		var mid_u := 0.45
		var half := maxf(0.05, (isl.y - isl.x) * 0.5)
		# Sink both end rows below the waves to close the island's open cross section.
		var rise := 2.2 + minf(1.2, half * .45) if isl.x < isl.y else 0.0
		var pos: Vector3 = q.pos
		var right: Vector3 = q.right
		var row := []
		for k in 7:
			var f := lerpf(-1.0, 1.0, float(k) / 6.0)
			var u := mid_u + f * (half + 0.45)
			var dome := maxf(0.0, 1.0 - f * f)
			var h := -.8 + dome * rise + sin(s * .35 + k) * .14
			var col := Color("888072") if dome < 0.45 else Color("6f9944").lerp(Color("82ab4f"), dome)
			row.append([pos + right * u + Vector3.UP * h, col])
		rows.append(row)
		s += 1.5
	for r in rows.size() - 1:
		for k in 6:
			var a = rows[r][k]; var b = rows[r][k + 1]; var c = rows[r + 1][k + 1]; var d = rows[r + 1][k]
			_emit_up_tri(st, a, c, b)
			_emit_up_tri(st, a, d, c)
	KIT.put(stage, st.commit(), Vector3.ZERO, KIT.paint())
	# 2 trees & 4 bushes on fork island + baked boulders & reeds (1 draw call instead of 14!)
	var ist := SurfaceTool.new()
	ist.begin(Mesh.PRIMITIVE_TRIANGLES)
	var irock := _make_rock_mesh()
	for ir in [[178.5, 0.45, 1.25], [184.0, -1.3, 0.95], [186.0, 2.2, 1.05], [194.0, -1.8, 1.1], [198.0, 2.7, 1.0], [208.0, -1.4, 0.95], [218.5, 0.45, 1.15]]:
		_add_mesh_verbatim(ist, irock, Transform3D(Basis(Vector3.UP, float(ir[0]) * 1.9).scaled(Vector3.ONE * float(ir[2])), to_world(ir[0], ir[1], 0.15)))
	var ireed := _make_reed_clump_mesh()
	for rs in [[181.5, -1.0], [189.0, 2.4], [196.0, -2.0], [205.0, 2.6], [214.0, -1.2]]:
		_add_mesh_verbatim(ist, ireed, Transform3D(Basis(Vector3.UP, float(rs[0])), to_world(rs[0], rs[1], 0.08)))
	for ts in [202.0, 213.0]:
		var tm := _make_light_tree_mesh(int(ts), int(ts) % 3 == 0)
		_add_mesh_verbatim(ist, tm, Transform3D(Basis(Vector3.UP, float(ts)).scaled(Vector3.ONE * (3.6 + fmod(ts, 1.1))), to_world(ts, 0.45 + sin(ts) * 0.5, 1.55)))
	var bm := _make_light_bush_mesh(1)
	for bs in [183.0, 191.0, 198.0, 208.0, 216.0]:
		_add_mesh_verbatim(ist, bm, Transform3D(Basis(Vector3.UP, float(bs)).scaled(Vector3.ONE * 0.78), to_world(bs, 0.45 + cos(bs) * 0.9, 1.35)))
	# Rustic warning/guide signpost at the island's upstream prow
	var prow := to_world(179.5, 0.45, 0.9)
	var qp := sample(179.5)
	_add_colored_mesh(ist, KIT.pillar(0.11, 2.3, 0.11, 10), Transform3D(Basis(), prow), Color("5b3c27"), Color("785237"))
	_add_colored_mesh(ist, KIT.box(Vector3(1.15, 0.34, 0.12), 0.05), Transform3D(Basis.from_euler(Vector3(0, float(qp.yaw), 0.06)), prow + Vector3.UP * 1.9 - (qp.right as Vector3) * 0.45), KIT.RUST.darkened(0.08), KIT.RUST)
	_add_colored_mesh(ist, KIT.box(Vector3(1.15, 0.34, 0.12), 0.05), Transform3D(Basis.from_euler(Vector3(0, float(qp.yaw), -0.04)), prow + Vector3.UP * 1.45 + (qp.right as Vector3) * 0.45), KIT.TEAL.darkened(0.08), KIT.TEAL)
	KIT.put(stage, ist.commit(), Vector3.ZERO, KIT.paint()).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

func _build_waterfall_cliffs(stage: Node3D):
	# Stepped Reedy River Falls: 4 dramatic granite shelves with organic mossy outcrops breaking the cascading whitewater!
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var lb := _low_ball()
	# Leave a continuous chute between staggered rocks. Large central
	# boulders on every shelf used to hide most of the falling water.
	var shelves := [[-.78, -.39, .67], [-.71, .16, .76], [-.83, -.24, .68], [-.73, .4, .82]]
	var steps := shelves.size()
	for i in steps:
		var t_shelf := (float(i) + 0.52) / float(steps)
		var s0 := lerpf(FALLS_S, POOL_S, t_shelf)
		var q := sample(s0)
		var hw: float = q.hw + 2.2
		# Add rugged granite rock ledges poking organically through each step so the waterfall splits naturally!
		for rk in shelves[i]:
			var u_rk: float = rk * hw + sin(i * 2.3 + rk * 5.0) * 1.1
			var rp: Vector3 = (q.pos as Vector3) + (q.right as Vector3) * u_rk - Vector3.UP * 0.35
			var rad := (1.40 if absf(rk) > .5 else .88) + fmod(absf(rk * 7.0 + i), 0.75)
			_add_colored_mesh(st, lb, Transform3D(Basis().scaled(Vector3(rad * 1.35, rad * 0.75, rad * 0.95)), rp), Color("5f584f"), Color("877e71"))
			if absf(rk) > 0.5:
				_add_colored_mesh(st, lb, Transform3D(Basis().scaled(Vector3(rad * 0.9, rad * 0.24, rad * 0.7)), rp + Vector3.UP * (rad * 0.58)), Color("577d35"), Color("739e45"))
	# Chunky flanking granite cliffs on both sides of the waterfall gorge
	var rng := RandomNumberGenerator.new()
	rng.seed = 404
	for side in [-1.0, 1.0]:
		for k in 7:
			var fs := lerpf(FALLS_S - 2.0, POOL_S + 7.0, float(k) / 6.0)
			var q := sample(fs)
			var p: Vector3 = (q.pos as Vector3) + (q.right as Vector3) * (side * (float(q.hw) + rng.randf_range(1.2, 4.2))) + Vector3.UP * rng.randf_range(-1.2, 1.4)
			var sc := Vector3(rng.randf_range(2.2, 4.0), rng.randf_range(1.9, 3.8), rng.randf_range(2.0, 3.6))
			var b := Basis.from_euler(Vector3(rng.randf_range(-0.18, 0.18), rng.randf() * TAU, rng.randf_range(-0.18, 0.18))).scaled(sc)
			_add_colored_mesh(st, lb, Transform3D(b, p), Color("665f56"), Color("92897c"))
	KIT.put(stage, st.commit(), Vector3.ZERO, KIT.paint())
	# Froth at the foot of the falls: small soft bubbles in three loose rows
	var ball := SphereMesh.new()
	ball.radius = 1.0; ball.height = 2.0; ball.radial_segments = 12; ball.rings = 6
	foam_mat = ShaderMaterial.new()
	foam_mat.shader = preload("res://games/play/ducks_foam.gdshader")
	ball.material = foam_mat
	var froth := MultiMesh.new()
	froth.transform_format = MultiMesh.TRANSFORM_3D
	froth.mesh = ball
	const FOOT := 84
	const PER_SHELF := 18
	froth.instance_count = FOOT + PER_SHELF * (steps - 1)
	var q_foot := sample(POOL_S + 0.3)
	for i in FOOT:
		var row := i % 3
		var fu: float = lerpf(-.95, .95, (i + rng.randf()) / FOOT) * float(q_foot.hw)
		var fp: Vector3 = (q_foot.pos as Vector3) + (q_foot.right as Vector3) * fu + (q_foot.tang as Vector3) * (row * .55 - .5 + sin(fu * 1.3) * .5 + rng.randf_range(-.2, .2))
		var r: float = rng.randf_range(.42, .8) * [1.0, .78, .5][row]
		froth.set_instance_transform(i, Transform3D(Basis().scaled(Vector3(r, r * .72, r)), fp + Vector3.UP * r * .1))
	# Broken white edges where the cascade hits the next shelf.
	for j in steps - 1:
		var shelf := sample(lerpf(FALLS_S, POOL_S, float(j + 1) / steps))
		for k in PER_SHELF:
			var u: float = lerpf(-.87, .87, (k + rng.randf()) / PER_SHELF) * shelf.hw
			var p: Vector3 = shelf.pos + shelf.right * u + shelf.tang * rng.randf_range(-.22, .22)
			var r := rng.randf_range(.16, .46)
			froth.set_instance_transform(FOOT + j * PER_SHELF + k, Transform3D(Basis().scaled(Vector3(r * 1.5, r * .55, r)), p))
	var foam_n := MultiMeshInstance3D.new()
	foam_n.multimesh = froth
	foam_n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	stage.add_child(foam_n)

func _build_start_gate(stage: Node3D):
	# Festive Duck Derby starting gantry + drop-gate boom at s = 0 (batched into 2 draw calls!)
	var q := sample(0.0)
	var hw: float = q.hw
	var yaw: float = q.yaw
	var pst := SurfaceTool.new()
	pst.begin(Mesh.PRIMITIVE_TRIANGLES)
	var lb := _low_ball()
	for side in [-1.0, 1.0]:
		var base: Vector3 = (q.pos as Vector3) + (q.right as Vector3) * (side * (hw + 1.4))
		_add_colored_mesh(pst, KIT.pillar(0.22, 5.4, 0.18, 12), Transform3D(Basis(), base), Color("5b3c27"), Color("785136"))
		_add_colored_mesh(pst, lb, Transform3D(Basis().scaled(Vector3.ONE * 0.32), base + Vector3.UP * 5.5), KIT.HONEY.darkened(0.08), KIT.GOLD)
		_add_colored_mesh(pst, KIT.box(Vector3(3.2, 0.5, 6.0), 0.08), Transform3D(Basis(Vector3.UP, yaw), base + (q.right as Vector3) * (side * 1.4) + Vector3.UP * 0.7), Color("966b43"), Color("b5865a"))
	KIT.put(stage, pst.commit(), Vector3.ZERO, KIT.paint())
	var l_top: Vector3 = (q.pos as Vector3) - (q.right as Vector3) * (hw + 1.4) + Vector3.UP * 5.2
	var r_top: Vector3 = (q.pos as Vector3) + (q.right as Vector3) * (hw + 1.4) + Vector3.UP * 5.2
	KIT.bunting(stage, l_top, r_top, [KIT.HONEY, KIT.PAPER, KIT.RUST, KIT.TEAL, KIT.GOLD], 0.75)
	KIT.bunting(stage, l_top - Vector3.UP * 0.45, r_top - Vector3.UP * 0.45, [KIT.PAPER, KIT.HONEY, KIT.TEAL, KIT.RUST], 0.95)
	# Drop-gate boom across the water (1 single batched mesh!)
	gate_node = Node3D.new()
	gate_node.position = (q.pos as Vector3) + Vector3.UP * 0.42
	gate_node.rotation.y = yaw
	stage.add_child(gate_node)
	var gst := SurfaceTool.new()
	gst.begin(Mesh.PRIMITIVE_TRIANGLES)
	var segs := 10
	var span := hw * 2.0 + 1.6
	for i in segs:
		var x := lerpf(-span * 0.5, span * 0.5, (float(i) + 0.5) / segs)
		var col := KIT.RUST if i % 2 == 0 else KIT.PAPER
		_add_colored_mesh(gst, KIT.box(Vector3(span / segs - 0.06, 0.34, 0.34), 0.1), Transform3D(Basis(), Vector3(x, 0.0, 0.0)), col.darkened(0.08), col)
	for bx in [-4.5, 0.0, 4.5]:
		_add_colored_mesh(gst, lb, Transform3D(Basis().scaled(Vector3.ONE * 0.24), Vector3(bx, 0.25, 0.0)), KIT.HONEY.darkened(0.08), KIT.GOLD)
	KIT.put(gate_node, gst.commit(), Vector3.ZERO, KIT.paint())

func _build_low_bridge(stage: Node3D):
	# Charming low arched stone-and-timber park footbridge at s = 92 m (batched into 1 single draw call + bunting!)
	var q := sample(bridge_s)
	var hw: float = q.hw
	var root := Node3D.new()
	root.position = q.pos + Vector3.UP * BRIDGE_RISE
	root.rotation.y = q.yaw
	stage.add_child(root)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var lb := _low_ball()
	var span := hw * 2.0 + 4.4
	var arch_h := 3.65
	for side in [-1.0, 1.0]:
		_add_colored_mesh(st, KIT.box(Vector3(3.0, 3.8 + BRIDGE_RISE, 3.2), 0.18), Transform3D(Basis(), Vector3(side * (hw + 1.8), 1.5 - BRIDGE_RISE * .5, 0.0)), Color("82796b"), Color("9e9484"))
		_add_colored_mesh(st, KIT.pillar(0.22, 1.3, 0.20, 10), Transform3D(Basis(), Vector3(side * (hw + 0.8), 3.3, -1.0)), Color("503522"), Color("684730"))
		_add_colored_mesh(st, KIT.pillar(0.22, 1.3, 0.20, 10), Transform3D(Basis(), Vector3(side * (hw + 0.8), 3.3,  1.0)), Color("503522"), Color("684730"))
	for i in 10:
		var t0 := float(i) / 10.0
		var t1 := float(i + 1) / 10.0
		var x0 := lerpf(-span * 0.5, span * 0.5, t0)
		var x1 := lerpf(-span * 0.5, span * 0.5, t1)
		var xm := (x0 + x1) * 0.5
		var y0 := 2.4 + sin(t0 * PI) * (arch_h - 2.4)
		var y1 := 2.4 + sin(t1 * PI) * (arch_h - 2.4)
		var ym := (y0 + y1) * 0.5
		var seg_l := Vector2(x1 - x0, y1 - y0).length() + 0.08
		var tilt := atan2(y1 - y0, x1 - x0)
		_add_colored_mesh(st, KIT.box(Vector3(seg_l, 0.32, 2.2), 0.07), Transform3D(Basis.from_euler(Vector3(0, 0, tilt)), Vector3(xm, ym, 0.0)), Color("875e3b"), Color("a8794d"))
		for sz in [-0.95, 0.95]:
			_add_colored_mesh(st, KIT.box(Vector3(seg_l, 0.12, 0.12), 0.04), Transform3D(Basis.from_euler(Vector3(0, 0, tilt)), Vector3(xm, ym + 0.92, sz)), Color("5c3d26"), Color("785235"))
			if i % 2 == 0:
				_add_colored_mesh(st, KIT.pillar(0.06, 0.9, 0.06, 8), Transform3D(Basis(), Vector3(xm, ym + 0.05, sz)), Color("5c3d26"), Color("785235"))
	for sx in [-hw * 0.65, hw * 0.65]:
		_add_colored_mesh(st, lb, Transform3D(Basis().scaled(Vector3.ONE * 0.2), Vector3(sx, arch_h - 0.55, 1.05)), Color(1.0, 0.88, 0.45, 0.25), Color(1.0, 0.94, 0.62, 0.25))
	KIT.put(root, st.commit(), Vector3.ZERO, KIT.paint())
	KIT.bunting(root, Vector3(-hw - 0.8, 4.4, 1.05), Vector3(hw + 0.8, 4.4, 1.05), [KIT.HONEY, KIT.PAPER, KIT.TEAL, KIT.RUST], 0.45)

func _build_mill_and_wheel(stage: Node3D):
	# Historic Greenville red-brick Reedy River Mill at s = 148 m (batched into 2 draw calls: mill house + spinning wheel!)
	var q := sample(mill_s)
	var root := Node3D.new()
	root.position = (q.pos as Vector3) + (q.right as Vector3) * (float(q.hw) + 2.8)
	root.rotation.y = q.yaw
	stage.add_child(root)
	var mst := SurfaceTool.new()
	mst.begin(Mesh.PRIMITIVE_TRIANGLES)
	_add_colored_mesh(mst, KIT.box(Vector3(7.4, 2.6, 11.2), 0.16), Transform3D(Basis(), Vector3(2.8, 0.8, 0.0)), Color("787065"), Color("948b7e"))
	_add_colored_mesh(mst, KIT.box(Vector3(6.8, 5.4, 10.4), 0.16), Transform3D(Basis(), Vector3(2.8, 4.5, 0.0)), Color("a6523c"), Color("c4684e"))
	for side in [-1.0, 1.0]:
		_add_colored_mesh(mst, KIT.box(Vector3(4.6, 0.36, 11.2), 0.08), Transform3D(Basis.from_euler(Vector3(0, 0, -side * 0.48)), Vector3(2.8 + side * 1.75, 8.15, 0.0)), Color("473932"), Color("5e4d44"))
	_add_colored_mesh(mst, KIT.box(Vector3(1.1, 3.2, 1.1), 0.1), Transform3D(Basis(), Vector3(4.6, 9.6, -2.5)), Color("874231"), Color("a4533e"))
	for wz in [-3.2, 0.0, 3.2]:
		for wy in [3.5, 5.7]:
			_add_colored_mesh(mst, KIT.box(Vector3(0.22, 1.15, 0.95), 0.05), Transform3D(Basis(), Vector3(-0.62, wy, wz)), Color("4a3223"), Color("5e412e"))
			_add_colored_mesh(mst, KIT.box(Vector3(0.26, 0.9, 0.72), 0.03), Transform3D(Basis(), Vector3(-0.64, wy, wz)), Color(1.0, 0.88, 0.52, 0.25), Color(1.0, 0.94, 0.68, 0.25))
	_add_colored_mesh(mst, KIT.box(Vector3(2.6, 0.42, 1.5), 0.06), Transform3D(Basis(), Vector3(-1.4, 3.4, 0.8)), Color("6a472d"), Color("875d3d"))
	_add_colored_mesh(mst, KIT.ring(1.65, 0.35), Transform3D(Basis().scaled(Vector3(0.85, 0.2, 1.45)), Vector3(-2.1, 0.08, 0.0)), Color("dff5f1"), Color("f4fcfb"))
	KIT.put(root, mst.commit(), Vector3.ZERO, KIT.paint())
	# Rotating wooden waterwheel (1 single batched mesh!)
	wheel_node = Node3D.new()
	wheel_node.position = Vector3(-1.95, 1.95, 0.0)
	root.add_child(wheel_node)
	wheel_pos = (q.pos as Vector3) + (q.right as Vector3) * (float(q.hw) + 0.6)
	var wst := SurfaceTool.new()
	wst.begin(Mesh.PRIMITIVE_TRIANGLES)
	_add_colored_mesh(wst, KIT.pillar(0.22, 1.6, 0.22, 10), Transform3D(Basis.from_euler(Vector3(0, 0, -PI * 0.5)), Vector3(-0.4, 0.0, 0.0)), Color("4e3321"), Color("69462f"))
	for rx in [-0.55, 0.55]:
		_add_colored_mesh(wst, KIT.ring(2.35, 0.14), Transform3D(Basis.from_euler(Vector3(0, 0, PI * 0.5)), Vector3(rx, 0.0, 0.0)), Color("6b472b"), Color("875d3a"))
		_add_colored_mesh(wst, KIT.ring(1.65, 0.09), Transform3D(Basis.from_euler(Vector3(0, 0, PI * 0.5)), Vector3(rx, 0.0, 0.0)), Color("7d5535"), Color("9b6c46"))
	for i in 12:
		var a := TAU * i / 12.0
		_add_colored_mesh(wst, KIT.box(Vector3(1.28, 0.14, 0.52), 0.03), Transform3D(Basis.from_euler(Vector3(a, 0, 0)), Vector3(0.0, cos(a) * 2.15, sin(a) * 2.15)), Color("8f633d"), Color("ae7c50"))
		if i % 2 == 0:
			_add_colored_mesh(wst, KIT.box(Vector3(0.14, 4.5, 0.16), 0.03), Transform3D(Basis.from_euler(Vector3(a, 0, 0)), Vector3.ZERO), Color("5c3b24"), Color("764e31"))
	KIT.put(wheel_node, wst.commit(), Vector3.ZERO, KIT.paint())

func _build_liberty_bridge(stage: Node3D):
	# Iconic Liberty Bridge (landmarks/liberty_bridge.glb) spanning across Falls Park right before Reedy River Falls!
	# Model bounds: X [-46.4..+56.5] (103 m span), Y [-10.2..+24.6], Z [-25.1..+17.2]
	var q := sample(liberty_s)
	var sc := 0.40
	# Center deck cleanly over the river canyon ~6.2 m above water so it frames the approach to the falls!
	var pos: Vector3 = (q.pos as Vector3) + Vector3.UP * 6.0 - (q.right as Vector3) * 1.8
	var m := KIT.model(stage, "landmarks/liberty_bridge.glb", pos, float(q.yaw) + 0.04, sc, false)
	if m:
		for mi: MeshInstance3D in m.find_children("*", "MeshInstance3D", true, false):
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

func _build_obstacles_and_pickups(stage: Node3D):
	# Batch ALL static river obstacles (rocks, foam collars, floating logs, wooden ramps) into ONE single draw call!
	var ost := SurfaceTool.new()
	ost.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rock_mesh := _make_rock_mesh()
	var log_mesh := _make_log_mesh()
	var ramp_mesh := _make_ramp_mesh()
	for r in rocks:
		var p := to_world(r.s, r.u, -0.05)
		var sc := Vector3(float(r.r) * 1.05, float(r.r) * 0.82, float(r.r) * 0.96)
		_add_mesh_verbatim(ost, rock_mesh, Transform3D(Basis(Vector3.UP, float(r.s) * 1.3).scaled(sc), p))
		_add_colored_mesh(ost, KIT.ring(float(r.r) * 1.02, 0.14), Transform3D(Basis().scaled(Vector3(1.0, 0.22, 1.0)), p + Vector3.UP * 0.09), Color("e2f6f0"), Color("f6fcfb"))
	for l in logs:
		var q := sample(l.s)
		var p := to_world(l.s, l.u, 0.14)
		_add_mesh_verbatim(ost, log_mesh, Transform3D(Basis(Vector3.UP, float(q.yaw)).scaled_local(Vector3(float(l.half_len) * 2.0, 1.0, 1.0)), p))
	for rm in ramps:
		var q := sample(rm.s)
		var p := to_world(rm.s, rm.u, -0.06)
		_add_mesh_verbatim(ost, ramp_mesh, Transform3D(Basis(Vector3.UP, float(q.yaw)).scaled_local(Vector3(float(rm.w), 1.0, float(rm.len))), p))
	KIT.put(stage, ost.commit(), Vector3.ZERO, KIT.paint()).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	# 4. Golden derby hoops
	var hoop_mesh := _make_hoop_mesh()
	for hp in hoops:
		var q := sample(hp.s)
		var p := to_world(hp.s, hp.u, hp.h)
		var n := KIT.put(stage, hoop_mesh, p, KIT.paint(), Vector3(0, q.yaw, 0))
		n.scale = Vector3.ONE * hp.r
		hp.node = n

	# 5. Swirling whirlpools
	var whirl_mesh := _make_whirlpool_mesh()
	for wp in whirlpools:
		var p := to_world(wp.s, wp.u, 0.125)
		var n := KIT.put(stage, whirl_mesh, p, KIT.paint())
		n.scale = Vector3(wp.r, 1.0, wp.r)
		n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		wp.node = n

	# 6. Lily pads (batched MultiMesh!)
	var pad_mesh := _make_lily_pad_mesh()
	var mm_pad := MultiMesh.new()
	mm_pad.transform_format = MultiMesh.TRANSFORM_3D
	mm_pad.mesh = pad_mesh
	mm_pad.instance_count = pads.size()
	for i in pads.size():
		var pd: Dictionary = pads[i]
		var p := to_world(pd.s, pd.u, 0.085)
		var b := Basis(Vector3.UP, pd.s * 1.7 + pd.u).scaled(Vector3(pd.r, 1.0, pd.r))
		mm_pad.set_instance_transform(i, Transform3D(b, p))
	var pad_inst := MultiMeshInstance3D.new()
	pad_inst.multimesh = mm_pad
	pad_inst.material_override = KIT.paint()
	pad_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	stage.add_child(pad_inst)

	# 7. Floating bread slices
	var bread_mesh := _make_bread_mesh()
	for br in breads:
		var p := to_world(br.s, br.u, 0.22)
		var holder := Node3D.new()
		holder.position = p
		stage.add_child(holder)
		var m := KIT.put(holder, bread_mesh, Vector3.ZERO, KIT.paint())
		m.scale = Vector3.ONE * 1.15
		br.node = holder

	# 8. Crossing Canada geese
	for g in geese:
		var gn := _make_goose()
		gn.position = to_world(g.s, g.u, 0.06)
		stage.add_child(gn)
		g.node = gn
		g.wl = gn.get_node("wing_l")
		g.wr = gn.get_node("wing_r")

func _build_scenery_multimeshes(stage: Node3D):
	# Batch hundreds of trees, bushes, riverbank rocks, and cattail reeds into just a handful of MultiMesh draw calls!
	var rng := RandomNumberGenerator.new()
	rng.seed = 20261224
	var tree_buckets := [[], [], [], []]   # 4 kinds/seasons
	var bush_xfs := []
	var rock_xfs := []
	var reed_xfs := []

	var s := S_MIN + 4.0
	while s <= S_MAX - 2.0:
		var q := sample(s)
		var hw: float = q.hw
		for side in [-1.0, 1.0]:
			# Skip right bank right at the mill building
			if side > 0.0 and absf(s - mill_s) < 9.5:
				continue
			# Skip directly on the start piers or bridge abutments
			var near_bridge := absf(s - bridge_s) < 4.5 or absf(s) < 4.5
			# Riverbank shoreline boulders
			if rng.randf() < 0.72:
				var p: Vector3 = (q.pos as Vector3) + (q.right as Vector3) * (side * (hw + rng.randf_range(0.1, 1.9))) + Vector3.UP * rng.randf_range(-0.1, 0.55)
				var sc := Vector3(rng.randf_range(0.65, 1.55), rng.randf_range(0.5, 1.15), rng.randf_range(0.65, 1.5))
				rock_xfs.append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(sc), p))
			# Cattail reeds along water edge (not on the steep waterfall cliff)
			if s < FALLS_S - 2.0 and rng.randf() < 0.65 and not near_bridge:
				var p: Vector3 = (q.pos as Vector3) + (q.right as Vector3) * (side * (hw - rng.randf_range(0.1, 0.7))) + Vector3.UP * 0.05
				var sc := Vector3.ONE * rng.randf_range(0.85, 1.35)
				reed_xfs.append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(sc), p))
			# Bushes along park verge & slope
			if rng.randf() < 0.58 and not near_bridge:
				var off := rng.randf_range(2.2, 3.4) if rng.randf() < 0.4 else rng.randf_range(7.8, 12.0)
				var h := 1.25 if off < 4.0 else 1.7 + (off - 8.0) * 0.22
				if s > FALLS_S - 4.0: h += 4.5
				var p: Vector3 = (q.pos as Vector3) + (q.right as Vector3) * (side * (hw + off)) + Vector3.UP * h
				bush_xfs.append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * rng.randf_range(0.75, 1.35)), p))
			# Lush park & forest trees (2 rows: park edge behind path + hillside forest)
			for row in 2:
				if row == 0 and rng.randf() < 0.35: continue
				var off := rng.randf_range(8.5, 13.5) if row == 0 else rng.randf_range(15.0, 23.0)
				var h := 1.6 + (off - 8.0) * 0.25
				if s > FALLS_S - 6.0: h += _smooth(s, FALLS_S - 6.0, POOL_S + 4.0) * 6.0
				var p: Vector3 = (q.pos as Vector3) + (q.right as Vector3) * (side * (hw + off)) + Vector3.UP * h
				var th := rng.randf_range(5.2, 8.8) if row == 0 else rng.randf_range(6.8, 11.0)
				var bucket := rng.randi() % 4
				tree_buckets[bucket].append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * th), p))
		s += 6.8

	# Spawn 4 lightweight MultiMeshes for trees (3 lush greens + 1 warm autumn accent, ~600 tris/tree instead of 3,600!)
	for k in 4:
		_add_mm(stage, _make_light_tree_mesh(k, k == 3), tree_buckets[k], KIT.paint(), false)
	# 1 lightweight MultiMesh for bushes
	_add_mm(stage, _make_light_bush_mesh(1), bush_xfs, KIT.paint(), false)
	# 1 MultiMesh for riverbank rocks
	_add_mm(stage, _make_rock_mesh(), rock_xfs, KIT.paint(), false)
	# 1 MultiMesh for cattail reeds
	_add_mm(stage, _make_reed_clump_mesh(), reed_xfs, KIT.paint(), false)

func _add_mm(stage: Node3D, mesh: Mesh, xfs: Array, mat: Material, shadow := false):
	if xfs.is_empty(): return
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = xfs.size()
	for i in xfs.size():
		mm.set_instance_transform(i, xfs[i])
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	stage.add_child(mi)

func _build_props_and_crowd(stage: Node3D):
	# Park benches, lamp posts, market tents, gazebos, herons, turtles, and cheering spectators!
	var crowd_spots := []
	# Start area festive tents & spectators
	var q0 := sample(0.0)
	KIT.model(stage, "props/market_tent_1.glb", q0.pos - q0.right * (q0.hw + 8.5) + q0.tang * 2.0, q0.yaw + 0.3, 1.0)
	KIT.model(stage, "props/market_tent_3.glb", q0.pos + q0.right * (q0.hw + 8.5) + q0.tang * 4.0, q0.yaw - 0.3, 1.0)
	for side in [-1.0, 1.0]:
		for k in 3:
			var qs := sample(-2.5 + k * 3.0)
			crowd_spots.append((qs.pos as Vector3) + (qs.right as Vector3) * (side * (float(qs.hw) + 3.2)) + Vector3.UP * 1.32)

	# Park benches & lamp posts along the Swamp Rabbit Trail path
	for bs in [28.0, 62.0, 118.0, 170.0, 232.0, 258.0, 286.0]:
		var q := sample(bs)
		var side := 1.0 if int(bs) % 2 == 0 else -1.0
		KIT.model(stage, "props/bench.glb", q.pos + q.right * (side * (q.hw + 5.6)) + Vector3.UP * 1.4, q.yaw + (PI * 0.5 if side > 0 else -PI * 0.5), 1.05)
		KIT.model(stage, "props/lamp_post_main_st.glb", q.pos + q.right * (-side * (q.hw + 4.4)) + Vector3.UP * 1.35, q.yaw, 0.9)

	# Wildlife cameos along the banks
	var qh := sample(52.0)
	KIT.model(stage, "wildlife/great_blue_heron.glb", qh.pos + qh.right * (qh.hw + 0.6) + Vector3.UP * 0.45, qh.yaw - 1.2, 1.25)
	var qt := sample(110.0)
	KIT.model(stage, "wildlife/turtle_on_log.glb", qt.pos - qt.right * (qt.hw - 0.4) + Vector3.UP * 0.08, qt.yaw + 0.8, 1.6)

	# Spectators cheering along the Low Bridge & Falls Park overlooks!
	var qb := sample(bridge_s)
	for i in 4:
		var u := lerpf(-qb.hw * 0.55, qb.hw * 0.55, float(i) / 3.0)
		crowd_spots.append(qb.pos + qb.right * u + Vector3.UP * (BRIDGE_RISE + 2.56 + 1.25 * cos(u * PI / (qb.hw * 2.0 + 4.4))))
	# Gazebo & Falls Park finish festival overlooks
	var qf1 := sample(282.0)
	KIT.model(stage, "props/gazebo.glb", qf1.pos - qf1.right * (qf1.hw + 7.2) + Vector3.UP * 2.2, qf1.yaw, 1.05)
	KIT.model(stage, "props/market_tent_2.glb", qf1.pos + qf1.right * (qf1.hw + 7.8) + Vector3.UP * 2.0, qf1.yaw - 0.4, 1.0)
	# Bunting across the falls lip!
	var qlip := sample(FALLS_S)
	for side in [-1., 1.]:
		var base: Vector3 = qlip.pos + qlip.right * (side * (qlip.hw + 2.0))
		KIT.put(stage, KIT.pillar(.14, 6.0, .12, 10), base, KIT.mat(Color("875e3b")))
		KIT.put(stage, KIT.ball(.24), base + Vector3.UP * 6.0, KIT.mat(KIT.HONEY))
	KIT.bunting(stage, qlip.pos - qlip.right * (qlip.hw + 2.0) + Vector3.UP * 6.0, qlip.pos + qlip.right * (qlip.hw + 2.0) + Vector3.UP * 6.0, [KIT.GOLD, KIT.RUST, KIT.PAPER, KIT.TEAL, KIT.HONEY], 0.9)
	# Cheering spectators along Falls Park park paths (cleanly on flat grass/path, never on rocks!)
	for side in [-1.0, 1.0]:
		for k in 3:
			var qs := sample(268.0 + k * 10.0)
			var h := 1.40
			crowd_spots.append((qs.pos as Vector3) + (qs.right as Vector3) * (side * (float(qs.hw) + 4.4)) + Vector3.UP * h)
	# Look toward nearest river center
	var mid_look := sample(150.0).pos as Vector3
	stage.crowd(crowd_spots, mid_look)
	# Face each crowd member toward their nearest spot on the river
	for c in stage._crowd:
		var r: Node3D = c[1]
		var best_p := mid_look
		var best_d := 1e9
		for s_check in [0.0, 92.0, 282.0, 298.0, 316.0]:
			var rp := sample(s_check).pos as Vector3
			var d := r.position.distance_squared_to(rp)
			if d < best_d:
				best_d = d
				best_p = rp
		r.rotation.y = atan2(-(best_p.x - r.position.x), -(best_p.z - r.position.z))

# ==============================================================================
# PROCEDURAL MODELS (Fallback Duck, Canada Goose, Obstacles, Pickups)
# ==============================================================================
## Fallback rubber-ducky / river-duck (1.9 m long, nodes: body, head, wing_l, wing_r, saddle tinted with `tint`).
static func make_fallback_duck(tint: Color) -> Node3D:
	var root := Node3D.new()
	root.name = "DuckFallback"

	# ---- body (plump yellow duck torso + cute tail + tinted saddle blanket)
	var body := Node3D.new()
	body.name = "body"
	root.add_child(body)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var yellow_hi := Color("ffd64f")
	var yellow_lo := Color("e4a52a")
	# Plump rounded body ellipsoid (~1.55 m long, 1.06 m wide, 0.72 m tall)
	_add_colored_mesh(st, KIT.ball(1.0), Transform3D(Basis().scaled(Vector3(0.55, 0.38, 0.80)), Vector3(0.0, 0.30, 0.06)), yellow_lo, yellow_hi)
	# Breast swell in front
	_add_colored_mesh(st, KIT.ball(1.0), Transform3D(Basis().scaled(Vector3(0.45, 0.34, 0.42)), Vector3(0.0, 0.36, -0.52)), yellow_lo, yellow_hi)
	# Cute upturned duck tail at +Z
	_add_colored_mesh(st, KIT.ball(1.0), Transform3D(Basis.from_euler(Vector3(0.55, 0, 0)).scaled(Vector3(0.26, 0.16, 0.34)), Vector3(0.0, 0.56, 0.82)), yellow_lo.lightened(0.05), yellow_hi.lightened(0.08))
	# Saddle blanket draped over the middle back (vertex alpha = 0.75 so paint.gdshader applies `tint`!)
	var blank_hi := Color(1.0, 1.0, 1.0, 0.75)
	var blank_lo := Color(0.84, 0.84, 0.84, 0.75)
	_add_colored_mesh(st, KIT.ball(1.0), Transform3D(Basis().scaled(Vector3(0.585, 0.23, 0.44)), Vector3(0.0, 0.48, 0.08)), blank_lo, blank_hi)
	# Cream braided saddle trim
	_add_colored_mesh(st, KIT.ring(0.46, 0.045), Transform3D(Basis().scaled(Vector3(1.18, 0.65, 0.94)), Vector3(0.0, 0.52, 0.08)), Color("fff4dc"), Color("fff4dc"))
	var body_mi := KIT.put(body, st.commit(), Vector3.ZERO, KIT.paint())
	body_mi.set_instance_shader_parameter("tint", tint)

	# ---- head (neck + plump round head + crest tuft + rosy cheeks + glossy eyes + orange bill)
	var head := Node3D.new()
	head.name = "head"
	head.position = Vector3(0.0, 0.62, -0.58)
	root.add_child(head)
	var hst := SurfaceTool.new()
	hst.begin(Mesh.PRIMITIVE_TRIANGLES)
	# Neck
	_add_colored_mesh(hst, KIT.pillar(0.24, 0.46, 0.21, 16), Transform3D(Basis.from_euler(Vector3(0.18, 0, 0)), Vector3(0.0, -0.08, 0.04)), yellow_lo, yellow_hi)
	# Plump head sphere
	_add_colored_mesh(hst, KIT.ball(1.0), Transform3D(Basis().scaled(Vector3(0.32, 0.30, 0.34)), Vector3(0.0, 0.44, -0.02)), yellow_lo.lightened(0.06), yellow_hi.lightened(0.06))
	# Little feather tuft on top of head
	_add_colored_mesh(hst, KIT.ball(1.0), Transform3D(Basis.from_euler(Vector3(-0.3, 0, 0)).scaled(Vector3(0.07, 0.12, 0.11)), Vector3(0.0, 0.76, 0.03)), yellow_hi, yellow_hi.lightened(0.1))
	# Chunky rounded orange bill pointing toward -Z
	var bill_lo := Color("dc621f")
	var bill_hi := Color("f58732")
	_add_colored_mesh(hst, KIT.ball(1.0), Transform3D(Basis().scaled(Vector3(0.20, 0.085, 0.24)), Vector3(0.0, 0.39, -0.37)), bill_lo, bill_hi)
	_add_colored_mesh(hst, KIT.ball(1.0), Transform3D(Basis().scaled(Vector3(0.16, 0.06, 0.19)), Vector3(0.0, 0.32, -0.34)), bill_lo.darkened(0.1), bill_hi)
	# Glossy dark eyes (alpha = 0.5 -> glossy!) + tiny white sparkles + rosy cheeks
	for sx in [-1.0, 1.0]:
		_add_colored_mesh(hst, KIT.ball(1.0), Transform3D(Basis().scaled(Vector3(0.055, 0.068, 0.055)), Vector3(sx * 0.23, 0.50, -0.21)), Color(0.12, 0.09, 0.08, 0.5), Color(0.16, 0.12, 0.11, 0.5))
		_add_colored_mesh(hst, KIT.ball(1.0), Transform3D(Basis().scaled(Vector3(0.022, 0.024, 0.022)), Vector3(sx * 0.255, 0.525, -0.245)), Color(1, 1, 1, 0.5), Color(1, 1, 1, 0.5))
		_add_colored_mesh(hst, KIT.ball(1.0), Transform3D(Basis().scaled(Vector3(0.065, 0.04, 0.05)), Vector3(sx * 0.27, 0.40, -0.17)), Color("f08672"), Color("f69b88"))
	# Tiny tinted neck kerchief!
	_add_colored_mesh(hst, KIT.ring(0.23, 0.05), Transform3D(Basis.from_euler(Vector3(0.2, 0, 0)), Vector3(0.0, 0.11, 0.0)), blank_lo, blank_hi)
	var head_mi := KIT.put(head, hst.commit(), Vector3.ZERO, KIT.paint())
	head_mi.set_instance_shader_parameter("tint", tint)

	# ---- wing_l (+X) & wing_r (-X)
	for side in [1.0, -1.0]:
		var wn := Node3D.new()
		wn.name = "wing_l" if side > 0.0 else "wing_r"
		wn.position = Vector3(side * 0.50, 0.38, 0.06)
		root.add_child(wn)
		var wst := SurfaceTool.new()
		wst.begin(Mesh.PRIMITIVE_TRIANGLES)
		_add_colored_mesh(wst, KIT.ball(1.0), Transform3D(Basis.from_euler(Vector3(-0.1, 0, -side * 0.18)).scaled(Vector3(0.12, 0.22, 0.44)), Vector3(side * 0.06, -0.02, 0.06)), yellow_lo.darkened(0.05), yellow_hi)
		KIT.put(wn, wst.commit(), Vector3.ZERO, KIT.paint())
	return root

static func _make_goose() -> Node3D:
	var root := Node3D.new()
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_add_colored_mesh(st, KIT.ball(1.0), Transform3D(Basis().scaled(Vector3(0.32, 0.24, 0.48)), Vector3(0.0, 0.22, 0.0)), Color("6d5a48"), Color("8e7962"))
	_add_colored_mesh(st, KIT.ball(1.0), Transform3D(Basis().scaled(Vector3(0.24, 0.20, 0.24)), Vector3(0.0, 0.26, -0.34)), Color("d6c9b4"), Color("e8decb"))
	# Iconic black neck + head + white cheek strap
	_add_colored_mesh(st, KIT.pillar(0.10, 0.48, 0.085, 12), Transform3D(Basis.from_euler(Vector3(0.25, 0, 0)), Vector3(0.0, 0.30, -0.36)), Color("222020"), Color("322f2e"))
	_add_colored_mesh(st, KIT.ball(1.0), Transform3D(Basis().scaled(Vector3(0.13, 0.12, 0.16)), Vector3(0.0, 0.78, -0.44)), Color("222020"), Color("343130"))
	_add_colored_mesh(st, KIT.ball(1.0), Transform3D(Basis().scaled(Vector3(0.135, 0.06, 0.075)), Vector3(0.0, 0.75, -0.43)), Color("f4efe4"), Color("ffffff"))
	_add_colored_mesh(st, KIT.ball(1.0), Transform3D(Basis().scaled(Vector3(0.07, 0.045, 0.13)), Vector3(0.0, 0.75, -0.60)), Color("262322"), Color("383432"))
	KIT.put(root, st.commit(), Vector3.ZERO, KIT.paint())
	for side in [1.0, -1.0]:
		var w := Node3D.new()
		w.name = "wing_l" if side > 0.0 else "wing_r"
		w.position = Vector3(side * 0.28, 0.28, 0.0)
		root.add_child(w)
		var wst := SurfaceTool.new()
		wst.begin(Mesh.PRIMITIVE_TRIANGLES)
		_add_colored_mesh(wst, KIT.ball(1.0), Transform3D(Basis().scaled(Vector3(0.08, 0.14, 0.32)), Vector3(side * 0.06, 0.0, 0.04)), Color("5a4939"), Color("7f6b56"))
		KIT.put(w, wst.commit(), Vector3.ZERO, KIT.paint())
	return root

static func _low_ball() -> SphereMesh:
	var m := SphereMesh.new()
	m.radius = 1.0; m.height = 2.0; m.radial_segments = 8; m.rings = 4
	return m

static func _add_mesh_verbatim(st: SurfaceTool, m: Mesh, xf: Transform3D):
	var a := m.surface_get_arrays(0)
	var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var n: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
	var c: PackedColorArray = a[Mesh.ARRAY_COLOR]
	var nmat := xf.basis.inverse().transposed()
	if a[Mesh.ARRAY_INDEX]:
		for i in a[Mesh.ARRAY_INDEX]:
			st.set_color(c[i] if i < c.size() else Color.WHITE)
			st.set_normal((nmat * n[i]).normalized())
			st.add_vertex(xf * v[i])
	else:
		for i in v.size():
			st.set_color(c[i] if i < c.size() else Color.WHITE)
			st.set_normal((nmat * n[i]).normalized())
			st.add_vertex(xf * v[i])

static func _make_light_tree_mesh(kind: int, autumn: bool) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = 91 + kind * 7
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var lb := _low_ball()
	_add_colored_mesh(st, KIT.pillar(0.085, 0.5, 0.05, 8), Transform3D(), Color("7d5a42"), Color("9a7353"))
	var c: Color = (KIT.FALL if autumn else KIT.LEAF)[kind % 4]
	for i in 5:
		var a := TAU * i / 4.0 + rng.randf() * 0.5
		var low := i < 4
		var p := Vector3(cos(a) * 0.17, 0.53 + rng.randf() * 0.09, sin(a) * 0.17) if low else Vector3(0.0, 0.76, 0.0)
		var r := rng.randf_range(0.18, 0.22) if low else 0.24
		_add_colored_mesh(st, lb, Transform3D(Basis().scaled(Vector3(r, r * 0.86, r)), p), c.darkened(0.28), c.lightened(0.16))
	return st.commit()

static func _make_light_bush_mesh(kind: int) -> ArrayMesh:
	var c: Color = KIT.LEAF[kind % 4]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var lb := _low_ball()
	for p in [Vector3(-0.48, 0.34, 0.0), Vector3(0.48, 0.30, 0.10), Vector3(0.0, 0.48, -0.08)]:
		_add_colored_mesh(st, lb, Transform3D(Basis().scaled(Vector3(0.56, 0.50, 0.56)), p), c.darkened(0.30), c.lightened(0.12))
	return st.commit()

static func _make_rock_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var lb := _low_ball()
	_add_colored_mesh(st, lb, Transform3D(Basis().scaled(Vector3(0.95, 0.72, 0.88)), Vector3(0.0, 0.35, 0.0)), Color("6d675e"), Color("989083"))
	_add_colored_mesh(st, lb, Transform3D(Basis().scaled(Vector3(0.55, 0.45, 0.52)), Vector3(0.42, 0.24, 0.25)), Color("645f57"), Color("8b8478"))
	_add_colored_mesh(st, lb, Transform3D(Basis().scaled(Vector3(0.58, 0.22, 0.54)), Vector3(-0.08, 0.88, -0.05)), Color("5c8238"), Color("7aa649"))
	return st.commit()

static func _emit_up_tri(st: SurfaceTool, v0: Array, v1: Array, v2: Array):
	# Godot front-face winding is clockwise from front -> (p1 - p0).cross(p2 - p0) points INTO the surface (y < 0 for upward faces)
	var p0: Vector3 = v0[0]; var p1: Vector3 = v1[0]; var p2: Vector3 = v2[0]
	var c := (p1 - p0).cross(p2 - p0)
	if c.y > 0.0:
		var tmp := v1; v1 = v2; v2 = tmp
		c = -c
	var n := (-c).normalized()
	if n.length_squared() < 0.01: n = Vector3.UP
	for v in [v0, v1, v2]:
		st.set_color(v[1]); st.set_normal(n); st.add_vertex(v[0])

static func _make_log_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# Unit length along X (scaled by half_len * 2), radius 0.34
	_add_colored_mesh(st, KIT.pillar(0.32, 1.0, 0.30, 14), Transform3D(Basis(Vector3.FORWARD, PI * 0.5), Vector3(-0.5, 0.0, 0.0)), Color("613e28"), Color("875c3c"))
	for sx in [-0.49, 0.49]:
		_add_colored_mesh(st, KIT.pillar(0.24, 0.04, 0.24, 12), Transform3D(Basis(Vector3.FORWARD, PI * 0.5), Vector3(sx, 0.0, 0.0)), Color("caa574"), Color("dfc092"))
	_add_colored_mesh(st, KIT.ball(1.0), Transform3D(Basis().scaled(Vector3(0.18, 0.11, 0.16)), Vector3(0.12, 0.29, 0.0)), Color("5c8639"), Color("78a548"))
	return st.commit()

static func _make_ramp_mesh() -> ArrayMesh:
	# Unit width (X) x unit length (Z), rising toward -Z (downstream) up to y = 0.95!
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var b_xf := Transform3D(Basis.from_euler(Vector3(0.28, 0, 0)), Vector3(0.0, 0.46, 0.0))
	_add_colored_mesh(st, KIT.box(Vector3(1.0, 0.16, 1.05), 0.04), b_xf, Color("9a6a3f"), Color("c4925c"))
	# Bright honey/rust chevron stripes on top so players spot ramps instantly
	for k in 2:
		var cz := 0.22 - k * 0.42
		var cy := 0.38 + (0.22 - cz) * 0.30 + 0.09
		_add_colored_mesh(st, KIT.box(Vector3(0.76, 0.06, 0.16), 0.02), Transform3D(Basis.from_euler(Vector3(0.28, 0, 0)), Vector3(0.0, cy, cz)), KIT.HONEY, KIT.GOLD)
	# Floating pontoon drums underneath
	for sx in [-0.36, 0.36]:
		_add_colored_mesh(st, KIT.pillar(0.18, 0.86, 0.18, 12), Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3(sx, 0.16, -0.43)), KIT.RUST.darkened(0.1), KIT.RUST)
	return st.commit()

static func _make_hoop_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# Glowing golden ring facing the oncoming ducks (ring in XY plane -> rotate X by 90 deg)
	_add_colored_mesh(st, KIT.ring(1.0, 0.11), Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3.ZERO), Color(0.98, 0.80, 0.30, 0.25), Color(1.0, 0.92, 0.55, 0.25))
	# Decorative warm wood/rust trim bands at 4 quadrants
	for i in 4:
		var a := i * PI * 0.5
		_add_colored_mesh(st, KIT.ball(1.0), Transform3D(Basis().scaled(Vector3(0.16, 0.16, 0.16)), Vector3(cos(a), sin(a), 0.0)), KIT.RUST, KIT.HONEY)
	return st.commit()

static func _make_whirlpool_mesh() -> ArrayMesh:
	# Concentric frothy spiral arms sitting flush on the water
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for arm in 3:
		var a0 := TAU * arm / 3.0
		var steps := 14
		for i in steps:
			var t0 := float(i) / steps
			var t1 := float(i + 1) / steps
			var r0 := lerpf(0.18, 0.98, t0)
			var r1 := lerpf(0.18, 0.98, t1)
			var th0 := a0 + t0 * 3.8
			var th1 := a0 + t1 * 3.8
			var w0 := lerpf(0.06, 0.11, sin(t0 * PI))
			var w1 := lerpf(0.06, 0.11, sin(t1 * PI))
			var p0a := Vector3(cos(th0) * (r0 - w0), 0.0, sin(th0) * (r0 - w0))
			var p0b := Vector3(cos(th0) * (r0 + w0), 0.0, sin(th0) * (r0 + w0))
			var p1a := Vector3(cos(th1) * (r1 - w1), 0.0, sin(th1) * (r1 - w1))
			var p1b := Vector3(cos(th1) * (r1 + w1), 0.0, sin(th1) * (r1 + w1))
			var col := Color("dff7f3").lerp(Color("66b8b6"), t0 * 0.55)
			for tri in [[p0a, p0b, p1b], [p0a, p1b, p1a]]:
				for v in tri:
					st.set_color(col); st.set_normal(Vector3.UP); st.add_vertex(v)
	return st.commit()

static func _make_lily_pad_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var segs := 16
	# Notched round lily pad disc (missing 1 wedge!)
	for i in segs - 1:
		var a0 := 0.25 + (TAU - 0.5) * float(i) / (segs - 1)
		var a1 := 0.25 + (TAU - 0.5) * float(i + 1) / (segs - 1)
		var p0 := Vector3(0.0, 0.04, 0.0)
		var p1 := Vector3(cos(a0), 0.02, sin(a0))
		var p2 := Vector3(cos(a1), 0.02, sin(a1))
		for v in [p0, p1, p2]:
			st.set_color(Color("568d3e") if v == p0 else Color("6ea64b"))
			st.set_normal(Vector3.UP); st.add_vertex(v)
	# Cute pink lotus blossom on top!
	_add_colored_mesh(st, KIT.ball(1.0), Transform3D(Basis().scaled(Vector3(0.18, 0.12, 0.18)), Vector3(-0.22, 0.10, 0.15)), Color("e689a3"), Color("ffd4df"))
	return st.commit()

static func _make_bread_mesh() -> ArrayMesh:
	# Chunky rounded-top bread slice: golden crust + creamy crumb + tiny glow aura!
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var crust_lo := Color("a56328")
	var crust_hi := Color("c9823c")
	var crumb := Color("fbf0d6")
	# Outer crust
	_add_colored_mesh(st, KIT.box(Vector3(0.76, 0.18, 0.68), 0.07), Transform3D(Basis(), Vector3(0.0, 0.0, 0.08)), crust_lo, crust_hi)
	_add_colored_mesh(st, KIT.ball(1.0), Transform3D(Basis().scaled(Vector3(0.42, 0.11, 0.24)), Vector3(0.0, 0.0, -0.24)), crust_lo, crust_hi)
	# Creamy inner crumb (slightly thicker in Y so zero z-fighting!)
	_add_colored_mesh(st, KIT.box(Vector3(0.62, 0.21, 0.54), 0.05), Transform3D(Basis(), Vector3(0.0, 0.0, 0.08)), crumb, Color("fff9ea"))
	_add_colored_mesh(st, KIT.ball(1.0), Transform3D(Basis().scaled(Vector3(0.34, 0.125, 0.18)), Vector3(0.0, 0.0, -0.22)), crumb, Color("fff9ea"))
	# Bright glowing halo ring underneath so bread pops cleanly against water!
	_add_colored_mesh(st, KIT.ring(0.58, 0.045), Transform3D(Basis().scaled(Vector3(1.0, 0.35, 1.0)), Vector3(0.0, -0.05, 0.0)), Color(1.0, 0.88, 0.45, 0.25), Color(1.0, 0.94, 0.60, 0.25))
	return st.commit()

static func _make_reed_clump_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var stalks := [
		[Vector3(-0.22, 0.0, 0.10), 1.45, 0.12, -0.08, true],
		[Vector3( 0.04, 0.0, -0.14), 1.75, -0.08, 0.10, true],
		[Vector3( 0.24, 0.0, 0.16), 1.30, 0.06, 0.14, false],
		[Vector3(-0.08, 0.0, 0.24), 1.55, -0.12, -0.05, true],
		[Vector3( 0.16, 0.0, -0.02), 1.20, 0.15, -0.12, false],
	]
	for sk in stalks:
		var p: Vector3 = sk[0]
		var h: float = sk[1]
		var b := Basis.from_euler(Vector3(sk[2], 0.0, sk[3]))
		_add_colored_mesh(st, KIT.pillar(0.032, h, 0.015, 6), Transform3D(b, p), Color("4f7c34"), Color("78a645"))
		if sk[4]:
			var tip := p + b * Vector3(0.0, h * 0.78, 0.0)
			_add_colored_mesh(st, KIT.pillar(0.062, 0.28, 0.055, 8), Transform3D(b, tip), Color("5b3a24"), Color("744b2f"))
	return st.commit()

static func _add_colored_mesh(st: SurfaceTool, m: Mesh, xf: Transform3D, low: Color, high: Color):
	var a := m.surface_get_arrays(0)
	var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var n: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
	var box := m.get_aabb()
	var sy := maxf(0.001, box.size.y)
	var nmat := xf.basis.inverse().transposed()
	for i in a[Mesh.ARRAY_INDEX]:
		var k := clampf((v[i].y - box.position.y) / sy, 0.0, 1.0)
		st.set_color(low.lerp(high, k))
		st.set_normal((nmat * n[i]).normalized())
		st.add_vertex(xf * v[i])
