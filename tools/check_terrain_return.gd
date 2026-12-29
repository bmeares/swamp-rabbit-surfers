extends SceneTree
## Stream Falls Park out of memory, visit Paris Mountain, then return to
## the rocks under Liberty Bridge. Both streaming paths must restore the cut
## and keep the control bits of the rest of the riverbank unchanged.
const FALLS := Vector2(0.,95.6)
const SUMMIT := Vector2(714.4,-11130.2)
const LEDGE := Vector3(-11.,-12.1,98.)
class CollisionLog extends Logger:
	var invalid := false
	func _log_error(_f: String, _file: String, _line: int, code: String, reason: String, _e: bool, _t: int, _bt: Array[ScriptBacktrace]) -> void:
		if "min_height > max_height" in code or "min_height > max_height" in reason:
			invalid = true

var failed := 0
var checks := 0

func _initialize():
	run.call_deferred()

func verify(condition: bool, why: String):
	checks += 1
	if not condition:
		failed += 1
		push_error(why)

func frames(count := 4):
	for i in count:
		await physics_frame

# Cut cells keep solid ground far down (terrain.gd SUNK_Y): nothing of it near the old surface.
func solid(at: Vector3) -> bool:
	var hit := root.world_3d.direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(at.x,60.,at.z),Vector3(at.x,-60.,at.z)))
	return not hit.is_empty()

func run():
	if not ClassDB.class_exists("Terrain3D"):
		print("TERRAIN RETURN requires the desktop Terrain3D extension")
		quit(1)
		return
	var logged := CollisionLog.new()
	OS.add_logger(logged)
	for size in [810.,2050.]:
		var ground = load("res://world/terrain.gd").new(true)
		ground.radius = size
		ground.focus0 = FALLS
		root.add_child(ground)
		var terrain = ground.t3d
		print("TERRAIN RETURN slots=", ground._slots, " radius=",size)
		await frames()
		var at := Transform3D(Basis(Vector3.UP, deg_to_rad(-188.)),Vector3(FALLS.x,0,FALLS.y))
		ground.hole(at,Vector2(62.,40.))
		var before := {}
		for k in ground._hole_offsets:
			before[k] = terrain.data.get_region(k).get_control_map().get_data()
		verify(before.size()==2,"expected the gorge to straddle two riverbanks")
		verify(ground.opened(LEDGE.x,LEDGE.z) and not solid(LEDGE),"first cut is open at the bottom of the rope")
		for point in [SUMMIT,Vector2(800.,-9750.),FALLS]:
			print("TERRAIN RETURN at ",point," old ",terrain.get_snapped_position())
			ground.cam.position = Vector3(point.x,0,point.y)
			ground.stream(point)
			await frames(8)
			var over := Vector3(point.x,ground.height(point.x, point.y),point.y)
			if point!=FALLS:
				verify(not ground._active_regions.has(Vector2i(-1,0)),"west bank was released")
				verify(not ground.opened(over.x,over.z),"mountain heightmap is solid")
				var ray := PhysicsRayQueryParameters3D.create(over+Vector3.UP*8.,over+Vector3.DOWN*8.)
				var hit := root.world_3d.direct_space_state.intersect_ray(ray)
				verify(not hit.is_empty() and absf(hit.position.y-over.y)<1.1,"mountain collision follows the camera")
		for k in before:
			var restored: PackedByteArray = terrain.data.get_region(k).get_control_map().get_data()
			verify(before[k]==restored,"control image restored exactly in region %s" % [k])
		verify(ground.opened(LEDGE.x,LEDGE.z) and not solid(LEDGE),"no invisible terrain inside the rocks on return")
		verify(not ground.opened(LEDGE.x+100.,LEDGE.z),"untouched shore remains solid")
		if ground._slots and size == 2050.:
			# Change course twice before a budgeted swap can run. With a
			# 2050 m radius the eastward move queues a drop of the west
			# landing. The next teleport must cancel it before flushing.
			ground.stream(Vector2(800.,96.))
			var west := Vector2(-2400.25,420.25)
			ground.cam.position = Vector3(west.x,0.,west.y)
			ground.stream(west)
			await frames(3)
			var landing := Vector3(west.x,ground.height(west.x,west.y),west.y)
			var query := PhysicsRayQueryParameters3D.create(landing + Vector3.UP * 8.,landing + Vector3.DOWN * 8.)
			var result := root.world_3d.direct_space_state.intersect_ray(query)
			verify(ground._active_regions.has(Vector2i(-3,0)), "reversing course keeps the landing region loaded")
			verify(result.get("collider") == terrain and absf(result.position.y - landing.y) < 1.1,
				"collision matches the ground after reversing course")
		ground.queue_free()
		await frames()
	OS.remove_logger(logged)
	verify(not logged.invalid,"collision never read an empty terrain slot")
	print("TERRAIN RETURN checks=",checks," failed=",failed)
	quit(1 if failed else 0)
