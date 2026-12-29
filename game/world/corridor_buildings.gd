extends RefCounted
## Extra survey shells. Run in the cached span after houses and halls have
## claimed their actual sites. No extra emitters, scene nodes or RNG draws.
const DATA := "res://data/corridor_buildings.bin"

static func _occupied(w, ring: PackedVector2Array, bounds: Rect2) -> bool:
	# Offline exclusions cover fixed sites. Final kit roofs, porches,
	# landmark reservations and any later additions can extend beyond them.
	var first: Vector2i = w._gcell(bounds.position)
	var last: Vector2i = w._gcell(bounds.end)
	for x in range(first.x, last.x + 1):
		for z in range(first.y, last.y + 1):
			var cell := Vector2i(x, z)
			for index: Dictionary in [w.bld_grid, w._keep_grid]:
				for other: PackedVector2Array in index.get(cell, []):
					if bounds.intersects(w._surface_bounds(other), true) and not Geometry2D.intersect_polygons(ring, other).is_empty():
						return true
	return false

static func install(w):
	var data := FileAccess.get_file_as_bytes(DATA)
	if data.size() < 8 or data.slice(0, 4).get_string_from_ascii() != "GCB1":
		push_error("Missing or invalid corridor building survey")
		return
	var count := data.decode_u32(4)
	var offset := 8
	var accepted := 0
	for i in count:
		if offset + 16 > data.size():
			push_error("Short corridor survey header")
			return
		var size := data.decode_u32(offset)
		if size < 3 or offset + 16 + size * 8 > data.size():
			push_error("Short corridor survey ring")
			return
		var height := data.decode_float(offset + 4)
		var seed := data.decode_float(offset + 8)
		var wall := Color8(data[offset+12], data[offset+13], data[offset+14], data[offset+15])
		offset += 16
		var ring := PackedVector2Array()
		ring.resize(size)
		for j in size:
			ring[j] = Vector2(data.decode_float(offset), data.decode_float(offset + 4))
			offset += 8
		if _occupied(w, ring, w._surface_bounds(ring)):
			continue
		var tile: Vector2i = w._tkey(w._centroid(ring))
		if not w._bspecs.has(tile):
			w._bspecs[tile] = []
			w._defer(tile, w._boxes_emit.bind(tile))
		w._bspecs[tile].append([ring, height, wall, seed])
		w._index_poly(ring)
		if w._area(ring) >= 6000.0:
			w.corridor_large[ring] = true
		accepted += 1
	w.stats.corridor_buildings = accepted
	w.stats.corridor_reserved = count - accepted
