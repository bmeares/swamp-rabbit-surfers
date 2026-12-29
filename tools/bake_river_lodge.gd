extends "res://../tools/bake_meeting_places.gd"
## OSM 41373265 from the existing DJI_0460 footprint. Timber verandas,
## arched openings, full-height window bays, steep lodge gables, stepped shed
## dormers and tall stacked-stone chimneys informed by the Greenville Grand
## Bohemian Lodge exterior and Falls Park / Liberty Bridge views.
## godot --headless --path game -s ../tools/bake_river_lodge.gd -- --write
const STONE := Color("c2ad91")
const CHIMNEY_STONE := Color("b6a288")
const PIER := Color("d9c6a7")
const BOARD := Color("8a6a50")
const GABLE_CEDAR := Color("847058")
const TRIM := Color("503a2e")
const CAP := Color("634637")
const SHADE := Color("35282a")
const SOFFIT := Color("47352a")
const SLATE := Color("403f41")
const SHINGLE_MAIN := Color("524f4d")
const SHINGLE_DARK := Color("474543")
const RIDGE := Color("373433")
const TIN := Color("565454")
const GLAZE := [Color("37535b"), Color("30535b"),Color("40595e"),Color("293c40")]
const BAY := 4.45
const EAVE_Y := 17.0
var bays := 0

func _initialize():
	var plan = JSON.parse_string(FileAccess.get_file_as_string("res://data/falls_district.json"))
	var points := PackedVector2Array()
	for row in plan.features:
		if row.id=="grand_bohemian_lodge":
			for p in row.footprint_xz:
				points.append(Vector2(p[0],p[1]))
	if points.size()<4 or not points[0].is_equal_approx(points[-1]):
		push_error("Grand Bohemian footprint missing or open")
		quit(1)
		return
	var area := 0.
	for i in points.size()-1: area+=points[i].cross(points[i+1])
	material.shader = load(DEST+"lodge.gdshader")
	for low in [false,true]:
		far = low
		rng.seed = 41373265
		bays = 0
		surface = SurfaceTool.new()
		surface.begin(Mesh.PRIMITIVE_TRIANGLES)
		for i in points.size()-1:
			var a := points[i]
			var b := points[i+1]
			var right := (b-a).normalized()
			var out := Vector2(right.y,-right.x) * (1. if area>0. else -1.)
			var len := a.distance_to(b)
			var center := (a+b)*.5
			xf = Transform3D(Basis(Vector3(right.x,0,right.y),U,Vector3(out.x,0,out.y)),Vector3(center.x,0.,center.y))
			frontage(len,out.y<-.53 or out.x<-.94,i)
		terrace()
		xf = Transform3D.IDENTITY
		skyline(points, area > 0.)
		surface.index()
		var mesh := surface.commit()
		mesh.surface_set_material(0,material)
		var tris := mesh.surface_get_array_index_len(0)/3
		var name := "river_lodge_far" if far else "river_lodge"
		print("LODGE ",name," bays=",bays," triangles=",tris," ",mesh.get_aabb())
		valid = valid and bays>=38 and tris<(6200 if far else 38000)
		if "--write" in OS.get_cmdline_user_args():
			valid = (ResourceSaver.save(mesh,DEST+name+".res",ResourceSaver.FLAG_COMPRESS)==OK) and valid
	quit(0 if valid else 1)

func paint(x: float,y: float,z: float,w: float,h: float,col: Color,lit := .0,finish := .0):
	tone(col,lit,finish)
	var a := Vector3(x-w*.5,y-h*.5,z)
	quad(a,a+U*h,a+X*w+U*h,a+X*w,Z)

func tri_out(a: Vector3, b: Vector3, c: Vector3, hint: Vector3):
	var n := (b - a).cross(c - a)
	if n.length_squared() < 1e-10: return
	# Godot front-face is clockwise, so outward normal of (a,b,c) is -(b-a)x(c-a).
	if -n.dot(hint) < 0.0:
		var t := b; b = c; c = t
		n = -n
	var nrm := -n.normalized()
	vertex(a, nrm)
	vertex(b, nrm)
	vertex(c, nrm)

func quad_out(a: Vector3, b: Vector3, c: Vector3, d: Vector3, hint: Vector3):
	tri_out(a, b, c, hint)
	tri_out(a, c, d, hint)

func frontage(length: float,river: bool,index: int):
	# Stone ashlar and cedar boarding extend along even the very short
	# returns, right up to the continuous overhanging lodge eaves.
	paint(0,5.959,.024,length,2.93,STONE,0.,3.)
	paint(0,12.223,.024,length,9.551,BOARD,0.,4.)
	if length<3.2: return
	var n := maxi(1,roundi(length/BAY))
	var step := length/n
	var span := minf(step,4.95)
	var frame := xf
	var main := river and length>14.
	for i in n:
		var x := (i-(n-1)*.5)*step
		xf = frame.translated_local(X*x)
		bays+=1
		# Each light has a stable window and time-independent brightness.
		var lights: Array[float]=[]
		for row in 4: lights.append(.057 if rng.randf()<.36 else rng.randf_range(.29,.87))
		var veranda := main and (i==0 or i==n-1) and n>=3
		var dormer := river and not veranda and (i+index)%2==0
		arcade(span,lights[0],bays)
		tall_windows(span,veranda,dormer,lights)
		if not far:
			if veranda:
				balcony(span,10.825,3.386,1.316)
			if main:
				balcony(span,7.615,3.194,1.173 if veranda else .841)
			if river:
				for s in [-1,1]:
					rail(Vector3(s*span*.35,16.036,.145),Vector3(s*span*.35,16.76,.62),.092,.13,TRIM)
	xf=frame
	if far:
		for y in [7.5,10.69,16.76]:
			paint(0,y,.307,length,.232,SHADE)
		return
	for item in [[4.55,.108,.215,PIER],[7.445,.189,.31,PIER],[7.614,.139,.34,CAP],
			[10.743,.168,.268,SHADE],[16.76,.22,.46,TRIM]]:
		plank(Vector3(0,item[0],item[2]*.48),Vector3(length-.018,item[1],item[2]),item[3])

