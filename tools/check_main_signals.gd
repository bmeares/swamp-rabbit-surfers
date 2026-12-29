# Main St cantilever signals (world_builder._main_signal_*) and parked cars (_parked_cars): for every placed assembly the pole stands off the carriageway,
# the mast-arm tip and the signal head (local +X 5.45 m) are over the carriageway (on_road / _on_street), and the head's
# face (local -Z) points back along the approach, toward the traffic it serves (the pole is on that traffic's right kerb).
# Parked cars: ~90% of Main St's motor bays filled (two in six are for foot traffic), no two cars overlap (SAT), none on a travel lane, lot cars off buildings.
# Run: godot --headless --path game -s ../tools/check_main_signals.gd
extends SceneTree

func _initialize():
	var w: Node3D = load("res://world/world_builder.gd").new()
	root.add_child(w)
	w._bc_late_step(1e9)
	await process_frame
	var n := 0
	var tip_on := 0
	var tip_street := 0
	var pole_off := 0
	var facing_ok := 0
	var old_on := 0
	var wrong := []
	var seen := {}
	for k in w._main_signal_specs:
		for spec: Array in w._main_signal_specs[k]:
			var xf: Transform3D = spec[0]
			n += 1
			var pole := Vector2(xf.origin.x, xf.origin.z)
			var tip3: Vector3 = xf * Vector3(5.45, 0, 0)
			var tip := Vector2(tip3.x, tip3.z)
			var mid3: Vector3 = xf * Vector3(2.75, 0, 0)
			var mid := Vector2(mid3.x, mid3.z)
			var back3: Vector3 = xf * Vector3(-5.45, 0, 0)  # the old (wrong) side
			var back := Vector2(back3.x, back3.z)
			var on: bool = w.on_road(tip)
			var st: bool = w._on_street(tip)
			var off: bool = not w._on_street(pole)
			# +Z is the direction of travel. Check it against the actual
			# junction independently of the text on the cross-street board.
			var fz := Vector2(xf.basis.z.x, xf.basis.z.z)
			var junction: Vector2 = spec[2]
			var lbl_ok: bool = (junction - mid).dot(fz) > 0.0 and not spec[1].is_empty()
			for row in [[Vector2(149.2,-461.6), "McBee Av"], [Vector2(269.6,-779.5), "North St"], [Vector2(231.3,-676.3), "Coffee St"]]:
				if junction.distance_to(row[0]) < .5:
					var side := "E. " if fz.y < 0.0 or row[1] == "Coffee St" else "W. "
					lbl_ok = lbl_ok and spec[1] == side + row[1]
					seen[spec[1]] = true
			old_on += int(w._on_street(back))
			tip_on += int(on)
			tip_street += int(st)
			pole_off += int(off)
			facing_ok += int(lbl_ok)
			if not (on and st and off and lbl_ok) and wrong.size() < 6:
				wrong.append("(%.0f,%.0f) tip on_road=%s on_street=%s pole_off_street=%s label_ok=%s old_side_on_street=%s" % [pole.x, pole.y, on, st, off, lbl_ok, w._on_street(back)])
	print("MAIN_SIGNALS assemblies=%d tip_on_road=%d tip_on_carriageway=%d pole_off_carriageway=%d label_matches_direction=%d (the pre-fix -X side would be over the carriageway for %d)" % [n, tip_on, tip_street, pole_off, facing_ok, old_on])
	for l in wrong:
		print("  bad ", l)
	var ok := n > 0 and tip_on == n and tip_street == n and pole_off == n and facing_ok == n
	for name in ["E. McBee Av", "W. McBee Av", "E. North St", "W. North St", "E. Coffee St"]:
		if not seen.has(name):
			print("Missing signal: ", name)
			ok = false
	var corners := 0
	var blades_ok := true
	var atlas: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(w.STREET_NAMES.INDEX))
	var sheet := Vector2(atlas.atlas_size[0], atlas.atlas_size[1])
	for k in w._street_blades:
		var specs: Array = w._street_blades[k]
		var signs: MeshInstance3D = w.STREET_NAMES.batch(specs, 100.)
		if not signs:
			blades_ok = false
			continue
		# Resolve every rendered glyph back to its rectangle on the source
		# atlas, including both faces and both street names on the post.
		var uv: PackedVector2Array = signs.mesh.surface_get_arrays(0)[Mesh.ARRAY_TEX_UV]
		var i := 0
		for s in specs:
			for axis in [1, 3]:
				for side in 2:
					for id in atlas.rows[s[axis]][1]:
						var piece: Array = atlas.pieces[int(id)]
						var p := Vector2(piece[0], piece[1])
						var end := p + Vector2(piece[2], atlas.height)
						blades_ok = blades_ok and end.x <= sheet.x and end.y <= sheet.y and i + 2 < uv.size()
						blades_ok = blades_ok and (uv[i] * sheet).distance_to(p) < .5 and (uv[i+2] * sheet).distance_to(end) < .5
						i += 6
		blades_ok = blades_ok and i == uv.size()
		signs.free()
		for s in specs:
			corners += 1
			blades_ok = blades_ok and s[1] != s[3] and absf(s[2].cross(s[4])) >= .48
	print("STREET_NAMES signed corners=%d batches=%d Main sample=%s" % [corners, w._street_blades.size(), seen])
	ok = ok and corners > 100 and corners == w.sign_stats.signed_corners and blades_ok
	ok = _check_wires(w,atlas.rows) and ok
	if not OS.has_feature("web"): ok = _check_outer(w) and ok
	# --- parked cars
	var ps: Dictionary = w.parked_stats
	# Each group of six deliberately leaves two adjacent stalls open for people crossing.
	var legal := int(ps.get("main_stalls_legal", 0))
	var openings := int(ps.get("main_walkthroughs", 0))
	var occ: float = float(ps.get("main_cars", 0)) / maxf(1.0, float(legal-openings))
	var occ_all: float = float(ps.get("main_cars", 0)) / maxf(1.0, float(ps.get("main_stalls", 0)))
	var cars := []  # [xz, forward, half length scale]
	var per_kind := {}
	for tk in w._parked:
		for cell in w._parked[tk]:
			for kind in w._parked[tk][cell]:
				per_kind[kind] = per_kind.get(kind, 0) + w._parked[tk][cell][kind][0].size()
				for xf: Transform3D in w._parked[tk][cell][kind][0]:
					cars.append([Vector2(xf.origin.x, xf.origin.z), Vector2(-xf.basis.z.x, -xf.basis.z.z).normalized(), Vector2(xf.basis.x.length(), xf.basis.z.length())])
	var overlaps := 0
	var on_lane := 0
	var in_bld := 0
	var grid := {}
	# The grocery and airport have surveyed lots inside landscaping
	# reservations. Allow only the marked spaces, never their whole sites.
	var grocery = preload("res://world/mill_village.gd")
	var airport = preload("res://world/tower_drive.gd")
	var bays := {}
	for row in grocery.PARKING:
		for i in row[1]:
			if (int(row[2]) & (1<<i)) == 0:
				bays[Vector2i((grocery.world(grocery.bay_at(row,i))*100.).round())]=true
	for side:float in [-1.,1.]:
		for i in 8:
			if (i+(1 if side<0 else 0))%4==1: continue
			var at:Vector2=airport.world(Vector2((8.55+airport.BAY*i)*side,-15.4))
			bays[Vector2i((at*100.).round())]=true
	for i in cars.size():
		grid.get_or_add(Vector2i((cars[i][0] / 8.0).floor()), []).append(i)
		var q: Vector2 = cars[i][0]
		# The district reserves its entire site against tree scatter. It
		# contains a real surface lot. Keep checking every actual footprint.
		if bays.has(Vector2i((q*100.).round())):
			if not w._poly_at(q).is_empty(): in_bld+=1
		elif not w._free_spot(q, false, w._district_keep):
			in_bld += 1
	for i in cars.size():
		var ci: Vector2i = Vector2i((cars[i][0] / 8.0).floor())
		for dx in range(-1, 2):
			for dz in range(-1, 2):
				for j: int in grid.get(ci + Vector2i(dx, dz), []):
					if j > i and _obb(cars[i], cars[j]):
						overlaps += 1
	print("PARKED main stalls=%d (%d off junction mouths, %d for crossing) cars=%d (%.0f%% of those, %.0f%% of all) lot cars=%d in %d lots (%d stalls tried); kinds %s; overlapping pairs %d, cars on buildings %d" % [ps.get("main_stalls", 0), legal, openings, ps.get("main_cars", 0), occ * 100.0, occ_all * 100.0, ps.get("lot_cars", 0), ps.get("lots", 0), ps.get("lot_stalls", 0), per_kind, overlaps, in_bld])
	var pok: bool = legal*.28 < openings and openings < legal*.39 and occ >= 0.88 and occ <= 0.99 and overlaps == 0 and in_bld == 0 and int(ps.get("main_cars", 0)) >= 100
	print("PARKED ", "ok" if pok else "FAIL")
	ok = ok and pok
	print("CHECK ", "PASS" if ok else "FAIL")
	quit(0 if ok else 1)

