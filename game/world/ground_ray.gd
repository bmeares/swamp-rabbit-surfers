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

static func intersect(space: PhysicsDirectSpaceState3D, query: PhysicsRayQueryParameters3D) -> Dictionary:
	if not query.from.is_finite() or not query.to.is_finite() or query.from.distance_squared_to(query.to) < 0.000001:
		return {}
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