func arcade(span: float,window: float,number: int):
	# Unequal axes give the spring of the arcade a shallow elliptical crown.
	var r := span*.324
	var start := 2.961
	var line := 6.172
	var height := line-start
	var glass: Color = GLAZE[number%4]
	paint(0,start+height*.5,.091,r*2.,height,glass,window*.56,2.)
	var cuts := 4 if far else 11
	for j in cuts:
		var a := PI*j/cuts
		var b := PI*(j+1)/cuts
		var p := Vector3(r*cos(a),line+.614*sin(a),.091)
		var q := Vector3(r*cos(b),line+.614*sin(b),.091)
		tone(glass,window*.56,2.)
		vertex(Vector3(0,line,.091),Z)
		vertex(q,Z)
		vertex(p,Z)
		if far: continue
		var u := Vector3((r+.202)*cos(a),line+.84*sin(a),.263)
		var v := Vector3((r+.202)*cos(b),line+.84*sin(b),.263)
		var h := p+Z*.171
		var k := q+Z*.171
		tone(PIER.darkened(.038*((number+j)%3)))
		quad(h,u,v,k,Z)
		tone(TRIM)
		quad(p,h,k,q,(Vector3(0,line,.091)-p).normalized())
	if far: return
	plank(Vector3(0,line+.745,.262),Vector3(.213,.322,.147),PIER)
	for sign_x in [-1,1]:
		var x: float = sign_x*(r+.121)
		plank(Vector3(x,line-height*.5,.14),Vector3(.242,height,.247),STONE)
		plank(Vector3(x,line,.157),Vector3(.286,.179,.246),PIER)
		paint(sign_x*(r-.085),line-height*.5,.112,.166,height,TRIM)
	for y in [3.558,4.613,5.89,6.217]:
		paint(0,y,.14,r*2.,.126 if y==4.613 else .073,INK)
	paint(0,4.856,.161,.084,3.779,INK)
	for s in [-1.,1.]:
		paint(r*s*.537,4.798,.157,.051,3.638,INK)
	plank(Vector3(0,4.692,.144),Vector3(2.*r+.082,.136,.448),SHADE)
	if number%3!=0:
		# Wrought-iron balcony above each lower door.
		pipe(Vector3(-r,5.267,.38),Vector3(r,5.267,.38),.027,CAP,5)
		for j in 10:
			paint((j-4.5)*r*.204,4.981,.379,.032,.555,INK)

func tall_windows(span: float,veranda: bool,dormer: bool,lights: Array[float]):
	var width := span*(.743 if dormer else .638)
	var sides := width*.5
	var tone1 := Color("213438") if veranda else Color("344d52")
	paint(0,9.124,.047,span*.98,3.13,CAP,0.,4.)
	paint(0,12.143,.076,width+.318,9.303,SHADE)
	for level in 3:
		var base := 7.749+level*2.969
		var glow: float = lights[level+1]
		var tint := tone1.lightened(level*.063)
		paint(0,base+1.373,.097,width,2.746,tint,glow,2.)
		if far: continue
		paint(0,base+1.36,.154,.098,2.766,INK)
		paint(0,base+1.914,.149,width,.076,INK)
		if level==0:
			for i in [-1,1]: paint(width*.284*i,base+1.36,.142,.057,2.75,INK)
		if glow<.13:
			paint(-sides*.746,base+1.37,.133,sides*.34,2.685,Color("988b75"))
		plank(Vector3(0,base-.068,.139),Vector3(width+.29,.153,.241),TRIM)
	if far: return
	for s in [-1.,1.]:
		var p := Vector3((sides+.089)*s,12.056,.148)
		plank(p,Vector3(.175,9.233,.26),TRIM)
		paint(p.x,12.066,.283,.034,9.22,CAP)
		if dormer:
			plank(Vector3((sides+.172)*s,13.79,.26),Vector3(.113,5.78,.463),CAP)

func balcony(span: float,y: float,h: float,d: float):
	var half := span*.473
	plank(Vector3(0,y,d*.5),Vector3(half*2.,.166,d+.059),TRIM)
	plank(Vector3(0,y+h-.028,d*.5),Vector3(half*2.,.144,d+.091),SHADE)
	for s in [-1.,1.]:
		var x: float = (half-.151)*s
		plank(Vector3(x,y+h*.5,d-.086),Vector3(.149,h,.153),CAP)
		rail(Vector3(x,y+h-.632,d-.087),Vector3(x-s*.556,y+h-.105,d-.087),.106,.127,TRIM)
		rail(Vector3(x,y+h-.632,d-.087),Vector3(x,y+h-.088,.124),.094,.119,TRIM)
	for j in 13:
		paint((j-6)*half*.147,y+.571,d-.085,.035,.945,INK)
	for level in [.191,1.034]:
		plank(Vector3(0,y+level,d-.081),Vector3(2*half,.074,.072),INK)
	for s in [-1,1]:
		paint(s*(half-.147),y+h-.324,d+.008,.069,.086,COPPER,.078)

func terrace():
	# Northwest porch overlooking the river, aligned with the actual corner
	# of the footprint. Existing terrace is on the lobby storey.
	var a := Vector3(62.6,0,99.5)
	var b := Vector3(52.,0,99.4)
	var along := a.direction_to(b)
	var out := along.cross(U)
	xf = Transform3D(Basis(along,U,out),(a+b)*.5)
	for y in [7.59,10.79]:
		plank(Vector3(0,y,1.185),Vector3(10.92,.245,2.664),CAP)
		plank(Vector3(0,y+.023,2.513),Vector3(10.99,.218,.151),SLATE)
		plank(Vector3(0,y+.944,2.333),Vector3(10.86,.077,.09),SHADE)
		for x in [-5.19,-2.57,0.,2.57,5.19]:
			plank(Vector3(x,y+1.536,2.304),Vector3(.216,3.183,.21),TRIM)
			if not far:
				for side in [-1,1]:
					rail(Vector3(x,y+2.064,2.304),Vector3(x+side*.624,y+3.004,2.30),.109,.105,BOARD)
		if not far:
			for i in 59:
				paint((i-29)*.179,y+.513,2.318,.041,.864,INK)
			for x in [-5.19,5.19]:
				plank(Vector3(x,y+.948,1.208),Vector3(.079,.077,2.341),SHADE)
	plank(Vector3(0,14.04,1.255),Vector3(11.292,.318,2.931),SLATE,Basis(X,.104))
	plank(Vector3(0,13.815,2.721),Vector3(11.34,.141,.101),TIN)

