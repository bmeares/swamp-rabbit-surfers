extends RefCounted
# 30 s of real streaming: the rider is carried round a 4.7 km loop (Falls Park → Main St → Court Square → downtown →
# out west and north to McHan St → east to Cleveland Park → back) at ~160 m/s, a streaming stress; the world keeps streaming with physics, traffic, crowd,
# wildlife and the clock running. No script error (the runner counts them), frames keep coming, the rider stays
# above ground and the place round the rider finishes loading once it stops.

const ROUTE := [Vector2(-40, 49), Vector2(36, -210), Vector2(116, -326), Vector2(-108, -151), Vector2(-700, 300), Vector2(-321, 905), Vector2(400, 300), Vector2(900, -150), Vector2(-40, 49)]
const SECONDS := 30.0

func run(s) -> void:
	var host: Node = s.host
	var w: Node = s.w
	var p: Node3D = host.me()
	host.lifestyle.director.set_process(true)
	var total := 0.0
	for i in range(1, ROUTE.size()): total += ROUTE[i - 1].distance_to(ROUTE[i])
	var speed := total / SECONDS
	var t0 := Time.get_ticks_msec()
	var frames := 0
	var below := 0
	var at := ROUTE[0]
	while Time.get_ticks_msec() - t0 < int(SECONDS * 1000.0):
		var d := speed * (Time.get_ticks_msec() - t0) / 1000.0
		var i := 1
		while i < ROUTE.size() - 1 and d > ROUTE[i - 1].distance_to(ROUTE[i]):
			d -= ROUTE[i - 1].distance_to(ROUTE[i])
			i += 1
		at = ROUTE[i - 1].lerp(ROUTE[i], clampf(d / maxf(ROUTE[i - 1].distance_to(ROUTE[i]), 0.01), 0.0, 1.0))
		var g: Vector3 = host.ground(at, false, true, p.global_position.y)  # b41: the surface nearest the rider (a deck overhead is not "the ground" under the SRT)
		if frames % 10 == 0 and p.global_position.y < g.y - 3.0:
			below += 1
			s.note("under the ground at %s: rider y %.1f, ground %.1f" % [at, p.global_position.y, g.y])
		p.global_position = g + Vector3.UP * 0.3
		p.velocity = Vector3.ZERO
		frames += 1
		await s.process_frame
	var fps := frames / SECONDS
	s.note("%.0f m in %.0f s, %d frames (%.1f fps headless)" % [total, SECONDS, frames, fps])
	s.check(frames > SECONDS * 3, "frames keep coming while streaming (%d in %.0f s)" % [frames, SECONDS])
	s.check(below == 0, "the rider never ended up under the ground (%d samples)" % below)
	var t1 := Time.get_ticks_msec()
	var loaded: bool = await s.until(func(): return w.ring_progress(at, 100.0, false) >= 1.0, 20.0)
	if not loaded:
		var current: Dictionary = w.get("_cur")
		s.note("unfinished stream: queued=%d, current=%s, item=%d/%d, urgent=%d" % [w.get("_queue").size(), current.get("k", Vector2i.ZERO), current.get("i", 0), current.get("items", []).size(), w.get("_hurry_left")])
	s.check(loaded, "the place round the rider finishes loading after the ride (%.0f %%, %.1f s)" % [100.0 * w.ring_progress(at, 100.0, false), (Time.get_ticks_msec() - t1) / 1000.0])
	host.lifestyle.director.set_process(false)