# SAT overlap of two car footprints ([xz, forward, [width scale, length scale]]; 1.9 x 4.6 m at scale 1)
func _obb(a: Array, b: Array) -> bool:
	var axes := []
	for c in [a, b]:
		axes.append(c[1])
		axes.append(Vector2(-c[1].y, c[1].x))
	var d: Vector2 = b[0] - a[0]
	for ax: Vector2 in axes:
		var r := 0.0
		for c in [a, b]:
			var rt := Vector2(-c[1].y, c[1].x)
			r += absf(ax.dot(rt)) * 0.95 * c[2].x + absf(ax.dot(c[1])) * 2.3 * c[2].y
		if absf(d.dot(ax)) >= r - 0.02:
			return false
	return true

# Check the world-space position of every support and lens, including the
# inboard brackets used when a far-side post is behind a T intersection.
func _check_wires(w: Node3D, names: Dictionary) -> bool:
	var crossings := 0
	var heads := 0
	var chick := {}
	var minimum := INF
	var good := true
	for sites: Array in w._wire_signals.values():
		for site: Dictionary in sites:
			crossings += 1
			for post: Vector3 in site.posts:
				var p := Vector2(post.x,post.z)
				if w.in_carriageway(p,.24) or w._in_jhull([p]) or w._on_trail(p) or not w._poly_at(p).is_empty():
					print("Signal support obstructs a route or building ",p)
					good = false
			for span: Array in site.spans:
				var face: Vector2 = span[0]
				var a: Vector3 = site.posts[span[1]]
				var b: Vector3 = site.posts[span[2]]
				var blade: Vector3 = a.lerp(b,span[5])
				good = good and names.has(span[4])
				if site.junction.distance_to(Vector2(1867.1,-2266.7)) < 1.:
					chick[span[4]] = chick.get(span[4],0) + span[3].size()
				for t: float in span[3]:
					heads += 1
					var hit := a.lerp(b,t)
					var p: Vector2 = Vector2(hit.x,hit.z) + face*span[7]
					var gap: float = site.level - 4.*t*(1.-t)*w.WIRE_SIGNALS.SAG - w.WIRE_SIGNALS.DROP - w.surface_y(p)
					minimum = minf(minimum,gap)
					var clear := Vector2(hit.x-blade.x,hit.z-blade.z).length() > 2.
					if not clear or not w.in_carriageway(p) or face.dot(site.junction-p) < 1.5 or gap < 4.99:
						print("Bad wire signal on ",span[4]," at ",p," clearance ",gap)
						good = false
	print("WIRE_SIGNALS crossings=%d heads=%d clearance=%.3f m Chick Springs=%s" % [crossings,heads,minimum,chick])
	return good and crossings == w.sign_stats.get("cable_crossings",0) and chick == {"Chick Springs Road":7,"Wade Hampton Boulevard":2}

