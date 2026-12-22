extends RefCounted
## Reedy River greenway, upstream from the bike valet to the Commons crossing.
## These are junctions in the shipped SRT survey. Follow the intervening shape
## points so the guide takes the underpasses, not the road above the trail.
const START := Vector2(-40.,-25.4)
const JUNCTIONS := [
	Vector2(-166.5,-278.3), Vector2(-204.7,-355.7),Vector2(-843.8,-475.0),
	Vector2(-976.9,-656.8),Vector2(-996.2,-670.2),Vector2(-1009.5,-658.6),
]
const STOPS := [
	["wyche","Wyche Pavilion",Vector2(-91.,-104.),"See those brick arches? I love hearing music drift down here from the stage."],
	["river_street","River Street",Vector2(-178.,-293.),"Take the bend on the river side. We’ll stay down here by the water."],
	["meadow","Reedy River Greenway",Vector2(-525.,-310.),"There’s my favorite stretch. Let’s coast a little and listen."],
	["unity","Unity Park",Vector2(-844.,-475.),"There’s the park! Follow me across to the Commons side."],
	["commons","The Commons",Vector2(-1005.,-663.),"We made it! %s for a postcard together by the bridge."],
]
var curve := Curve2D.new()
var stations := PackedFloat32Array()
var length := 0.

func build(data: Dictionary) -> bool:
	var lines: Array = data.get("trail",[])
	if lines.is_empty(): return false
	var raw := PackedVector2Array()
	for j in JUNCTIONS.size():
		var a: Vector2 = JUNCTIONS[j-1] if j else START
		var b: Vector2 = JUNCTIONS[j]
		var best := INF
		var section := PackedVector2Array()
		for idx in data.get("srt",[]):
			var row: Array = lines[int(idx)]
			if row.size()<2: continue
			var flip := point(row[0]).distance_to(b)<1.
			if not flip and point(row[-1]).distance_to(b)>=1.: continue
			var run := PackedVector2Array()
			for k in row.size(): run.append(point(row[-1-k] if flip else row[k]))
			if j==0:
				for n in run.size()-1:
					var at := Geometry2D.get_closest_point_to_segment(a,run[n],run[n+1])
					if at.distance_to(a)<4.:
						section = run.slice(n)
						section[0] = at
						break
			elif run[0].distance_to(a)<1.:
				# The greenway splits at River Street. Use the river bank.
				var score := Geometry2D.get_closest_point_to_segment(STOPS[1][2],run[0],run[1]).distance_to(STOPS[1][2])
				if score < best:
					section = run
					best = score
		if section.is_empty(): return false
		raw.append_array(section.slice(1) if j else section)
	curve.clear_points()
	curve.bake_interval = 1.8
	curve.add_point(raw[0])
	# Ease the handlebars around each corner within the width of the path.
	for i in range(1,raw.size()-1):
		var v := raw[i]
		var radius := minf(2.15,.33*minf(v.distance_to(raw[i-1]),v.distance_to(raw[i+1])))
		var before := v.direction_to(raw[i-1])*radius
		var after := v.direction_to(raw[i+1])*radius
		curve.add_point(v+before,Vector2.ZERO,-before*.67)
		curve.add_point(v+after,-after*.67)
	curve.add_point(raw[-1])
	length = curve.get_baked_length()
	stations.clear()
	for stop in STOPS:
		var pos := curve.get_closest_offset(stop[2])
		if not stations.is_empty() and pos<=stations[-1]: return false
		stations.append(pos)
	stations[-1] = length
	return true

static func point(p: Array) -> Vector2:
	return Vector2(p[0],p[1])

func at(s: float) -> Vector2:
	return curve.sample_baked(clampf(s,0.,length))

func forward(s: float, span := 1.5) -> Vector2:
	return at(s-span).direction_to(at(s+span))

func lane(s: float, offset := .72) -> Vector2:
	var v := forward(s)
	return at(s) + Vector2(-v.y,v.x)*offset
