# Bounded terrain patch proof: one real 12 m pad, one batched region body.
extends SceneTree

func _initialize():
	var terrain = load("res://world/terrain.gd").new()
	var p := Vector2(3000.0, 3000.0)
	terrain.focus0 = p
	terrain.radius = 1400.0
	root.add_child(terrain)
	await process_frame
	var poly := PackedVector2Array([
		p + Vector2(-6, -6), p + Vector2(6, -6),
		p + Vector2(6, 6), p + Vector2(-6, 6)])
	var hi := -INF
	for zi in range(-8, 9):
		for xi in range(-8, 9):
			hi = maxf(hi, terrain.height(p.x + xi, p.y + zi))
	var pad_y := hi + 0.25
	var protected := {}
	for q in [p + Vector2(10, 0), p + Vector2(-10, 0),
			p + Vector2(0, 10), p + Vector2(0, -10)]:
		protected[q] = terrain.height(q.x, q.y)
	terrain.install_foundation_patches([{"polygon": poly, "pad_y": pad_y, "apron_m": 1.5}])
	terrain.stream(p + Vector2(65, 0))
	for i in 12:
		await physics_frame
	var max_delta := 0.0
	var checked := 0
	var patch_hits := 0
	var failures := []
	for zi in range(-8, 9):
		for xi in range(-8, 9):
			var q := p + Vector2(xi, zi)
			var expected: float = terrain.height(q.x, q.y)
			var hit: Dictionary = root.get_world_3d().direct_space_state.intersect_ray(
				PhysicsRayQueryParameters3D.create(Vector3(q.x, expected + 10, q.y),
					Vector3(q.x, expected - 10, q.y)))
			checked += 1
			if hit.is_empty():
				failures.append({"at": q, "issue": "missing"})
				continue
			var delta := absf(float(hit.position.y) - expected)
			max_delta = maxf(max_delta, delta)
			if str(hit.collider.get_path()).contains("foundation_collision"):
				patch_hits += 1
			if delta > 0.05:
				failures.append({"at": q, "delta": delta, "collider": str(hit.collider.get_path())})
	var max_protected_change := 0.0
	for q in protected:
		max_protected_change = maxf(max_protected_change, absf(terrain.height(q.x, q.y) - protected[q]))
	var bodies: int = terrain._foundation_nodes.size()
	print("FOUNDATION_PATCH checked=%d patch_hits=%d bodies=%d max_contact_delta_m=%.5f max_protected_change_m=%.5f failures=%s" % [
		checked, patch_hits, bodies, max_delta, max_protected_change, failures.slice(0, 8)])
	if failures.is_empty() and patch_hits > 0 and bodies == 1 and max_protected_change == 0.0:
		print("FOUNDATION_PATCH PASS")
		quit(0)
	else:
		print("FOUNDATION_PATCH FAIL")
		quit(1)
