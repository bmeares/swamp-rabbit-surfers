extends RefCounted
## Residential shade trees. Keep the planted trunk, and use the largest
## deciduous crown class in the SC aerial to distinguish canopy from understory.
## The forest worker reads only the finished road, building and keep grids.

const MEDIUM_RADIUS := 5.0
const LARGE_YARD := (2 << 3) | (2 << 1) # developed, large, evergreen bit clear

static func mature_verge(profile: Dictionary) -> bool:
	var canopy: Dictionary = profile.get("canopy", {})
	return canopy.get("density") == "high" and canopy.get("age") == "mature"

# A verge planting suppresses a nearby aerial tree via _near_inv. Reduced
# density also skips half the peaks. In that case allow a match within a
# medium oak crown, but never count a peak the forest could still draw.
static func displaced_peak(w, p: Vector2) -> bool:
	var low: bool = w.density < 1.0
	var pad: Vector2 = Vector2.ONE * (MEDIUM_RADIUS if low else w.INV_CLEAR)
	var limit := pow(w.INV_CLEAR * 256.0, 2)
	var skipped_limit := pow(MEDIUM_RADIUS * 256.0, 2)
	var lo: Vector2i = w._tkey(p - pad)
	var hi: Vector2i = w._tkey(p + pad)
	var buf: PackedByteArray = w._ta_buf
	for x in range(lo.x, hi.x + 1):
		for z in range(lo.y, hi.y + 1):
			var tile := Vector2i(x, z)
			var records: Vector2i = w._ta.get(tile, Vector2i.ZERO)
			var local: Vector2 = (p - Vector2(tile) * w.TILE) * 256.0
			for i in records.y:
				var o := (records.x + i) * 5
				var attr := buf[o + 4]
				if (attr & 7) != 4: continue # size 2, evergreen bit clear
				var q := Vector2(buf.decode_u16(o), buf.decode_u16(o + 2))
				var skipped: bool = low and (attr >> 5) % w.TREE_LOW_KEEP != 0
				if local.distance_squared_to(q) < (skipped_limit if skipped else limit):
					return true
	return false

static func beside_homes(w, p: Vector2) -> bool:
	# _cw_add indexes through 8 m past the curb. Only the outer portion
	# of that band has offline aerial points (>= 3.2 m beyond the curb).
	for seg in w._cws(w._gcell(p)):
		if seg[3] != "roads_residential": continue
		var gap: float = p.distance_to(Geometry2D.get_closest_point_to_segment(p, seg[0], seg[1])) - seg[2]
		if gap >= 3.2 and gap <= 8.0: return true
	return false

static func oak_fits(w, p: Vector2, scale: float) -> bool:
	# Near and mid tiers use the medium oak scaled to 20/13.6 m.
	# Its outermost 5 m ring plus 12% shader variation reaches 8.24 m.
	# Include a sway allowance and check both surveyed and final kit roofs.
	var radius := 8.25 * scale + 0.5
	var lo: Vector2i = w._gcell(p - Vector2.ONE * radius)
	var hi: Vector2i = w._gcell(p + Vector2.ONE * radius)
	for x in range(lo.x, hi.x + 1):
		for z in range(lo.y, hi.y + 1):
			var cell := Vector2i(x, z)
			for rings: Array in [w.bld_grid.get(cell, []), w._keep_rings(cell)]:
				for ring: PackedVector2Array in rings:
					if not w._surface_bounds(ring).grow(radius).has_point(p): continue
					if Geometry2D.is_point_in_polygon(p, ring): return false
					for i in ring.size():
						var q := Geometry2D.get_closest_point_to_segment(p, ring[i - 1], ring[i])
						if p.distance_squared_to(q) < radius * radius: return false
	return true