# ==============================================================================
# Grand Bohemian Lodge Greenville Skyline:
# Fitted multi-layered mountain lodge roof over the exact OSM 41373265 footprint.
# Every wing, gable, shed dormer and chimney sits strictly non-coplanar with
# closed soffits and watertight perimeter sealing at EAVE_Y = 17.0 m.
# ==============================================================================
func skyline(points: PackedVector2Array, ccw: bool):
	var poly := PackedVector2Array()
	for i in points.size() - 1:
		var v := points[i]
		if poly.is_empty() or v.distance_to(poly[-1]) > 0.05:
			poly.append(v)
	if poly.size() > 3 and poly[0].distance_to(poly[-1]) < 0.05:
		poly.remove_at(poly.size() - 1)
	_perimeter_apron(poly, ccw)
	_west_and_main_wing()
	_grand_east_pavilion()
	_east_and_se_wings()
	_shed_dormers()
	_stone_chimneys()

func _miter_ring_2d(poly: PackedVector2Array, d: float, ccw: bool) -> PackedVector2Array:
	var out := PackedVector2Array()
	var n := poly.size()
	for i in n:
		var a := poly[(i - 1 + n) % n]
		var b := poly[i]
		var c := poly[(i + 1) % n]
		var d1 := (b - a).normalized()
		var d2 := (c - b).normalized()
		var n1 := Vector2(d1.y, -d1.x) if ccw else Vector2(-d1.y, d1.x)
		var n2 := Vector2(d2.y, -d2.x) if ccw else Vector2(-d2.y, d2.x)
		var m := n1 + n2
		if m.length_squared() < 1e-6: m = n1
		m = m.normalized()
		out.append(b + m * d / maxf(0.45, m.dot(n1)))
	return out

# Watertight sealed attic deck + perimeter eave apron around all 34 footprint edges.
# Ensures every small jog, bump-out and notch is closed solid with zero gaps or wedges.
func _perimeter_apron(poly: PackedVector2Array, ccw: bool):
	var outer := _miter_ring_2d(poly, 0.52, ccw)
	var n := poly.size()
	var y_lip := 16.84
	var y_fascia_top := 17.08
	var y_deck := 17.24
	for i in n:
		var j := (i + 1) % n
		var e := poly[j] - poly[i]
		var nrm := Vector2(e.y, -e.x).normalized() if ccw else Vector2(-e.y, e.x).normalized()
		var o3 := Vector3(nrm.x, 0.0, nrm.y)
		var pi := Vector3(poly[i].x, y_deck, poly[i].y)
		var pj := Vector3(poly[j].x, y_deck, poly[j].y)
		var oi_top := Vector3(outer[i].x, y_fascia_top, outer[i].y)
		var oj_top := Vector3(outer[j].x, y_fascia_top, outer[j].y)
		var oi_bot := Vector3(outer[i].x, y_lip, outer[i].y)
		var oj_bot := Vector3(outer[j].x, y_lip, outer[j].y)
		var wi := Vector3(poly[i].x, 16.92, poly[i].y)
		var wj := Vector3(poly[j].x, 16.92, poly[j].y)
		# Top metal-flashed apron bevel
		tone(SHINGLE_DARK, 0.0, 5.0)
		quad_out(oi_top, oj_top, pj, pi, Vector3(nrm.x * 0.4, 1.0, nrm.y * 0.4))
		# Perimeter fascia face
		tone(TRIM, 0.0, 0.15)
		quad_out(oi_bot, oj_bot, oj_top, oi_top, o3)
		# Closed underside timber soffit (prevents any upward gap into the attic)
		tone(SOFFIT, 0.0, 0.1)
		quad_out(wi, wj, oj_bot, oi_bot, Vector3(0.0, -1.0, 0.0))
	# Sealed attic deck across the exact footprint polygon (strictly above 16.90 cap).
	var idx := Geometry2D.triangulate_polygon(poly)
	tone(SHINGLE_DARK, 0.0, 5.0)
	for t in range(0, idx.size() - 2, 3):
		var a := Vector3(poly[idx[t]].x, y_deck, poly[idx[t]].y)
		var b := Vector3(poly[idx[t + 1]].x, y_deck, poly[idx[t + 1]].y)
		var c := Vector3(poly[idx[t + 2]].x, y_deck, poly[idx[t + 2]].y)
		tri_out(a, b, c, U)

# Extruded roof slab with thick fascia edges and closed dark timber soffit.
func _roof_slab(p0: Vector3, p1: Vector3, p2: Vector3, p3: Vector3, hint_up: Vector3, thick: float, col: Color):
	var n := (p1 - p0).cross(p2 - p0)
	if n.length_squared() < 1e-10: return
	if -n.dot(hint_up) < 0.0: n = -n
	var nrm := -n.normalized()
	var dn := -U * thick
	var q0 := p0 + dn; var q1 := p1 + dn; var q2 := p2 + dn; var q3 := p3 + dn
	tone(col, 0.0, 5.0)
	quad_out(p0, p1, p2, p3, nrm)
	tone(SOFFIT, 0.0, 0.08)
	quad_out(q0, q3, q2, q1, -nrm)
	tone(TRIM, 0.0, 0.12)
	var pts_top: Array[Vector3] = [p0, p1, p2, p3]
	var pts_bot: Array[Vector3] = [q0, q1, q2, q3]
	var center := (p0 + p1 + p2 + p3) * 0.25
	for k in 4:
		var kn := (k + 1) % 4
		var mid: Vector3 = (pts_top[k] + pts_top[kn]) * 0.5
		var out_hint: Vector3 = mid - center
		out_hint.y = 0.0
		if out_hint.length_squared() < 1e-6: out_hint = (pts_top[kn] - pts_top[k]).cross(U)
		quad_out(pts_bot[k], pts_bot[kn], pts_top[kn], pts_top[k], out_hint)

