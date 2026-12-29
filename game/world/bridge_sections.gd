extends RefCounted
## The structure visible from the crossing below. All of it fits in the
## existing slab and barrier collision volumes, using the same end planes
## as the graded road. The geometry joins the tile's existing rail mesh.
##
## South Carolina 2024 National Bridge Inventory, items 43A and 43B.
## https://www.fhwa.dot.gov/bridge/nbi/ascii2024.cfm
## The tags below are OSM way IDs. Dimensions, paint and beam spacing are
## stylized for the game's narrower road widths and shallow deck profiles.
enum { PLAIN, STEEL, CONTINUOUS, FLOORBEAMS, TEE, PRESTRESSED, CHANNEL, CORED, FRAME, SLAB }

static func section(way: int) -> int:
	match way:
		# 302. US 25, Church, Camperdown, Academy, Laurens, Pleasantburg and I-85 over the railroad.
		38160547, 38160539, 41419153, 41427386, 45091886, 45091885, 117831632, 183589381, 71337069, 244626538, 37794568, 37435724, 37435722:
			return STEEL
		# 402. Pete Hollis, Cedar, Duncan, Hillside, Keith, Haywood, Patewood, Roper Mountain, Woodruff and I-385.
		48191039, 711528338, 48191004, 37299212, 37803191, 37803189, 298351032, 148875893, 37794563, 477384943, 148875217, 37435726, 655415109, 148819354, 148819350:
			return CONTINUOUS
		37058791: return FLOORBEAMS # 303 McDaniel Avenue, structure 868
		165885989, 56851132, 417191682, 359172255, 332287316, 37434586:
			return TEE # 104 Cleveland, Faris, Pleasantburg and Ridge
		37434590, 37434588, 37183321: return PRESTRESSED # 502 / 602 I-85 and Old Sulphur Springs
		56851160: return CHANNEL # 522 Woodland Way
		61984134: return CORED # SCDOT Bridge Package 31, S-147 replacement, adjacent cored slabs
		58666693: return FRAME # 119 Hampton
		1163153639: return SLAB # 101 Watkins
		_: return PLAIN

static func slab_depth(kind: int, depth: float) -> float:
	match kind:
		STEEL, CONTINUOUS, FLOORBEAMS, PRESTRESSED: return minf(.38, depth * .38)
		TEE: return depth * .38
		CHANNEL: return depth * .44
		_: return depth

# Keep air between longitudinal members. A transverse floorbeam at
# McDaniel links two edge girders, unlike the closely spaced I-beams on
# the interstate. Cap faces are needed only at ends and changes of bearing.
static func under(city, st: SurfaceTool, kind: int, a: Vector2, b: Vector2, side: Vector2,
		offset: float, width: float, depth: float, y0: float, y1: float, cap_a: bool, cap_b: bool):
	var slab := slab_depth(kind, depth)
	if depth <= slab: return
	var steel := kind in [STEEL, CONTINUOUS, FLOORBEAMS]
	var beam_count := clampi(roundi(width / 2.75), 3, 8)
	if kind == FLOORBEAMS: beam_count = 2
	if kind == CHANNEL: beam_count = ceili(width / 1.55)
	var inset := minf(width * .12, 1.3)
	if kind == CHANNEL: inset = .42
	var web := .16 if steel else (.24 if kind == CHANNEL else .39)
	var foot := .0 if kind in [TEE, CHANNEL] else minf(.12, (depth - slab) * .17)
	var paint := Color("50636c") if kind == CONTINUOUS else Color("52605c")
	var flange := Color("79878d") if kind == CONTINUOUS else Color("7b8780")
	if kind == FLOORBEAMS:
		paint = Color("445451")
		flange = Color("65706a")
	if not steel:
		paint = Color("b0a898")
		flange = Color("c8c0ad")
	for j in beam_count:
		var off := offset + (float(j) / (beam_count - 1) - .5) * (width - inset * 2.)
		st.set_color(paint.srgb_to_linear())
		city._bridge_strip_add(st, a,b,side,off,web,y0-depth+foot,y0-slab,y1-depth+foot,y1-slab,cap_a,cap_b)
		if foot > 0.:
			st.set_color(flange.srgb_to_linear())
			city._bridge_strip_add(st, a,b,side,off,.53,y0-depth,y0-depth+foot,y1-depth,y1-depth+foot,cap_a,cap_b)
	if kind == FLOORBEAMS:
		var mid := a.lerp(b,.5) + offset * side
		var height := (depth - slab) * .75
		st.set_color(paint.srgb_to_linear())
		city._bridge_box_add(st, Vector3(mid.x,(y0 + y1)*.5-slab-height*.5,mid.y),
				Vector3(side.x,0,side.y), Vector3(.22,height,width-2.*inset))

# A raised cap with a recessed band catches the light along the curb.
# Close both ends of each section. A trail or fork can interrupt the
# parapet anywhere along the deck, even on a straight run.
static func parapet(city, st: SurfaceTool, kind: int, a: Vector2, b: Vector2, side: Vector2,
		off: float, width: float, height: float, y0: float, y1: float):
	var aged := kind in [FRAME, FLOORBEAMS, TEE, CHANNEL]
	var concrete := Color("d8ceb8") if aged else Color("dfdccf")
	var cap := Color("f2e4c5") if aged else Color("f4f0dd")
	st.set_color(concrete.srgb_to_linear())
	city._bridge_strip_add(st, a,b,side,off,width-.038,y0,y0+height-.15,y1,y1+height-.15)
	st.set_color(cap.srgb_to_linear())
	city._bridge_strip_add(st, a,b,side,off,width,y0+height-.15,y0+height,y1+height-.15,y1+height)
	if aged and a.distance_squared_to(b) > .36:
		var hi := a.lerp(b,.5) + off * side
		var dir := (b-a).normalized()
		var h := height-.15
		city._bridge_box_add(st, Vector3(hi.x,(y0+y1+h)*.5,hi.y), Vector3(dir.x,0,dir.y), Vector3(width,h,.22))
	st.set_color(Color(.94,.94,.91))
