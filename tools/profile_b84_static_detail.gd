extends SceneTree
# Read-only split of the authored work after the general city build cache.
class Host:
	extends Node3D
	var env: Node
	var wj: Dictionary = {}
func _initialize(): call_deferred("run")
func run():
	var host:=Host.new();root.add_child(host)
	var world: Node=load("res://../tools/profile_b84_static_world.gd").new();world.async_boot=true;world.force_quality="Ultra"
	world.world_json=JSON.parse_string(FileAccess.get_file_as_string("res://data/world.json"))
	world.stream_focus=Vector2(-1152,-576);host.add_child(world)
	await world.build();world.set_process(false)
	print("STATIC_DETAIL_SPLIT ",JSON.stringify({"split_ms":world.split,"stages_ms":world.stats.ms}))
	host.free();await process_frame;quit()