# Extruded triangular roof facet (zero degenerate triangles, clean closed eaves/soffit).
func _roof_tri(p0: Vector3, p1: Vector3, p2: Vector3, hint_up: Vector3, thick: float, col: Color, skip_edge := -1):
	var n := (p1 - p0).cross(p2 - p0)
	if n.length_squared() < 1e-10: return
	if -n.dot(hint_up) < 0.0: n = -n
	var nrm := -n.normalized()
	var dn := -U * thick
	var q0 := p0 + dn; var q1 := p1 + dn; var q2 := p2 + dn
	tone(col, 0.0, 5.0)
	tri_out(p0, p1, p2, nrm)
	tone(SOFFIT, 0.0, 0.08)
	tri_out(q0, q2, q1, -nrm)
	tone(TRIM, 0.0, 0.12)
	var pts_top: Array[Vector3] = [p0, p1, p2]
	var pts_bot: Array[Vector3] = [q0, q1, q2]
	var center := (p0 + p1 + p2) / 3.0
	for k in 3:
		if k == skip_edge: continue
		var kn := (k + 1) % 3
		var mid: Vector3 = (pts_top[k] + pts_top[kn]) * 0.5
		var out_hint: Vector3 = mid - center
		out_hint.y = 0.0
		if out_hint.length_squared() < 1e-6: out_hint = (pts_top[kn] - pts_top[k]).cross(U)
		quad_out(pts_bot[k], pts_bot[kn], pts_top[kn], pts_top[k], out_hint)

# Glazed multi-pane window unit in a local vertical wall plane (+Z out).
# Every layer (wall -> frame -> glass -> vertical mullions -> horizontal transoms)
# is separated by >= 2.0 cm along +Z so coplanar z-fighting is impossible at any distance.
func _gable_window(cx: float, cy: float, cz: float, w: float, h: float, cols: int, rows: int, glow: float, frame_xf: Transform3D):
	var saved := xf
	xf = frame_xf
	var tint: Color = GLAZE[int(absf(cx * 3.0 + cy * 7.0)) % GLAZE.size()]
	# Outer dark timber surround (back at cz + 0.050, front at cz + 0.090; wall sits at cz <= 0.035)
	plank(Vector3(cx, cy, cz + 0.070), Vector3(w + 0.30, h + 0.26, 0.040), TRIM)
	# Reflective / warm-glowing glass pane cleanly in front of surround (+3.0 cm separation)
	paint(cx, cy, cz + 0.120, w, h, tint, glow, 2.0)
	if not far:
		# Projecting sill & header trim (back at cz + 0.070, >= 2 cm away from surround back 0.050 and front 0.090)
		plank(Vector3(cx, cy - h * 0.5 - 0.10, cz + 0.145), Vector3(w + 0.40, 0.13, 0.15), TRIM)
		plank(Vector3(cx, cy + h * 0.5 + 0.10, cz + 0.140), Vector3(w + 0.36, 0.12, 0.14), CAP)
		# Vertical mullions cleanly in front of glass (+3.0 cm)
		for i in range(1, cols):
			var mx := cx - w * 0.5 + w * float(i) / float(cols)
			paint(mx, cy, cz + 0.150, 0.085, h - 0.02, INK)
		# Horizontal transoms cleanly in front of vertical mullions (+2.0 cm)
		for j in range(1, rows):
			var my := cy - h * 0.5 + h * float(j) / float(rows)
			paint(cx, my, cz + 0.170, w - 0.02, 0.075, INK)
	xf = saved

# Steep pitched gable end (wall triangle, timber truss accent, bargeboard brackets, multi-pane peak windows).
func _gable_facade(wall_center: Vector3, right_dir: Vector3, out_dir: Vector3, half_w: float, eave_y: float, peak_y: float, overhang: float, lancet: bool):
	var saved := xf
	xf = Transform3D(Basis(right_dir, U, out_dir), wall_center)
	var h := peak_y - eave_y
	# Shingled gable triangle wall (starts at eave_y = 17.0, slight proud offset 0.03)
	tone(GABLE_CEDAR, 0.0, 4.0)
	var bl := Vector3(-half_w, eave_y - 0.05, 0.035)
	var br := Vector3(half_w, eave_y - 0.05, 0.035)
	var pk := Vector3(0.0, peak_y - 0.05, 0.035)
	tri_out(bl, br, pk, Z)
	# Timber belt course at gable base (cleanly hides transition from wall below)
	plank(Vector3(0.0, eave_y + 0.05, 0.14), Vector3(half_w * 2.0 + 0.2, 0.26, 0.26), TRIM)
	# Vertical 3-column lodge glazing reaching high into the peak
	var center_w := minf(4.2, half_w * 0.38)
	var center_h := clampf(h * 0.58, 3.0, 7.2)
	var side_w := minf(3.0, half_w * 0.27)
	var side_h := clampf(h * 0.38, 2.2, 4.8)
	var c_y := eave_y + 0.55 + center_h * 0.5
	var s_y := eave_y + 0.55 + side_h * 0.5
	var s_off := center_w * 0.5 + side_w * 0.5 + 0.65
	_gable_window(0.0, c_y, 0.04, center_w, center_h, 3, 3, 0.72, xf)
	if half_w > 7.5:
		_gable_window(-s_off, s_y, 0.04, side_w, side_h, 2, 2, 0.48, xf)
		_gable_window(s_off, s_y, 0.04, side_w, side_h, 2, 2, 0.61, xf)
	# Small peaked attic lancet window at the very top (Marriott Grand Bohemian signature)
	if lancet and h > 8.0:
		var ly := peak_y - 2.15
		_gable_window(0.0, ly, 0.04, 1.35, 1.85, 2, 2, 0.38, xf)
	if not far:
		# Heavy timber gable truss & collar tie beam under the overhanging rake
		var tie_y := peak_y - minf(3.0, h * 0.30)
		var tie_hw := half_w * ((peak_y - tie_y) / h) - 0.15
		if tie_hw > 1.2:
			var tz := overhang * 0.65
			plank(Vector3(0.0, tie_y, tz), Vector3(tie_hw * 2.0, 0.26, 0.24), TRIM)
			plank(Vector3(0.0, (tie_y + peak_y - 0.25) * 0.5, tz), Vector3(0.24, peak_y - tie_y - 0.2, 0.24), TRIM)
			for s in [-1.0, 1.0]:
				rail(Vector3(0.0, tie_y + 0.1, tz), Vector3(s * tie_hw * 0.52, lerpf(tie_y, peak_y, 0.55), tz), 0.16, 0.20, TRIM)
		# Angled timber knee brackets supporting the deep rake bargeboards
		for frac in [0.18, 0.52]:
			for s in [-1.0, 1.0]:
				var bx: float = s * half_w * (1.0 - frac)
				var by: float = eave_y + h * frac - 0.22
				rail(Vector3(bx, by - 1.15, 0.10), Vector3(bx, by, overhang - 0.18), 0.16, 0.20, TRIM)
	xf = saved

