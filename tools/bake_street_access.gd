extends SceneTree
## Project map points to a reachable stretch of the same frontage. This
## runs offline against the actual model footprints, parking and sidewalks.
## godot --headless --path game -s ../tools/bake_street_access.gd -- --write
## Add --repair-frontages to retain existing markers and only move enclosed boards.
## Add --repair-arterial-stops to reseat existing Greenlink stops on widened roads.
const FILE := "res://data/content/street_access.json"
const TERRACE = preload("res://world/court_terrace.gd")
const FOCUS = preload("res://world/focus.gd")
const OPEN := [Vector2.LEFT,Vector2.RIGHT,Vector2.UP,Vector2.DOWN]
var w: Node3D
var locations: Dictionary
var results := {"restaurants":{},"stops":{},"bcycle":[],"hammocks":{}}
var occupied := {}
var early := []
var signs := []
var misses := 0
var movement := []
var details := false

func _initialize():
	run.call_deferred()

func run():
	seed(1906)
	var args := OS.get_cmdline_user_args()
	details = "--report" in args
	locations = JSON.parse_string(FileAccess.get_file_as_string("res://data/places.json"))
	w = load("res://world/world_builder.gd").new()
	w.force_quality = "High"
	w.prepared_boot = true
	root.add_child(w)
	w._bc_late_step(1e9)
	w.trees_near(Vector2.ZERO,1.)
	print("ACCESS city loaded ",w.tree_spots.size()," trees ",w.stats.quality)
	inventory()
	if details: survey()
	if "--repair-arterial-stops" in args:
		repair_arterial_stops()
		if movement.is_empty():
			print("ACCESS no stops moved, missing ",misses)
			quit(1 if misses else 0)
			return
	elif "--repair-frontages" in args:
		repair_frontages()
		if movement.is_empty():
			print("ACCESS no boards moved, missing ",misses)
			quit(1 if misses else 0)
			return
	else:
		transit()
		restaurants()
		markers()
	movement.sort()
	print("ACCESS service points ",results.restaurants.size()," signs ",signs.size()," stops ",results.stops.size(),
		" median offset ",movement[movement.size()/2]," max ",movement.back()," missing ",misses)
	var json := JSON.stringify(results,"",true,false)+"\n"
	var path := FILE if "--write" in args else "user://street_access.json"
	for arg in args:
		if arg.begins_with("--out="): path = arg.trim_prefix("--out=")
	if path != FILE or not misses:
		var file := FileAccess.open(path+".part",FileAccess.WRITE)
		file.store_string(json)
		file.close()
		if DirAccess.rename_absolute(path+".part",path)!=OK: misses+=1
	w.queue_free()
	await process_frame
	quit(1 if misses else 0)

func v(q: Array) -> Vector2:
	return Vector2(q[0],q[1])

func xz(p: Vector3) -> Vector2:
	return Vector2(p.x,p.z)

func snap(q: Vector2, front: Vector2) -> Array:
	return [snappedf(q.x,.01),snappedf(q.y,.01),snappedf(atan2(front.x,front.y),.001)]

func cell(q: Vector2) -> Vector2i:
	return Vector2i((q/8.).floor())

func occupy(p: Vector2, r: float):
	var lo := cell(p-Vector2.ONE*(r+1.))
	var hi := cell(p+Vector2.ONE*(r+1.))
	for i in range(lo.x,hi.x+1):
		for j in range(lo.y,hi.y+1):
			occupied.get_or_add(Vector2i(i,j),[]).append([p,r])

func inventory():
	var sizes := {"bench":1.16,"picnic_table":1.69,"lamp_post_main_st":.22,"lamp_post_cobra":.32,"planter":.85,
		"fire_hydrant":.35,"trash_bin":.45,"historical_marker":.53,"bike_rack":1.16,"park_sign":1.45,"little_free_library":.77}
	for k in sizes:
		for pose: Transform3D in w.props.get(k,[]):
			occupy(xz(pose.origin),sizes[k])
	for key in w._parked:
		for block in w._parked[key]:
			for kind in w._parked[key][block]:
				for pose: Transform3D in w._parked[key][block][kind][0]:
					for z: float in [-1.44,0.,1.44]: occupy(xz(pose*(Vector3.BACK*z)),1.21)
	for q in w._market_sites: occupy(q,2.66)
	for spot in w.KITCHENS: occupy(spot[0],3.97)
	for key in TERRACE.COUNTERS: occupy(TERRACE.COUNTERS[key][0],1.4)

