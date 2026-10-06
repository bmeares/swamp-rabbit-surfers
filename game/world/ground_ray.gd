# GodotPhysics 4.7.2 can miss vertical rays through a HeightMapShape3D even
# where bodies rest on it. Retry a missed ground query 1 cm off the same XZ;
# the original query's mask, exclusions and back-face setting are preserved.
extends RefCounted

const RETRY_OFFSET := Vector3(0.01, 0.0, 0.01)
static var _profile_count := 0

static func _profile(query: PhysicsRayQueryParameters3D, hit: Dictionary, pass_name: String) -> void:
	if "--profile-ground" not in OS.get_cmdline_user_args() or _profile_count >= 128:
		return
	_profile_count += 1
	print("GROUND_RAY_RESULT pass=%s from=%s to=%s owner=%s shape=%s face=%s hit=%s" % [
		pass_name, query.from, query.to,
		str(hit.collider.get_path()) if hit.get("collider") is Node else "none",
		hit.get("shape", -1), hit.get("face_index", -1), hit.get("position", "none")])

# b36: Terrain3D writes the Falls gorge hole into its collision heightmap as NaN, and every ray across it warns
# "Vector3 cannot be normalized". Near a hole the ray skips the terrain body (the gorge has its own colliders).
static func intersect(space: PhysicsDirectSpaceState3D, query: PhysicsRayQueryParameters3D) -> Dictionary:
	if not query.from.is_finite() or not query.to.is_finite() or query.from.distance_squared_to(query.to) < 0.000001:
		return {}
	var old_ex: Array[RID] = query.exclude
	var tl := Engine.get_main_loop()
	var mn: Node = (tl as SceneTree).root.get_node_or_null("Main/World") if tl is SceneTree else null
	var hr := RID()
	if mn != null:
		hr = preload("res://camera/passive_cam.gd").hole_terrain_rid(mn.get("terrain"), query.from, query.to)
	if hr.is_valid():
		var ex: Array[RID] = old_ex.duplicate()
		ex.append(hr)
		query.exclude = ex
	var out := _intersect(space, query)
	if hr.is_valid():
		query.exclude = old_ex
	return out

static func _intersect(space: PhysicsDirectSpaceState3D, query: PhysicsRayQueryParameters3D) -> Dictionary:
	var hit: Dictionary = space.intersect_ray(query)
	_profile(query, hit, "vertical")
	if not hit.is_empty() or absf(query.from.x - query.to.x) > 0.00001 or absf(query.from.z - query.to.z) > 0.00001:
		return hit
	query.from += RETRY_OFFSET
	query.to += RETRY_OFFSET
	hit = space.intersect_ray(query)
	_profile(query, hit, "retry")
	query.from -= RETRY_OFFSET
	query.to -= RETRY_OFFSET
	return hit