# Main East-West spine (X = 52 .. 131) + chamfer-fitted West Gable facing Liberty Bridge (X = 44 .. 52).
func _west_and_main_wing():
	var zr := 114.0
	var yr := 26.85
	var slope := 0.665
	var y_of := func(z: float) -> float: return yr - slope * absf(z - zr)
	var zn := 99.3
	var zs := 128.7
	var x_end := 131.0
	var x_west_rake := 43.52
	var x_west_wall := 45.10
	# North main roof slope (planar across both spine and NW chamfer overhang, zero degenerate tris)
	var x_nw_eave := 51.8
	var z_nw_cor := 105.5
	_roof_slab(
		Vector3(x_nw_eave, y_of.call(zn), zn),
		Vector3(x_end, y_of.call(zn), zn),
		Vector3(x_end, yr, zr),
		Vector3(x_west_rake, yr, zr),
		Vector3(0.0, 1.0, -slope), 0.30, SHINGLE_MAIN)
	# True triangular NW chamfer roof overhang (skip_edge=0 avoids duplicate internal fascia along shared diagonal)
	_roof_tri(
		Vector3(x_nw_eave, y_of.call(zn), zn),
		Vector3(x_west_rake, yr, zr),
		Vector3(x_west_rake, y_of.call(z_nw_cor), z_nw_cor),
		Vector3(0.0, 1.0, -slope), 0.30, SHINGLE_MAIN, 0)
	# South main roof slope (planar across both spine and SW chamfer overhang!)
	var x_sw_eave := 49.8
	var z_sw_cor := 120.2
	_roof_slab(
		Vector3(x_end, y_of.call(zs), zs),
		Vector3(x_sw_eave, y_of.call(zs), zs),
		Vector3(x_west_rake, yr, zr),
		Vector3(x_end, yr, zr),
		Vector3(0.0, 1.0, slope), 0.30, SHINGLE_MAIN)
	_roof_tri(
		Vector3(x_sw_eave, y_of.call(zs), zs),
		Vector3(x_west_rake, y_of.call(z_sw_cor), z_sw_cor),
		Vector3(x_west_rake, yr, zr),
		Vector3(0.0, 1.0, slope), 0.30, SHINGLE_MAIN, 2)
	# Ridge cap beam along main spine
	plank(Vector3((x_west_rake + x_end) * 0.5, yr + 0.09, zr), Vector3(x_end - x_west_rake + 0.16, 0.24, 0.42), RIDGE)
	# Closed frieze strips along north and south spine walls so looking up under the overhang is 100% solid
	tone(GABLE_CEDAR, 0.0, 4.0)
	quad_out(Vector3(62.2, EAVE_Y, 101.2), Vector3(120.8, EAVE_Y, 100.5), Vector3(120.8, y_of.call(100.5), 100.5), Vector3(62.2, y_of.call(101.2), 101.2), -Z)
	quad_out(Vector3(116.4, EAVE_Y, 128.0), Vector3(63.0, EAVE_Y, 126.5), Vector3(63.0, y_of.call(126.5), 126.5), Vector3(116.4, y_of.call(128.0), 128.0), Z)

	# --- West Gable Wall facing Liberty Bridge (e14: z = 105.6 .. 120.0 at x = 45.1) ---
	var z_w0 := 105.6
	var z_w1 := 120.0
	var y_w0: float = y_of.call(z_w0)  # ~21.26
	var y_w1: float = y_of.call(z_w1)  # ~22.86
	# Shingled pentagon gable wall (two quads + peak triangle, flush at x = 45.05)
	tone(GABLE_CEDAR, 0.0, 4.0)
	quad_out(Vector3(x_west_wall, EAVE_Y, z_w1), Vector3(x_west_wall, EAVE_Y, z_w0),
		Vector3(x_west_wall, y_w0, z_w0), Vector3(x_west_wall, y_w1, z_w1), -X)
	tri_out(Vector3(x_west_wall, y_w1, z_w1), Vector3(x_west_wall, y_w0, z_w0), Vector3(x_west_wall, yr, zr), -X)
	# Timber belt beam at y = 17.08 along west gable
	plank(Vector3(x_west_wall - 0.10, EAVE_Y + 0.08, (z_w0 + z_w1) * 0.5), Vector3(0.28, 0.28, z_w1 - z_w0 + 0.2), TRIM)
	# Iconic stepped multi-pane West Gable peak windows (facing Liberty Bridge!)
	var west_xf := Transform3D(Basis(Z, U, -X), Vector3(x_west_wall, 0.0, zr))
	_gable_window(0.0, 20.65, 0.04, 3.8, 5.7, 3, 3, 0.82, west_xf)
	_gable_window(-4.1, 19.35, 0.04, 2.7, 3.1, 2, 2, 0.56, west_xf)
	_gable_window(3.9, 19.70, 0.04, 2.6, 3.8, 2, 2, 0.68, west_xf)
	_gable_window(0.0, 24.70, 0.04, 1.35, 1.45, 2, 1, 0.45, west_xf)
	if not far:
		# Heavy timber gable collar tie, king-post & brackets under west overhanging rake
		var tx := x_west_rake + 0.42
		var tie_y := 23.85
		var tie_dz := (yr - tie_y) / slope - 0.15
		plank(Vector3(tx, tie_y, zr), Vector3(0.24, 0.26, tie_dz * 2.0), TRIM)
		plank(Vector3(tx, (tie_y + yr - 0.25) * 0.5, zr), Vector3(0.24, yr - tie_y - 0.2, 0.24), TRIM)
		for s in [-1.0, 1.0]:
			rail(Vector3(tx, tie_y + 0.1, zr), Vector3(tx, lerpf(tie_y, yr, 0.58), zr + s * tie_dz * 0.55), 0.16, 0.20, TRIM)
		for z_br in [107.0, 110.5, 117.5, 119.5]:
			var by: float = y_of.call(z_br) - 0.24
			rail(Vector3(x_west_wall - 0.06, by - 1.15, z_br), Vector3(x_west_rake + 0.18, by, z_br), 0.16, 0.20, TRIM)

	# --- NW Chamfer Clerestory Wall (e13: (52.0, 99.4) -> (45.4, 105.6), facing NW toward Falls Park & Liberty Bridge) ---
	var nw_a := Vector2(52.0, 99.45)
	var nw_b := Vector2(45.35, 105.6)
	var nw_dir := (nw_b - nw_a).normalized()
	var nw_out := Vector2(nw_dir.y, -nw_dir.x)
	if nw_out.x > 0.0: nw_out = -nw_out
	var nw_o3 := Vector3(nw_out.x, 0.0, nw_out.y)
	tone(GABLE_CEDAR, 0.0, 4.0)
	quad_out(
		Vector3(nw_a.x, EAVE_Y, nw_a.y), Vector3(nw_b.x, EAVE_Y, nw_b.y),
		Vector3(nw_b.x, y_of.call(nw_b.y) + 0.06, nw_b.y), Vector3(nw_a.x, y_of.call(nw_a.y) + 0.06, nw_a.y), nw_o3)
	# Clerestory window tucked into the taller west half of the NW chamfer
	var nw_mid := nw_a.lerp(nw_b, 0.68)
	var nw_right := Vector3(nw_dir.x, 0.0, nw_dir.y)
	var nw_xf := Transform3D(Basis(nw_right, U, nw_o3), Vector3(nw_mid.x, 0.0, nw_mid.y))
	_gable_window(0.0, 18.65, 0.04, 2.8, 2.0, 2, 1, 0.64, nw_xf)

	# --- SW Chamfer Clerestory Wall (e15: (44.9, 120.0) -> (49.9, 127.4), facing SW toward Liberty Bridge) ---
	var sw_a := Vector2(44.95, 120.0)
	var sw_b := Vector2(49.9, 127.4)
	var sw_dir := (sw_b - sw_a).normalized()
	var sw_out := Vector2(-sw_dir.y, sw_dir.x)
	if sw_out.x > 0.0: sw_out = -sw_out
	var sw_o3 := Vector3(sw_out.x, 0.0, sw_out.y)
	tone(GABLE_CEDAR, 0.0, 4.0)
	quad_out(
		Vector3(sw_a.x, EAVE_Y, sw_a.y), Vector3(sw_b.x, EAVE_Y, sw_b.y),
		Vector3(sw_b.x, y_of.call(sw_b.y) + 0.06, sw_b.y), Vector3(sw_a.x, y_of.call(sw_a.y) + 0.06, sw_a.y), sw_o3)
	var sw_mid := sw_a.lerp(sw_b, 0.34)
	var sw_xf := Transform3D(Basis(Vector3(sw_dir.x, 0.0, sw_dir.y), U, sw_o3), Vector3(sw_mid.x, 0.0, sw_mid.y))
	_gable_window(0.0, 19.10, 0.04, 2.8, 2.6, 2, 2, 0.58, sw_xf)