func dry(q: Vector2, r: float) -> bool:
	if w.in_carriageway(q,r) or w._on_trail(q): return false
	if w._in_river_water(q,r) or w._in_pond(q): return false
	for index in w.trees_near(q,r+1.):
		if q.distance_squared_to(w.tree_spots[index]) < (r+.499)*(r+.499): return false
	for item in occupied.get(cell(q),[]):
		if q.distance_to(item[0]) < item[1]+r: return false
	return true

func open(q: Vector2, r: float) -> bool:
	if not dry(q,r) or not w._poly_at(q).is_empty() or w._under_landmark(q): return false
	for dir: Vector2 in OPEN:
		if not w._poly_at(q+dir*r).is_empty(): return false
	return true

func on_path(q: Vector2, walks: Array) -> float:
	var d := 36.
	for sg in walks:
		d = minf(d, q.distance_to(Geometry2D.get_closest_point_to_segment(q,sg[0],sg[1])) - sg[2])
	return d

func stop(id: String,route: String,at: Vector2,side: Vector2):
	# Merge stops sharing the same curb. Never merge a pair on opposite
	# sides of the street or move a route across the centerline.
	var base := at+side*5.5
	for row: Dictionary in signs:
		if row.base.distance_squared_to(base)>13.8 or row.side.dot(side)<.62: continue
		if route not in row.routes and row.routes.size()>=3: continue
		if route not in row.routes: row.routes.append(route)
		results.stops[id] = [row.key]
		return
	var best := INF
	var spot := Vector2.INF
	var walks: Array = w._walk_segs_near(base,10.)
	for dy: float in [0.,.76,-.75,1.55,-1.53,2.34,-2.3,3.15,-3.2,4.,-4.,5.,-5.,6.4,-6.4]:
		for x: float in [5.5,6.55,4.56,7.47,3.72,8.3,9.14,2.99,10.08,11.,12.15]:
			var q := at+side*x+side.orthogonal()*dy
			var score := absf(x-5.5)+absf(dy)*.86
			if score>=best: continue
			var edge := on_path(q,walks)
			score += minf(4.,absf(edge+.24)*2.)
			if score>=best or not open(q,.259): continue
			spot = q
			best = score
	if spot == Vector2.INF:
		# Select the nearest available verge by the original stop position.
		# The terminal has a 30 m island. Some routes start inside
		# its footprint. Continue to the apron on the same side.
		var terminal := base.distance_to(Vector2(47,-547))<16.
		for i in (1430 if terminal else 198):
			var q := base+Vector2.from_angle(i*2.399963)*(.71*sqrt(float(i)))
			if (terminal or (q-at).dot(side)>1.9) and open(q,.24):
				spot = q
				break
	if spot == Vector2.INF:
		print("NO_STOP ", id," ",base)
		spot = base
		misses += 1
	occupy(spot,.85)
	var routes := [route]
	signs.append({"key":id,"base":base,"side":side,"routes":routes})
	var result := snap(spot,-side)
	result.append(routes)
	results.stops[id] = result
	if details and (spot.distance_to(Vector2(181.,-530.))<36. or spot.distance_to(base)>8.):
		print("BUS ",id," ",at," ",side," original ",base," served ",spot)

func transit():
	for route in locations.routes:
		var pts := PackedVector2Array()
		var cum := PackedFloat32Array([0.])
		for point in route.pts:
			pts.append(v(point))
			if pts.size()>1: cum.append(cum[-1]+pts[-1].distance_to(pts[-2]))
		for i in route.stops.size():
			var s: float = route.stops[i][0]
			var j := clampi(cum.bsearch(s)-1,0,pts.size()-2)
			var dir := pts[j].direction_to(pts[j+1])
			var at := pts[j]+dir*clampf(s-cum[j],0.,cum[j+1]-cum[j])
			stop("%s_%d"%[route.id,i],route.id,at,Vector2(-dir.y,dir.x))
	print("ACCESS stops ",results.stops.size()," posts ",signs.size())

