extends RefCounted
## South Academy at Linky Stone Park. The two surveyed spans keep their
## original footprint, profiles, headroom, and tiles. The painted supports
## and the flanges beneath the road share the existing parapet surfaces.
const N := 16
const MARL := Color("c1b49a")
const SHADOW := Color("685749")
const CALICO := Color("ffe0a6")
const STEEL := Color("685548")
const GREEN := Color("45835c")
const PLUM := Color("8e6d9a")
const CORAL := Color("d3444b")
const SKY := Color("72b7c7")
const HONEY := Color("e6a042")
const DUSK := Color("426f85")

static func paint(at: Vector3) -> Color:
	if at.z> -376.: return MARL
	if at.z> -392.: return SKY
	if at.z> -399.: return PLUM if at.x> -250. else GREEN
	if at.z> -405.: return HONEY
	if at.z> -414.: return CORAL if at.x< -240. else DUSK
	if at.z> -417.: return SKY if at.x< -240. else HONEY
	if at.z> -441.: return GREEN if at.x> -217. else PLUM
	return MARL

# Elliptic section, with the same two radii as the old box collider.
# A collar at the footing and another under the cap catch the sun.
static func column(st: SurfaceTool, at: Vector3, heading: Vector3, h: float):
	var xf := Transform3D(Basis.looking_at(heading),at-Vector3.UP*h*.5)
	var base := paint(at)
	var cap := h-.86
	var y := minf(1.02,h*.33)
	if cap<=y+.3: y = .12
	var profile := [[0.,1.06,SHADOW],[y-.11,1.06,MARL.darkened(.17)],[y,1.,MARL.lightened(.17)]]
	if base==SKY or base==GREEN or base==PLUM:
		# A ribbon that bends around the pier like the river on the map.
		var tint := Color("f9ae75") if base==SKY else CALICO
		var wave := maxf(.15,cap-y)
		profile.append_array([[y+wave*.31,1.,base,.15],[y+wave*.34,1.,tint,.15],
			[y+wave*.41,1.,base.lerp(CALICO,.57),.15]])
	profile.append_array([[cap-.16,1.,base],[cap-.09,1.045,base.darkened(.16)],
		[cap-.025,1.13,MARL],[cap+.075,1.13,MARL.lightened(.1)],[h,1.,SHADOW]])
	for layer in range(1,profile.size()):
		var a: Array = profile[layer-1]
		var b: Array = profile[layer]
		st.set_color(b[2].srgb_to_linear())
		st.set_smooth_group(layer)
		var prev_low: Vector3
		var prev_high: Vector3
		for i in N+1:
			var angle := TAU*float(i%N)/N
			var axis := Vector3(.55*cos(angle),0.,.7*sin(angle))
			var dy := sin(angle+at.x)*maxf(0.,cap-y)
			var low: Vector3 = xf*(axis*a[1]+Vector3.UP*(a[0]+(a[3]*dy if a.size()>3 else 0.)))
			var high: Vector3 = xf*(axis*b[1]+Vector3.UP*(b[0]+(b[3]*dy if b.size()>3 else 0.)))
			if i>0:
				st.add_vertex(prev_low)
				st.add_vertex(low)
				st.add_vertex(high)
				st.add_vertex(high)
				st.add_vertex(prev_high)
				st.add_vertex(prev_low)
			prev_low = low
			prev_high = high
	st.set_smooth_group(-1)

static func beams(city: Node, st: SurfaceTool, centre: Vector3, direction: Vector3, side: Vector2, width: float, depth: float, length: float):
	# I-section stringers stop well above even the taller cargo bikes.
	# Slightly overlap the ends to follow the bends in the surveyed spans.
	var axis := Vector3(side.x,0,side.y)
	var soffit := centre - Vector3.UP*(depth*.5-.013)
	var web := Vector3(.129,.35,length+.11)
	var flange := Vector3(.33,.075,length+.14)
	for n in 4:
		var p := soffit+axis*(float(n)/3.-.5)*(width-1.27)
		st.set_color(Color("554941").srgb_to_linear())
		city._bridge_box_add(st,p-Vector3.UP*.149,direction,web)
		st.set_color(Color("987451").srgb_to_linear())
		city._bridge_box_add(st,p-Vector3.UP*.346,direction,flange)
	# End trim is set into the fascia, inside the footway width.
	st.set_color(Color("98795c").srgb_to_linear())
	city._bridge_box_add(st,centre-axis*(width*.5)-Vector3.UP*.239,direction,Vector3(.136,.23,length+.16))

# Keep the city inventory and its age/scale. Register four trunks in the
# nearest soil after the paths are graded. Do this before making the visual
# transform, collision and tree grid so the bike sees the same obstacles.
static func garden_tree(q: Vector2) -> Vector2:
	if q.distance_squared_to(Vector2(-231.6,-386.1))<.01: return Vector2(-232.28,-390.14)
	if q.distance_squared_to(Vector2(-265.2,-417.7))<.01: return Vector2(-263.25,-415.85)
	if q.distance_squared_to(Vector2(-271.6,-433.8))<.01: return Vector2(-270.83,-432.25)
	if q.distance_squared_to(Vector2(-260.5,-435.))<.01: return Vector2(-261.59,-432.92)
	return q