# Tall North-South Grand Cross-Gable Pavilion (X = 114.6 .. 146.5, Z = 100.3 .. 146.5, ridge y = 29.40).
func _grand_east_pavilion():
	var xc := 130.6
	var hw := 15.95
	var xw := xc - hw   # 114.65 (overhangs e25 west L-wing wall at x=115.6)
	var xe := xc + hw   # 146.55 (overhangs e27 SE step at x=145.5)
	var zn := 100.3
	var zs := 146.5
	var yr := 29.40
	var ye := 17.12
	var slope := (yr - ye) / hw
	# West slope (facing Liberty Bridge & Falls!)
	_roof_slab(
		Vector3(xw, ye, zn), Vector3(xw, ye, zs),
		Vector3(xc, yr, zs), Vector3(xc, yr, zn),
		Vector3(-slope, 1.0, 0.0), 0.32, SHINGLE_MAIN)
	# East slope
	_roof_slab(
		Vector3(xe, ye, zs), Vector3(xe, ye, zn),
		Vector3(xc, yr, zn), Vector3(xc, yr, zs),
		Vector3(slope, 1.0, 0.0), 0.32, SHINGLE_MAIN)
	# Grand N-S ridge cap
	plank(Vector3(xc, yr + 0.10, (zn + zs) * 0.5), Vector3(0.46, 0.26, zs - zn + 0.2), RIDGE)
	# North Grand Gable Wall (facing Falls Park / Plaza at z = 101.6)
	_gable_facade(Vector3(xc, 0.0, 101.6), -X, -Z, 14.9, EAVE_Y, yr, 1.25, true)
	# South Grand Gable Wall (facing Lower Reedy River at z = 145.3)
	_gable_facade(Vector3(xc, 0.0, 145.3), X, Z, 14.9, EAVE_Y, yr, 1.15, true)
	# Closed cheek wall along e25 west L-wing eave (x = 115.65, z = 128.0 .. 145.2)
	var y_e25 := yr - slope * (xc - 115.65)
	tone(GABLE_CEDAR, 0.0, 4.0)
	quad_out(Vector3(115.65, EAVE_Y, 145.2), Vector3(115.65, EAVE_Y, 128.0),
		Vector3(115.65, y_e25, 128.0), Vector3(115.65, y_e25, 145.2), -X)