func frontage(src: Vector2, id: String) -> Array:
	var poly: PackedVector2Array = w._poly_at(src)
	var walks: Array = w._walk_segs_near(src,34.)
	var best := INF
	var front := Vector2.UP
	var spot := Vector2.INF
	var candidates: Array[Vector2] = [src]
	# Generate points along the footprint first. The shop and the board
	# should stay on the same side of the street and the same property.
	for i in poly.size():
		var a := poly[i-1]
		var b := poly[i]
		var nearest := Geometry2D.get_closest_point_to_segment(src,a,b)
		var along := a.direction_to(b)
		for d: float in [0.,1.25,-1.25,2.5,-2.5,4.,-4.]:
			var base := Geometry2D.get_closest_point_to_segment(nearest+along*d,a,b)
			for side: float in [-1.,1.]:
				var offset := along.orthogonal()*side
				if Geometry2D.is_point_in_polygon(base+offset*.65,poly): continue
				candidates.append(base+offset*.889)
				candidates.append(base+offset*1.548)
	for seg in walks:
		var at := Geometry2D.get_closest_point_to_segment(src,seg[0],seg[1])
		if at.distance_to(src)>22. and poly.is_empty(): continue
		var d := at.direction_to(src)
		candidates.append(at+d*(seg[2]-.08))
		candidates.append(at+d*(seg[2]+.64))
	for i in 140:
		candidates.append(src+Vector2.from_angle(i*2.399963)*(.687*sqrt(float(i+1))))
	for q in candidates:
		var delta := q.distance_to(src)
		if delta>=best: continue
		var score := delta+minf(7.,absf(on_path(q,walks)+.05)*1.65)
		if score>=best or not open(q,.503): continue
		if poly.is_empty() and delta>7.:
			if w.in_carriageway(src.lerp(q,.5),.01): continue
		# A sign with its face turned across the walk is easy to miss
		# from a moving bicycle. Angle the two faces along the frontage.
		front = w._road_dir(q).orthogonal()
		spot = q
		best = score
	if spot == Vector2.INF:
		for i in 398:
			var q := src+Vector2.from_angle(i*2.399963)*(2.232*sqrt(float(i+1)))
			if open(q,.492) and not w.in_carriageway(src.lerp(q,.5),.01):
				spot = q
				front = w._road_dir(q).orthogonal()
				break
	if spot==Vector2.INF:
		print("NO_MENU ",id," ",src)
		misses+=1
		spot=src
	var movement_m := snappedf(src.distance_to(spot),.1)
	movement.append(movement_m)
	if details and (movement_m>20. or src.distance_to(Vector2(139.,-434.))<150.):
		print("COUNTER ",id," ",src," to ",spot," m ",movement_m," footprint ",poly.size())
	occupy(spot,1.83)
	return snap(spot,front)

func restaurants():
	var occluded := 0
	for rid in locations.restaurants:
		if rid in TERRACE.COUNTERS or rid=="swamp_rabbit_cafe": continue
		var src := v(locations.restaurants[rid])
		if not open(src,.46): occluded+=1
		if rid=="passerelle_bistro":
			var door:=preload("res://world/passerelle.gd").DOOR
			results.restaurants[rid]=snap(xz(door),Vector2.DOWN)
			occupy(xz(door),1.83)
			continue
		if rid=="methodical_downtown": src=Vector2(146.5,-723.)
		results.restaurants[rid] = frontage(src,rid)
	print("ACCESS initially obstructed ",occluded," of ",results.restaurants.size())

func markers():
	for i in locations.bcycle.size():
		var at := v(locations.bcycle[i].xz)
		var q := at
		var front: Vector2 = w._road_dir(at)
		var node := w.get_node_or_null("bcycle_%d"%i)
		if node:
			front = xz(-node.basis.z)
			q = xz(node.transform*Vector3(2.706,0.,.02))
		results.bcycle.append(snap(q,front))
	for key in locations.hammock_spots:
		var at := v(locations.hammock_spots[key])
		var q := at
		for i in 32:
			var candidate := at+Vector2.from_angle(i*2.399963)*(1.968+i*.063)
			if open(candidate,.48):
				q = candidate
				break
		results.hammocks[key] = snap(q, at.direction_to(q))

