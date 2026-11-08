extends Node
# Auto split-screen uses the city's existing tree LODs and combined far cards.
# Geometry, collision, streaming and player rigs remain shared and unchanged.
# This runtime policy deliberately lives outside the geometry/cache builders.
const FAR_TREES := 320.0
const FAR_OVERLAP := 100.0 # 128 m near cells and 256 m far tiles have different centres.
const DETAIL_SCALE := 0.5
var environment: Node
var enabled := false
var tracked: Dictionary = {} # instance id -> weak node + original visual ranges
var _poll := 0.0
var _world: WeakRef
var metrics := {"enabled":false,"changed":0,"far_batches":0,"local_views":1}

func _ready():
	environment = get_parent()
	get_tree().node_added.connect(_node_added)
	get_tree().node_removed.connect(_node_removed)

func _exit_tree():
	_restore()

func eligible() -> bool:
	var main := environment.get_parent() if is_instance_valid(environment) else null
	if main == null or main.get("party_session") != true or environment.get("render_resolution") != "Auto": return false
	if environment.get("quality") not in ["High", "Ultra"]: return false
	var coop: Node = main.get("coop")
	if coop == null or coop.effective_shared(): return false
	metrics.local_views = main.local_riders().size()
	return int(metrics.local_views) >= 3

func _process(dt: float):
	_poll -= dt
	if _poll <= 0.0:
		_poll = 0.25
		refresh()

func refresh():
	var want := eligible()
	var main := environment.get_parent() if is_instance_valid(environment) else null
	var world: Node = main.get_node_or_null("World") if main else null
	var previous: Node = _world.get_ref() if _world else null
	if want == enabled and world == previous: return
	_restore()
	enabled = want and world != null
	metrics.enabled = enabled
	_world = weakref(world) if world else null
	if not enabled: return
	for visual: Node in world.find_children("*", "MultiMeshInstance3D", true, false):
		_apply(visual)
	print("PARTY_RENDER_AUTO views=", metrics.local_views, " tree_detail=", DETAIL_SCALE, " combined_cards_m=", FAR_TREES)

func _node_added(node: Node):
	if not enabled or not node is MultiMeshInstance3D: return
	var world: Node = _world.get_ref() if _world else null
	if is_instance_valid(world) and world.is_ancestor_of(node): _apply(node)

func _node_removed(node: Node):
	tracked.erase(node.get_instance_id())

func _apply(visual: MultiMeshInstance3D):
	if tracked.has(visual.get_instance_id()): return
	var label := str(visual.name)
	if not label.begins_with("nature_"): return
	# Far field's combined family arrays already represent the same trees.
	# Change their handover metadata too so a later tile-ready notification
	# cannot accidentally put the distant layer back at the old threshold.
	var combined := visual.has_meta("tree_begin")
	var family := label.rsplit("_", true, 2)[0]
	var tree := combined or family.ends_with("_mid") or family.ends_with("_card") or family.ends_with("_shadow") or family.ends_with("_young") or family.ends_with("_medium") or family.ends_with("_mature")
	if not tree: return
	var original := {"node":weakref(visual), "begin":visual.visibility_range_begin, "end":visual.visibility_range_end,
		"begin_margin":visual.visibility_range_begin_margin, "end_margin":visual.visibility_range_end_margin,
		"combined":combined}
	if combined: original.tree_begin = visual.get_meta("tree_begin")
	tracked[visual.get_instance_id()] = original
	if combined:
		visual.set_meta("tree_begin", minf(float(original.tree_begin), FAR_TREES))
		if visual.visibility_range_begin > 0.0: visual.visibility_range_begin = minf(visual.visibility_range_begin, FAR_TREES)
		metrics.far_batches += 1
	else:
		visual.visibility_range_begin *= DETAIL_SCALE
		visual.visibility_range_end = FAR_TREES + FAR_OVERLAP if family.ends_with("_far_card") else visual.visibility_range_end * DETAIL_SCALE
		visual.visibility_range_begin_margin *= DETAIL_SCALE
		visual.visibility_range_end_margin *= DETAIL_SCALE
	metrics.changed += 1

func _restore():
	for state: Dictionary in tracked.values():
		var visual: MultiMeshInstance3D = state.node.get_ref()
		if not is_instance_valid(visual): continue
		visual.visibility_range_begin = state.begin
		visual.visibility_range_end = state.end
		visual.visibility_range_begin_margin = state.begin_margin
		visual.visibility_range_end_margin = state.end_margin
		if state.combined: visual.set_meta("tree_begin", state.tree_begin)
	tracked.clear()
	var world: Node = _world.get_ref() if _world else null
	if is_instance_valid(world) and is_instance_valid(world.get("far_field")):
		var far: Node = world.far_field
		for key in far.nodes: far._apply_state(key, far.nodes[key])
	enabled = false