# East E-W wing (ridge 27.30) + Lower Southeast stepped wing (ridge 23.60) eliminating the east notch wedge.
func _east_and_se_wings():
	# --- East E-W Wing: X = 130.6 .. 159.7, Z = 101.8 .. 128.4 ---
	var zr := 115.1
	var hw := 13.3
	var zn := zr - hw  # 101.8
	var zs := zr + hw  # 128.4
	var x0 := 130.6
	var x1 := 159.7
	var yr := 27.30
	var ye := 17.12
	var slope := (yr - ye) / hw
	_roof_slab(
		Vector3(x0, ye, zn), Vector3(x1, ye, zn),
		Vector3(x1, yr, zr), Vector3(x0, yr, zr),
		Vector3(0.0, 1.0, -slope), 0.30, SHINGLE_MAIN)
	_roof_slab(
		Vector3(x1, ye, zs), Vector3(x0, ye, zs),
		Vector3(x0, yr, zr), Vector3(x1, yr, zr),
		Vector3(0.0, 1.0, slope), 0.30, SHINGLE_MAIN)
	plank(Vector3((x0 + x1) * 0.5, yr + 0.09, zr), Vector3(x1 - x0 + 0.16, 0.24, 0.42), RIDGE)
	# East Gable Wall (facing East Camperdown Way at x = 158.5)
	_gable_facade(Vector3(158.5, 0.0, zr), -Z, X, 12.1, EAVE_Y, yr, 1.15, false)

	# --- Lower Southeast Stepped Wing: X = 143.2 .. 159.0, Z = 126.9 .. 143.7 ---
	var se_zr := 135.3
	var se_hw := 8.4
	var se_zn := se_zr - se_hw  # 126.9
	var se_zs := se_zr + se_hw  # 143.7
	var se_x0 := 143.2
	var se_x1 := 159.0
	var se_yr := 23.60
	var se_ye := 17.12
	var se_slope := (se_yr - se_ye) / se_hw
	_roof_slab(
		Vector3(se_x0, se_ye, se_zn), Vector3(se_x1, se_ye, se_zn),
		Vector3(se_x1, se_yr, se_zr), Vector3(se_x0, se_yr, se_zr),
		Vector3(0.0, 1.0, -se_slope), 0.28, SHINGLE_DARK)
	_roof_slab(
		Vector3(se_x1, se_ye, se_zs), Vector3(se_x0, se_ye, se_zs),
		Vector3(se_x0, se_yr, se_zr), Vector3(se_x1, se_yr, se_zr),
		Vector3(0.0, 1.0, se_slope), 0.28, SHINGLE_DARK)
	plank(Vector3((se_x0 + se_x1) * 0.5, se_yr + 0.08, se_zr), Vector3(se_x1 - se_x0 + 0.14, 0.22, 0.38), RIDGE)
	# SE East-facing Gable Wall (at x = 158.0)
	_gable_facade(Vector3(158.0, 0.0, se_zr), -Z, X, 7.6, EAVE_Y, se_yr, 0.95, false)

# Rhythmic stepped shed dormers along the North (Falls Park), South (Reedy River) and West L-wing slopes.
func _shed_dormers():
	# [center_pos, right_dir, out_dir, width, face_top_y, back_depth, cols, glow]
	var specs := [
		# North Falls Park / Liberty Bridge facade (4 alternating stepped bays + 1 east bay)
		[Vector3(68.2, 0.0, 101.1), -X, -Z, 7.8, 22.35, 9.2, 3, 0.76],
		[Vector3(80.6, 0.0, 101.3), -X, -Z, 7.0, 21.30, 7.4, 2, 0.44],
		[Vector3(94.0, 0.0, 100.7), -X, -Z, 8.2, 22.75, 9.8, 3, 0.81],
		[Vector3(107.2, 0.0, 100.5), -X, -Z, 7.4, 21.55, 8.0, 2, 0.52],
		[Vector3(150.8, 0.0, 102.9), -X, -Z, 6.8, 21.85, 7.8, 2, 0.62],
		# South Reedy River bend facade (3 alternating stepped bays)
		[Vector3(70.5, 0.0, 126.7), X, Z, 7.8, 22.25, 9.2, 3, 0.68],
		[Vector3(85.5, 0.0, 126.5), X, Z, 7.0, 21.30, 7.6, 2, 0.41],
		[Vector3(102.0, 0.0, 128.5), X, Z, 8.0, 22.45, 9.6, 3, 0.74],
		# West L-Wing cheek overlooking Liberty Bridge & Falls (proud of x=115.65 cheek wall by 10 cm)
		[Vector3(115.60, 0.0, 137.8), Z, -X, 7.6, 22.30, 8.2, 3, 0.70],
	]
	for s in specs:
		_one_shed_dormer(s[0], s[1], s[2], s[3], s[4], s[5], s[6], s[7])