func survey():
	var cafe := Vector2(-1886.3,-2699.8)
	for kind in ["mailbox_post","driveway_pad","porch_swing","little_free_library"]:
		var points := []
		for xf: Transform3D in w.props.get(kind,[]):
			if xz(xf.origin).distance_to(cafe)<617.:
				points.append([xz(xf.origin),xf.basis.get_euler().y])
		print("DELIVERY ",kind," ",points.size()," ",points.slice(0,6))
	var candidate := []
	for x in range(-160,-72):
		for y in range(86,176):
			var q := Vector2(x,y)
			if not open(q,.56): continue
			var walks: Array = w._walk_segs_near(q,14.)
			var d := on_path(q,walks)
			if d<2.6 or d>9. or w.in_carriageway(q,2.): continue
			var h: float = w.surface_y(q)+w.lift_at(q)
			var slope := 0.
			for dir: Vector2 in OPEN:
				var p := q+dir*3.12
				slope = maxf(slope,absf(h-w.surface_y(p)-w.lift_at(p)))
			if slope>.38: continue
			candidate.append([slope+.008*d+.002*q.distance_to(Vector2(-127.,134.)),q,h,d])
	candidate.sort_custom(func(a,b):return a[0]<b[0])
	print("PITCH ",candidate.slice(0,18))

# A new shell can enclose a formerly clear counter. Only move those boards,
# preserving other frontage edits, shared transit plates and marker positions.
func repair_frontages():
	results = JSON.parse_string(FileAccess.get_file_as_string(FILE))
	var custom := preload("res://world/north_town.gd").boards()
	var affected := {}
	for key in results.stops:
		var row: Array = results.stops[key]
		if row.size() > 1: occupy(v(row), 5.0)
	for row in results.bcycle: occupy(v(row), 2.5)
	for row in results.hammocks.values(): occupy(v(row), 2.5)
	for key in ["traffic_signal", "stop_sign", "trail_sign", "gallery_sign"]:
		for xf: Transform3D in w.props.get(key, []): occupy(xz(xf.origin), .6)
	for id in results.restaurants:
		var p := v(custom.get(id, results.restaurants[id]))
		var ring: PackedVector2Array = w._poly_at(p)
		# A centre outside a wall can still put the easel through it.
		if ring.is_empty():
			for axis: Vector2 in OPEN:
				ring = w._poly_at(p + axis * .35)
				if not ring.is_empty(): break
		if ring.is_empty() or id in custom or id == "passerelle_bistro":
			occupy(p, 2.)
		else:
			affected[id] = ring
	for id in affected:
		var src := v(results.restaurants[id])
		var ring: PackedVector2Array = affected[id]
		var walks: Array = w._walk_segs_near(src, 40.)
		var best := INF
		var spot := Vector2.INF
		# Stay just outside this same footprint. Favor street-facing edges,
		# nearby sidewalks and the shortest move along a shared shop row.
		for i in ring.size():
			var a := ring[i-1]
			var b := ring[i]
			var along := a.direction_to(b)
			var outward := along.orthogonal()
			if Geometry2D.is_point_in_polygon((a+b)*.5 + outward*.05, ring): outward = -outward
			var closest := Geometry2D.get_closest_point_to_segment(src,a,b)
			for step: float in [0.,1.5,-1.5,3.,-3.,5.,-5.,8.,-8.]:
				var edge := Geometry2D.get_closest_point_to_segment(closest+along*step,a,b)
				for offset: float in [1.2,1.9,2.6]:
					var q := (edge+outward*offset).snapped(Vector2(.01,.01))
					var score := src.distance_to(q) + minf(5.,absf(on_path(q,walks)+.1))
					if score >= best or score > 40.: continue
					var road: Vector2 = w._road_dir(q)
					score += (1. - outward.dot(road))*3.
					if score >= best or not FOCUS.contains(q) or not open(q,.86): continue
					if not open(q+outward*.96,.45) or w.in_carriageway(src.lerp(q,.5),.25): continue
					spot = q
					best = score
		if spot == Vector2.INF:
			print("NO_FRONTAGE ", id)
			misses += 1
			continue
		results.restaurants[id] = snap(spot,w._road_dir(spot).orthogonal())
		occupy(spot, 2.)
		movement.append(src.distance_to(spot))
		if details: print("REPAIR ",id," ",JSON.stringify(results.restaurants[id]))


