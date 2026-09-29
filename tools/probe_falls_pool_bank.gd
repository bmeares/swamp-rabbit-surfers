# Falls core: is there water (swim.gd pool volume = the core's `water` mesh extents) over DRY ground? Samples the lower pool
# and the reach above it on a 0.5 m grid in the core's local frame (identity transform): ground = ray on the core terrain
# collider, water = swim.water_at. Reports cells where the ground stands above the water surface but the rider would swim.
# Run: gd --headless --path game --script res://../tools/probe_falls_pool_bank.gd
extends SceneTree
func _initialize() -> void:
	call_deferred("_run")
func _run() -> void:
	var model: Node3D = load("res://assets/v3/falls_core.glb").instantiate()
	root.add_child(model)
	var swim: Node = load("res://interact/swim.gd").new()
	swim._has_falls = true
	swim._falls = Transform3D.IDENTITY
	swim._load_pool_profile()
	await physics_frame
	await physics_frame
	var wet := 0
	var dry_wet := 0
	var dry_edge := 0  # dry ground within 2.5 m of the pool volume's edge = the bank problem (interior = granite ledges / islands)
	var worst := 0.0
	var worst_at := Vector2.ZERO
	var shown := 0
	var space := root.get_world_3d().direct_space_state
	var skip: Array[RID] = []  # the hop-stone boulders are meant to be stood on; this probe is about the bank ground
	for r in model.find_children("rock_*", "StaticBody3D", true, false):
		skip.append((r as StaticBody3D).get_rid())
	for zi in range(-78, 60):
		for xi in range(-120, 121):
			var p := Vector2(xi * 0.5, zi * 0.5)
			var w: Dictionary = swim.water_at(p)
			if w.kind != "pool" or w.depth <= 0.001:
				continue
			wet += 1
			var q := PhysicsRayQueryParameters3D.create(Vector3(p.x, 40, p.y), Vector3(p.x, -40, p.y))
			q.exclude = skip
			var hit := space.intersect_ray(q)
			if hit.is_empty():
				continue
			var above: float = hit.position.y - float(w.surface)
			if above > 0.05:
				dry_wet += 1
				var sl: Vector4 = swim._pool_slice(Vector3(p.x, 0.0, p.y))
				if minf(p.x - sl.z, sl.w - p.x) < 2.5:
					dry_edge += 1
					print("  EDGE_DRY local ", p, " over ", snappedf(above, 0.02))
				if above > worst:
					worst = above
					worst_at = p
				if shown < 5 and above > 0.3:
					shown += 1
					print("  DRY_BUT_SWIMMING local ", p, " ground over water ", snappedf(above, 0.01), " depth ", snappedf(float(w.depth), 0.01))
	print("FALLS_POOL_BANK wet_cells=%d dry_but_swimming=%d dry_at_bank_edge=%d worst_over=%.2f at %s" % [wet, dry_wet, dry_edge, worst, str(worst_at)])
	quit(int(dry_edge > 0))