func _one_shed_dormer(pos: Vector3, right_dir: Vector3, out_dir: Vector3, w: float, top_y: float, depth_in: float, cols: int, glow: float):
	var saved := xf
	xf = Transform3D(Basis(right_dir, U, out_dir), pos)
	var hw := w * 0.5
	var ov_f := 0.85
	var ov_s := 0.42
	var shed_slope := 0.21
	var y_front := top_y - ov_f * shed_slope
	var y_back := top_y + depth_in * shed_slope
	# Solid cedar-shingled front face & side cheek walls extending cleanly back into the main roof
	tone(GABLE_CEDAR, 0.0, 4.0)
	quad_out(Vector3(-hw, EAVE_Y, 0.05), Vector3(hw, EAVE_Y, 0.05), Vector3(hw, top_y, 0.05), Vector3(-hw, top_y, 0.05), Z)
	# Left & right side cheeks (taper cleanly into the roof interior)
	quad_out(Vector3(-hw, EAVE_Y, -depth_in), Vector3(-hw, EAVE_Y, 0.05), Vector3(-hw, top_y, 0.05), Vector3(-hw, y_back, -depth_in), -X)
	quad_out(Vector3(hw, EAVE_Y, 0.05), Vector3(hw, EAVE_Y, -depth_in), Vector3(hw, y_back, -depth_in), Vector3(hw, top_y, 0.05), X)
	# Corner dark timber pilasters on dormer front
	if not far:
		for sx in [-1.0, 1.0]:
			plank(Vector3(sx * (hw - 0.10), (EAVE_Y + top_y) * 0.5, 0.11), Vector3(0.22, top_y - EAVE_Y, 0.16), TRIM)
	# Tall multi-pane upper dormer window
	var win_w := w - 1.35
	var win_h := clampf(top_y - EAVE_Y - 1.25, 2.2, 4.4)
	var win_y := EAVE_Y + 0.55 + win_h * 0.5
	_gable_window(0.0, win_y, 0.06, win_w, win_h, cols, 2, glow, xf)
	# Shallow-pitched overhanging shed roof slab
	_roof_slab(
		Vector3(-(hw + ov_s), y_front, ov_f),
		Vector3(hw + ov_s, y_front, ov_f),
		Vector3(hw + ov_s, y_back, -depth_in),
		Vector3(-(hw + ov_s), y_back, -depth_in),
		Vector3(0.0, 1.0, shed_slope), 0.24, SHINGLE_DARK)
	# Front metal drip lip (cleanly 3 cm proud of roof slab front fascia)
	plank(Vector3(0.0, y_front - 0.14, ov_f + 0.07), Vector3(w + ov_s * 2.0 + 0.08, 0.11, 0.08), TIN)
	if not far:
		# Iconic dark timber knee brackets supporting the dormer shed eave
		for sx in [-1.0, 1.0]:
			var bx: float = sx * (hw - 0.14)
			rail(Vector3(bx, top_y - 1.25, 0.10), Vector3(bx, y_front - 0.18, ov_f - 0.14), 0.14, 0.18, TRIM)
	xf = saved

# Four tall tapered stacked-stone chimneys (matching Marriott exterior gallery & Liberty Bridge silhouette).
func _stone_chimneys():
	# [x, z, base_w, base_d, top_y]
	var specs := [
		[56.8, 107.6, 2.30, 1.95, 31.2],   # West signature tall chimney behind Liberty Bridge gable
		[53.8, 120.8, 1.95, 1.80, 29.0],   # West-South companion chimney
		[87.5, 114.0, 2.25, 2.00, 29.8],   # Central spine ridge chimney
		[130.6, 121.0, 2.80, 2.30, 33.0],  # Grand East Pavilion hearth chimney
	]
	for c in specs:
		_one_stone_chimney(c[0], c[1], c[2], c[3], c[4])

func _one_stone_chimney(x: float, z: float, bw: float, bd: float, top_y: float):
	var bot_y := 17.5
	var step_y := top_y - 3.6
	var neck_y := top_y - 0.92
	var uw := bw * 0.84
	var ud := bd * 0.84
	# Lower broad stacked-stone shaft (UV.y = 3.0 -> coursed stone shader!)
	plank(Vector3(x, (bot_y + step_y + 0.04) * 0.5, z), Vector3(bw, step_y + 0.04 - bot_y, bd), CHIMNEY_STONE, Basis.IDENTITY, 0.0, 3.0)
	# Stone shoulder wash cap at the taper step (overlaps shaft cleanly by 4 cm -> zero coplanar face, zero gap)
	plank(Vector3(x, step_y + 0.11, z), Vector3(bw + 0.18, 0.24, bd + 0.18), PIER, Basis.IDENTITY, 0.0, 0.05)
	# Upper tapered stacked-stone shaft
	plank(Vector3(x, (step_y + 0.16 + neck_y + 0.04) * 0.5, z), Vector3(uw, neck_y + 0.04 - (step_y + 0.16), ud), CHIMNEY_STONE, Basis.IDENTITY, 0.0, 3.0)
	# Corbelled stone neck & overhang collar (staggered Y faces, >= 4 cm overlap)
	plank(Vector3(x, neck_y + 0.11, z), Vector3(uw + 0.28, 0.24, ud + 0.28), TRIM)
	plank(Vector3(x, neck_y + 0.29, z), Vector3(uw + 0.44, 0.20, ud + 0.44), PIER)
	# Dark recessed flue opening & corner piers
	plank(Vector3(x, neck_y + 0.57, z), Vector3(uw * 0.72, 0.44, ud * 0.72), SHADE)
	if not far:
		for sx in [-1.0, 1.0]:
			for sz in [-1.0, 1.0]:
				plank(Vector3(x + sx * (uw * 0.46), neck_y + 0.57, z + sz * (ud * 0.46)),
					Vector3(0.28, 0.48, 0.28), PIER)
	# Thick overhanging dark slate chimney cap
	plank(Vector3(x, top_y - 0.11, z), Vector3(uw + 0.58, 0.22, ud + 0.58), SLATE)
	plank(Vector3(x, top_y + 0.04, z), Vector3(uw + 0.38, 0.10, ud + 0.38), TIN)