# A wider road can engulf a Greenlink post or its concrete landing pad.
# Restrict this repair to the affected physical signs. Shared-stop aliases,
# route lists, facing, the timetable and all non-transit edits stay intact.
func _at_wide_curb(p: Vector2, margin: float) -> bool:
	for seg in w._cws(w._gcell(p)):
		if seg[2] < 6.: continue
		if w._arterial_paint.get(seg[3], {}).get(w._paint_key(seg[0], seg[1]), 0) < 14: continue
		if p.distance_to(Geometry2D.get_closest_point_to_segment(p, seg[0], seg[1])) < seg[2] + margin:
			return true
	return false

func _stop_fits(spot: Vector2, back: Vector2, kit: Dictionary) -> bool:
	if not open(spot, .70) or w._in_jhull([spot]): return false
	# Check the existing Greenlink kit's audited slot, including room
	# behind the post for its landing pad, bin, shelter or bench.
	var slot: Array = kit.get("slot", [0., .55])
	var half := Vector2(.85, .65)
	var rise := .35
	match kit.get("tier", "basic"):
		"shelter":
			half = Vector2(1.65, .80)
			rise = .42
		"bench", "solstop":
			half = Vector2(1.05, .42)
			rise = .45
		_:
			if not kit.get("pad", false): return true
	var right := back.orthogonal()
	var center: Vector2 = spot + right * slot[0] + back * slot[1]
	var low := INF
	var high := -INF
	for dx: float in [-half.x, 0., half.x]:
		for dz: float in [-half.y, 0., half.y]:
			var p := center + right * dx + back * dz
			if not open(p, .45) or w._in_jhull([p]): return false
			var h: float = w.terrain.height(p.x, p.y)
			low = minf(low, h)
			high = maxf(high, h)
	return high - low <= rise

func repair_arterial_stops():
	results = JSON.parse_string(FileAccess.get_file_as_string(FILE))
	var kits: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/content/greenlink_stops.json")).stops
	for row in results.restaurants.values(): occupy(v(row), 2.)
	for row in results.bcycle: occupy(v(row), 2.5)
	for row in results.hammocks.values(): occupy(v(row), 2.5)
	for kind in ["traffic_signal", "stop_sign", "trail_sign"]:
		for xf: Transform3D in w.props.get(kind, []): occupy(xz(xf.origin), .6)
	if "_wire_signals" in w:
		for sites in w._wire_signals.values():
			for site in sites:
				for p: Vector3 in site.posts: occupy(xz(p), .55)
	var affected := []
	for key in results.stops:
		var row: Array = results.stops[key]
		if row.size() == 1: continue
		if _at_wide_curb(v(row), .65 if kits[key].get("pad", false) else .35):
			affected.append(key)
		else: occupy(v(row), .85)
	for key in affected:
		var row: Array = results.stops[key]
		var old := v(row)
		var back := -Vector2(sin(row[2]), cos(row[2]))
		var walks: Array = w._walk_segs_near(old, 16.)
		var best := INF
		var spot := Vector2.INF
		for shift: float in [0., .75, -.75, 1.5, -1.5, 2.5, -2.5, 4., -4., 6., -6.]:
			for step in range(1, 41):
				var score := step * .25 + absf(shift) * 1.5
				if score >= best: break
				var p := (old + back * (step * .25) + back.orthogonal() * shift).snapped(Vector2.ONE * .01)
				score += minf(3., absf(on_path(p, walks) + .24) * 2.)
				if score >= best or not _stop_fits(p, back, kits[key]): continue
				spot = p
				best = score
		if not spot.is_finite():
			print("NO_CURB ", key, " ", old)
			misses += 1
			continue
		row[0] = snappedf(spot.x, .01)
		row[1] = snappedf(spot.y, .01)
		movement.append(old.distance_to(spot))
		occupy(spot, .85)
		print("CURB ", key, " ", old, " -> ", spot)