# A divided road can have four OSM signal nodes in a single intersection.
# Each reviewed junction gets one overhead assembly and no upright heads.
func _check_outer(w: Node3D) -> bool:
	var seen := {}
	for sites: Array in w._wire_signals.values():
		for site: Dictionary in sites:
			if not site.has("bars"): continue
			var p: Vector2 = site.junction
			if seen.has(p) or site.bars.size() != 2: return false
			seen[p] = true
			for post: Vector3 in site.posts:
				for dx in [-.25, .25]:
					for dz in [-.25, .25]:
						if w._in_jhull([Vector2(post.x+dx,post.z+dz)]):
							print("Pole base touches junction at ",post)
							return false
			for xf: Transform3D in w.props.get("traffic_signal", []):
				if p.distance_to(Vector2(xf.origin.x,xf.origin.z)) < 28.:
					print("Duplicate roadside signal at ", xf.origin)
					return false
			for bar: PackedVector3Array in site.bars:
				if bar.size() < 4 or bar.size() % 2: return false
				for point: Vector3 in bar:
					var q := Vector2(point.x,point.z)
					if not w.in_carriageway(q,-.3) or absf(point.y-w.surface_y(q)-w.Y.roads-w.CROSSWALK_ROAD_LIFT) > .005:
						print("Stop bar misses pavement at ",point)
						return false
	return seen.size() == w.WIRE_SIGNALS.OUTER.size()
