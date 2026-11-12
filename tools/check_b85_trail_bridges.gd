extends SceneTree
# SRS-CHECK: fixture - extended by check_b87_racing_motion, check_b87_racing_city (and archive/check_b85_racing_world)
# b93: FIXTURE ONLY (Clock / Host / Party stubs and _probe) for check_b85_racing_world, check_b87_racing_motion and
# check_b87_racing_city. Its own Trail Sprint sweep drove greenville_events.gd / greenville_routes.gd (deleted with the
# unreachable trail_sprint kind) and lives in tools/archive/check_b85_trail_bridges_legacy.gd.
# Genuine city collision survey. User data must be isolated; no res:// writes.
class Clock extends Node:
	signal changed
	var hour := 12.0
class Host extends Node3D:
	var env: Node
	var wj: Dictionary = {}
class Party extends Node3D:
	var main: Node
	var state: Dictionary = {"kind":"trail_sprint","round":1,"roster":{},"course":"unity"}
	func _ground(xz: Vector2) -> Vector3:
		var w: Node = main.get_node("World")
		return Vector3(xz.x,w.ground_y(xz,true)+1.2,xz.y)
var world: Node
var host: Host
var focus_actor: Node3D
var report := {"samples":[],"bad":[],"starts":[],"bridges":[],"complete":false}
var output := "user://trail-bridges.json"
func _initialize(): call_deferred("run")
func _name(hit: Dictionary) -> String:
	return str(hit.collider.get_path()) if hit.get("collider") is Node else "?"
func _probe(at: Vector3, side := 0.0) -> Dictionary:
	var space := host.get_world_3d().direct_space_state
	var floor_query := PhysicsRayQueryParameters3D.create(at+Vector3.UP*.8,at-Vector3.UP*2.0,1)
	floor_query.hit_back_faces = true
	var floor_hit := space.intersect_ray(floor_query)
	var foot := at
	if not floor_hit.is_empty(): foot.y=floor_hit.position.y+.035
	var shape := CapsuleShape3D.new();shape.radius=.38;shape.height=1.8
	var q := PhysicsShapeQueryParameters3D.new();q.shape=shape;q.collision_mask=1
	q.transform=Transform3D(Basis.IDENTITY,foot+Vector3.UP*.925)
	var hits := space.intersect_shape(q,12)
	var floor_contacts: Array=[]
	if not hits.is_empty():
		var rest: Dictionary=space.get_rest_info(q)
		if hits.all(func(h):return str(h.collider.name)=="SupportedTrailDeck") and rest.get("normal",Vector3.ZERO).y>.9:
			floor_contacts=hits.map(_name);hits=[]
	return {"at":[at.x,at.y,at.z],"side":side,"floor":not floor_hit.is_empty(),"floor_y":foot.y,"floor_name":_name(floor_hit),"hits":hits.map(_name),"floor_contacts":floor_contacts}
func run():
	print("TRAIL85 fixture only since b93: run check_b87_racing_motion / check_b87_racing_city");quit(2)
