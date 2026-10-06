extends RefCounted
# b37 MOVE: tree crowns have no colliders (street trees and the streamed aerial forest are MultiMesh cells), so cameras
# ask this instead. world.tree_spots / tree_species list every built tree; a crown is an ellipse from 0.28 h to h above
# the foot with radius ~0.36 h (pines 0.22 h); h = the mesh height x1.15 for the planting scale.
#   is_in_canopy(pos)             the point is inside a crown (plus CROWN_PAD)
#   occluded_by_canopy(from, to)  the segment passes through a crown (sampled every ~0.6 m)
# Both take an optional world node (default /root/Main/World) and are false when no world / trees are loaded.
const CROWN_PAD := 0.8

static func world() -> Node:
	var ml := Engine.get_main_loop()
	var root: Node = (ml as SceneTree).root if ml is SceneTree else null
	return root.get_node_or_null("Main/World") if root else null

static func _hit(wn: Node, at: Vector3, pad: float) -> bool:
	var xz := Vector2(at.x, at.z)
	var terrain = wn.get("terrain")
	for i in wn.trees_near(xz, 11.0):
		var tp: Vector2 = wn.tree_spots[i]
		var id: String = wn.tree_species[i] if i < wn.tree_species.size() else "willow_oak_medium"
		var meta: Dictionary = wn._tree_meta().get(id, {})
		var h: float = float(meta.get("height_m", wn._tt_h.get(id, 12.0))) * 1.25
		var cr: float = float(meta.get("crown_radius_m", h * 0.3)) * 1.25 + pad
		if tp.distance_to(xz) >= cr:
			continue
		var foot: float = terrain.height(tp.x, tp.y) if terrain and terrain.has_method("height") else at.y - 2.0
		if at.y > foot + h * 0.28 - 0.3 and at.y < foot + h + 0.5:
			return true
	return false

static func is_in_canopy(pos: Vector3, wn: Node = null) -> bool:
	wn = wn if wn else world()
	if wn == null or not wn.has_method("trees_near") or wn.tree_spots.is_empty():
		return false
	return _hit(wn, pos, CROWN_PAD)

static func occluded_by_canopy(from: Vector3, to: Vector3, wn: Node = null) -> bool:
	wn = wn if wn else world()
	if wn == null or not wn.has_method("trees_near") or wn.tree_spots.is_empty():
		return false
	var n := maxi(1, int(from.distance_to(to) / 0.6))
	for i in range(0, n + 1):
		if _hit(wn, from.lerp(to, float(i) / n), 0.0):  # through a crown's body (no pad on the sight line)
			return true
	return false
