extends "res://../tools/bake_meeting_places.gd"
## Greenville Theatre, 444 College Street. The county footprint and aerial
## give the envelope, fly loft and roof vents. The paired portals, doors and
## signs follow VisitGreenvilleSC's listing 1128. Only original artwork is
## baked. The service elevations are an interpretation of the aerial.
## godot --headless --path game -s ../tools/bake_greenville_theatre.gd -- --write

const PORCH := .55
const FRAMES := [2.286, 6.858, 11.430]
const SHAFT := 34.45
const SOFFIT := 9.65
const STONE := Color("eee1c5")
const SHADE := Color("b19c82")
const LIMESTONE := Color("fff2d9")
const BRONZE := Color("604336")
const UMBER := Color("382e2d")
const HONEY := Color("e7bf82")
const PATINA := Color("435652")
const MASONRY := Color("ab7457")
const SAND := Color("d9bfa0")
const ECRU := Color("ece1c7")
const GLOW := Color("fff2b4")
const NIGHT_BLUE := Color("162631")
const ROOF := Color("c7bda8")
const ZINC := Color("77817b")

# UV.y below 1 is the polished fraction of a solid colour. The remaining
# values select the finishes in theatre.gdshader. UV2 holds print coordinates.
const LOBBY := 2.
const BOND := 3.
const TERRAZZO := 4.
const CEILING := 5.
const PRINT := 6.
const NEON := 7.
const ROOFING := 8.
const PANE := 9.
const FLUTE := 10.

# A single mipmapped sheet, embedded in each ArrayMesh. Dimensions in the
# 1024-unit drawing stay the same for both resolutions. Leave print bleed.
const SIGN := Rect2(4, 4, 504, 280)
const STAGE := Rect2(516, 4, 504, 124)
const TICKETS := Rect2(516, 140, 504, 124)
const DANIEL := Rect2(6, 294, 1012, 78)
const MOON := Rect2(5, 389, 502, 502)
const PEACH := Rect2(517, 389, 502, 502)
const NUMBER := Rect2(4, 900, 212, 120)
const NAME := Rect2(228, 900, 792, 120)

var faces := {}

func _initialize():
	var drawing := artwork()
	if not valid or drawing.is_empty():
		quit(1)
		return
	var meshes: Dictionary[String, ArrayMesh] = {}
	for distant: bool in [false, true]:
		far = distant
		var id := "theatre_far" if far else "theatre"
		var paper := drawing.duplicate() as Image
		if far:
			paper.resize(256, 256, Image.INTERPOLATE_LANCZOS)
		paper.generate_mipmaps()
		var atlas := PortableCompressedTexture2D.new()
		atlas.keep_compressed_buffer = true
		atlas.create_from_image(paper, PortableCompressedTexture2D.COMPRESSION_MODE_LOSSLESS)
		atlas.resource_scene_unique_id = "Playbills"
		material = ShaderMaterial.new()
		material.resource_scene_unique_id = "Theatre"
		material.shader = load(DEST + "theatre.gdshader")
		material.set_shader_parameter("playbills", atlas)
		rng.seed = 444
		xf = Transform3D.IDENTITY
		surface = SurfaceTool.new()
		surface.begin(Mesh.PRIMITIVE_TRIANGLES)
		surface.set_uv2(Vector2.ZERO)
		house()
		loft()
		terrace()
		colonnade()
		lobby()
		signage()
		service()
		surface.index()
		var mesh := surface.commit()
		mesh.resource_scene_unique_id = "House"
		mesh.surface_set_material(0, material)
		var count := mesh.surface_get_array_index_len(0) / 3
		print("THEATRE ", id, " ", count, " triangles, ", mesh.get_aabb())
		valid = valid and material.shader != null and count > 0 and count < (2500 if far else 40000)
		meshes[id] = mesh
	if valid and "--write" in OS.get_cmdline_user_args():
		for id in meshes:
			var path := DEST + id + ".res"
			var temp := ProjectSettings.globalize_path(DEST + "." + id + "-%d.res" % OS.get_process_id())
			if ResourceSaver.save(meshes[id], temp, ResourceSaver.FLAG_COMPRESS) != OK \
					or DirAccess.rename_absolute(temp, ProjectSettings.globalize_path(path)) != OK:
				valid = false
				break
	quit(0 if valid else 1)

# These two bundled TrueType faces use quadratic curves. Between adjacent
# control points the implied on-curve point is their midpoint. Keep the
# outlines for the SVG renderer instead of relying on system fonts.
func outline(points: PackedVector3Array, start: int, end: int) -> String:
	var a := points[start]
	var b := points[end]
	var first := a if a.z == 1. else (b if b.z == 1. else a.lerp(b, .5))
	var path := "M%.2f %.2f" % [first.x, first.y]
	for i in range(start, end + 1):
		var p := points[i]
		if p.z == 1.:
			if i > start and points[i-1].z == 1.:
				path += "L%.2f %.2f" % [p.x, p.y]
		else:
			var q := points[i+1] if i < end else first
			if q.z != 1.: q = p.lerp(q, .5)
			path += "Q%.2f %.2f %.2f %.2f" % [p.x, p.y, q.x, q.y]
	return path + "Z"

func lettering(words: String, x: float, baseline: float, width: float, height: float,
		ink: String, weight := 700, tracking := 14., serif := false) -> String:
	var ts := TextServerManager.get_primary_interface()
	var key := str(weight) + ("serif" if serif else "sans")
	if not faces.has(key):
		var font := FontVariation.new()
		font.base_font = load("res://ui/fonts/fraunces/Fraunces.ttf" if serif
				else "res://ui/fonts/sourcesans3/SourceSans3.ttf")
		font.variation_opentype = {ts.name_to_tag("wght"): weight}
		faces[key] = font
	var rid: RID = faces[key].get_rids()[0]
	var cursor := 0.
	var text := ""
	for character in words:
		var glyph := ts.font_get_glyph_index(rid, 160, character.unicode_at(0), 0)
		if character != " ":
			var shape := ts.font_get_glyph_contours(rid, 160, glyph)
			if glyph == 0 or shape.is_empty():
				push_error("Missing glyph for " + character)
				valid = false
				continue
			var start := 0
			var path := ""
			for end: int in shape.contours:
				path += outline(shape.points, start, end)
				start = end + 1
			text += '<path transform="translate(%.2f 0)" d="%s"/>' % [cursor, path]
		cursor += ts.font_get_glyph_advance(rid, 160, glyph).x + tracking
	var scale_x := width / (cursor - tracking)
	var scale_y := height / (112. if serif else 105.)
	return '<g transform="translate(%.2f %.2f) scale(%.5f %.5f)" fill="#%s">%s</g>' % [
		x - width * .5, baseline, scale_x, scale_y, ink, text]

func artwork() -> Image:
	var svg := """<svg xmlns="http://www.w3.org/2000/svg" width="1024" height="1024">
		<rect width="1024" height="1024" fill="#142533"/>
		<rect x="10" y="10" width="492" height="268" rx="4" fill="none" stroke="#45555a" stroke-width="2"/>
		<path d="M134 194H378" stroke="#c9efef" stroke-width="9"/>"""
	# The white device below the name repeats the six concrete portals.
	for i in 6:
		svg += '<path d="M%d 260v-51h18v51" fill="none" stroke="#b9e3fa" stroke-width="8"/>' % (148 + i*40)
	svg += lettering("GREENVILLE", 256, 91, 429, 65, "effaff", 770, 24.)
	svg += lettering("THEATRE", 256, 169, 309, 65, "effaff", 770, 24.)
	svg += """<rect x="512" width="512" height="280" fill="#1a4241"/>
		<path d="M526 14H1010V118H526Z M526 150H1010V254H526Z" fill="none" stroke="#dfb774" stroke-width="3"/>
		<rect y="288" width="1024" height="90" fill="#644437"/>
		<rect y="896" width="220" height="128" fill="#edddc1"/>"""
	svg += lettering("STAGE DOOR", 768, 92, 429, 52, "ffedbf", 730, 9.)
	svg += lettering("BOX OFFICE", 768, 228, 429, 52, "ffedbf", 730, 9.)
	svg += lettering("THE CHARLES E. DANIEL THEATRE", 514, 359, 962, 45, "2c201d", 600, 25.)
	svg += lettering("THE CHARLES E. DANIEL THEATRE", 512, 354, 962, 45, "ffe0a6", 600, 25.)
	svg += lettering("444", 110, 994, 149, 73, "2b373a", 730, 15.)
	svg += lettering("GREENVILLE THEATRE", 624, 990, 737, 62, "faf1d6", 710, 15.)
	svg += moonrise() + parade() + "</svg>"
	var sheet := Image.new()
	if sheet.load_svg_from_string(svg, 2.) != OK:
		valid = false
		return sheet
	sheet.resize(1024, 1024, Image.INTERPOLATE_LANCZOS)
	sheet.convert(Image.FORMAT_RGB8)
	if "--proof" in OS.get_cmdline_user_args():
		sheet.save_png("user://playbills.png")
	return sheet

# Two fictional bills for the season. A heron in the moonlit Reedy, and
# a peach on a sunburst with a ribbon for a summer matinee.
func moonrise() -> String:
	var svg := """<g transform="translate(0 384)">
		<rect width="512" height="512" fill="#113945"/>
		<circle cx="252" cy="184" r="125" fill="#ffda80"/>
		<path fill="#c57951" d="M128 206l62-26 55 21 48-39 23 16 56-19 4 49-60 50H164Z"/>
		<path fill="#32736c" d="M0 164l54-34 48 32 30-13 79 62 51 17 94-53 32 9 66-43 58 22v118H0Z"/>
		<path fill="#1b5659" d="M0 184l102 12 130 52 42-9 98-29 43-22 97 11v101H0Z"/>
		<path fill="#6bb2a1" d="M0 247H512V324H0Z"/>
		<path fill="#efbd6c" d="M175 247h158l-66 6 79 5-61 6 27 5-116 5 58-9-32-6 25-4Z"/>
		<path fill="#ffefd2" d="M236 234Q217 293 91 270Q124 268 138 239Q152 208 192 218Q274 248 234 174Q211 132 240 119Q254 111 265 123L315 129L263 134Q236 132 250 155Q302 228 236 234Z"/>
		<path fill="#a0d4bc" d="M108 268Q166 245 159 229Q207 213 225 247Q190 279 108 268Z"/>
		<path fill="#18394a" d="M252 124Q239 119 210 135Q224 114 246 117ZM90 271Q164 255 185 237Q164 278 90 271Z"/>
		<circle cx="257" cy="125" r="3.8" fill="#203636"/>
		<path stroke="#ffdf98" fill="none" stroke-width="5" d="M210 257l-4 26 6 29M222 248l6 35-2 27"/>
		<path fill="#133944" d="M0 219Q89 279 93 310L176 300L261 316L282 302L356 292L426 274L512 221V512H0Z"/>
		<path stroke="#86c9af" stroke-width="5" fill="none" d="M408 304Q398 250 427 201M414 308Q388 264 363 252M422 309Q439 252 468 238"/>
		<path stroke="#ec9064" stroke-width="12" stroke-linecap="round" d="M421 211l11-20M357 246l-19-13M462 243l20-11"/>"""
	for p: Vector3 in [Vector3(94, 91, 11),Vector3(159, 57, 5),Vector3(399, 102, 8),Vector3(350, 62, 6),Vector3(65, 60, 4)]:
		svg += '<path transform="translate(%d %d) scale(%d)" fill="#fff5c5" d="M0-1L.2-.2L1 0L.2.2L0 1L-.2.2L-1 0L-.2-.2Z"/>' % [p.x,p.y,p.z]
	svg += lettering("HERITAGE GREEN", 256, 46, 241, 17, "ffdf98", 660, 36.)
	svg += lettering("Moonrise", 257, 395, 429, 71, "ffebaf", 710, -2., true)
	svg += lettering("ON THE REEDY", 256, 446, 316, 34, "8ed3bc", 730, 24.)
	return svg + '<rect x="19" y="19" width="474" height="474" fill="none" stroke="#ffdf98" stroke-width="3"/></g>'

func parade() -> String:
	var svg := """<g transform="translate(512 384)">
		<rect width="512" height="512" fill="#e39c43"/>
		<rect x="16" y="16" width="480" height="480" fill="#ffd373"/>"""
	for i in 18:
		svg += '<path transform="rotate(%d 256 221)" d="M256 221l-31-195h62Z" fill="#f3b252"/>' % (i*20)
	svg += """<circle cx="256" cy="207" r="152" fill="#bc4334"/>
		<path fill="#f97d49" d="M249 134Q103 81 125 222Q138 312 244 331Q342 311 379 223Q392 99 249 134Z"/>
		<path fill="#ee5335" d="M243 131Q358 122 337 190Q330 222 292 266L245 325Q380 283 381 181Q381 96 243 131Z"/>
		<path fill="#ffc477" d="M147 208Q143 136 213 146Q161 166 147 208Z"/>
		<path fill="#354938" d="M249 145Q249 69 352 73Q324 116 260 115L250 148ZM248 126Q193 117 170 65Q241 58 248 126Z"/>
		<path stroke="#96b364" stroke-width="4" fill="none" d="M251 124Q293 76 335 79M238 113L186 77"/>
		<path fill="#822931" d="M24 293L95 276L124 346L40 375L55 324ZM488 293L417 276L388 346L472 375L457 324Z"/>
		<path fill="#283f3c" d="M62 257Q256 212 450 257L441 345Q256 305 71 345Z"/>
		<path fill="none" stroke="#f0b35a" stroke-width="3" d="M70 264Q256 221 442 264M78 335Q256 301 434 335"/>"""
	svg += lettering("A NEW MUSICAL", 256, 48, 231, 19, "892d2e", 810, 28.)
	svg += lettering("THE", 250, 178, 93, 25, "872f2e", 790, 22.)
	svg += lettering("Peach", 256, 304, 278, 47, "fff0b9", 760, 3., true)
	svg += lettering("Parade", 256, 426, 338, 65, "862d2d", 760, 0., true)
	svg += lettering("SUNDAY MATINEE", 256, 466, 256, 23, "254944", 770, 17.)
	return svg + '<rect x="19" y="19" width="474" height="474" fill="none" stroke="#973c30" stroke-width="4"/></g>'

# Local +Z points out of the theatre. Rotate the construction frame for
# the stage doors and side elevations. Keep backface culling on throughout.
func box(x: float, y: float, z: float, w: float, h: float, depth: float,
		tint: Color, finish := 0., light := 0.):
	plank(Vector3(x,y,z), Vector3(w,h,depth), tint, Basis.IDENTITY, light, finish)

func panel(p: Vector3, w: float, h: float, tint: Color, finish := 0., light := 0.):
	var a := X * w * .5
	var b := U * h * .5
	tone(tint, light, finish)
	quad(p-a-b, p-a+b, p+a+b, p+a-b, Z)

func print_face(p: Vector3, w: float, h: float, art: Rect2, light := .09, kind := PRINT, bow := 0.):
	tone(Color.WHITE, light, kind)
	var cuts := 10 if absf(bow) > 0. and not far else 1
	for i in cuts:
		for corner: Vector2 in [Vector2.ZERO, Vector2.RIGHT, Vector2.ONE,
				Vector2.ZERO, Vector2.ONE, Vector2.DOWN]:
			var s := Vector2((i+corner.x)/cuts, corner.y)
			var point := p + X*(s.x-.5)*w + U*(.5-s.y)*h
			var normal := Z
			if cuts > 1:
				point += Z*bow*sin(s.x*PI) - U*.046*sin(s.x*PI)
				normal -= X*(bow*PI/w)*cos(s.x*PI)
			surface.set_uv2((art.position + s*art.size)/1024.)
			vertex(point,normal)
	surface.set_uv2(Vector2.ZERO)

# Three pairs of broad faces, twelve chamfers and eight triangular corners.
# Each bevel has its own normal so the arris flashes when the rider turns.
func cut_block(p: Vector3, size: Vector3, r: float, tint: Color, finish := .0):
	if far:
		plank(p,size,tint,Basis.IDENTITY,0.,finish)
		return
	var core := size*.5 - Vector3.ONE*r
	var axis := [X,U,Z]
	tone(tint,0.,finish)
	for i in 3:
		var a: Vector3 = axis[i]
		var b: Vector3 = axis[(i+1)%3]
		var edge: Vector3 = axis[(i+2)%3] * core[(i+2)%3]
		for side: float in [-1.,1.]:
			var n := a*side
			var c := p + n*size[i]*.5
			var t := b*core[(i+1)%3]*side
			quad(c-t-edge,c-t+edge,c+t+edge,c+t-edge,n)
			for other: float in [-1.,1.]:
				var f := b*other
				var m := p + (n+f)*core
				var along := edge*side*other
				quad(m+n*r-along,m+n*r+along,m+f*r+along,m+f*r-along,n+f)
	for sx: float in [-1.,1.]:
		for sy: float in [-1.,1.]:
			for sz: float in [-1.,1.]:
				var n := Vector3(sx,sy,sz)
				var corner := p + n*core
				vertex(corner+X*sx*r,n)
				if sx*sy*sz > 0.:
					vertex(corner+Z*sz*r,n)
					vertex(corner+U*sy*r,n)
				else:
					vertex(corner+U*sy*r,n)
					vertex(corner+Z*sz*r,n)

func house():
	# The compact lobby leaves the two outside pairs of portals open to
	# the lawn, then the auditorium widens behind its glazed returns.
	box(0,-.08,-6.18,26.72,.94,60.36,SHADE)
	box(0,4.96,-6.18,26.68,9.36,60.32,MASONRY,BOND)
	box(0,.08,27.01,21.34,.9,6.08,SHADE)
	box(0,5.02,26.97,21.30,9.36,6.06,MASONRY,BOND)
	for part in [[0.,-6.18,26.73,60.37],[0.,26.98,21.34,6.12]]:
		for y: float in [2.18,8.19]:
			box(part[0],y,part[1],part[2],.55 if y < 5. else .41,part[3],STONE)
		if not far:
			box(part[0],.48,part[1],part[2]+.03,.165,part[3]+.02,SAND)
			for y: float in [1.891,7.97]:
				box(part[0],y,part[1],part[2]+.014,.042,part[3]+.014,SHADE)
	# Dark clerestory, white overhang and folded metal coping.
	box(0,9.031,-6.18,26.77,1.26,60.46,UMBER,.42)
	box(0,9.031,27.01,21.35,1.26,6.08,UMBER,.42)
	box(0,9.81,0,27.48,.32,73.62,ECRU,CEILING)
	box(0,10.154,0,27.50,.372,73.64,PATINA,.48)
	box(0,10.369,0,27.52,.082,73.66,ZINC,.55)
	box(0,10.421,0,27.10,.044,73.2,ROOF,ROOFING)
	if not far:
		box(0,9.937,0,27.508,.071,73.644,LIMESTONE)
		box(0,10.017,0,27.514,.052,73.65,UMBER,.4)
		for side: float in [-1.,1.]:
			for i in 11:
				box(side*13.21,9.51,-33.12+i*5.666,.73,.303,.209,STONE)
			for i in 21:
				box(side*13.401,9.014,-34.95+i*2.83,.064,1.20,.042,BRONZE,.48)
			box(side*13.463,8.454,-6.18,.184,.083,60.34,PATINA,.41)
			box(0,10.482,side*36.46,27.18,.16,.142,ZINC,.42)
			box(side*13.54,10.475,0,.11,.148,72.82,ZINC,.38)
		for i in 19:
			for side: float in [-1.,1.]:
				box(side*13.755,10.18,(i-9)*3.68,.008,.293,.017,IRON,.45)

func loft():
	# The fly house is left of the centreline in the orthophoto. Three
	# rows of paired smoke hatches and the smaller plant to its east.
	var center := Vector3(-2.72,0,-13.30)
	xf = Transform3D(Basis.IDENTITY,center)
	box(0,15.83,0,18.18,10.98,14.98,Color("aa704f"),BOND)
	box(0,10.66,0,18.45,.48,15.27,SHADE)
	box(0,20.86,0,18.31,.54,15.10,ECRU)
	box(0,21.38,0,18.36,.35,15.18,PATINA,.35)
	box(0,21.594,0,18.5,.116,15.31,LIMESTONE)
	box(0,21.666,0,18.27,.049,15.13,ROOF,ROOFING)
	for side: float in [-1.,1.]:
		for i in 3:
			var x := (i-1)*4.91
			var z := side*3.317
			box(x,21.877,z,2.5,.39,3.92,ZINC,.38)
			box(x,22.099,z,2.63,.181,4.04,ECRU,.41)
			box(x,22.192,z,.117,.056,4.03,STONE,.42)
			if not far:
				for j in 5:
					if j != 2:
						box(x+(j-2)*.475,22.192,z,.046,.028,3.85,Color("bcbaa9"))
		if far:
			for x: float in [-9.11,9.11]:
				box(x,15.654,side*7.28,.245,9.66,.49,SAND)
			for i in 3:
				box(side*9.12,19.33,(i-1)*2.9,.129,1.06,1.952,PATINA)
			for i in 6:
				box((i-2.5)*3.005,15.73,side*7.496,.062,9.66,.035,BRONZE)
			continue
		for x: float in [-9.11,9.11]:
			cut_block(Vector3(x,15.654,side*7.28),Vector3(.245,9.66,.49),.028,SAND)
		for i in 6:
			var x := (i-2.5)*3.005
			box(x,15.73,side*7.496,.054,9.66,.035,BRONZE)
			box(x+.043,15.73,side*7.496,.044,9.66,.026,SAND)
		for i in 5:
			box(side*9.09,15.73,(i-2)*3.004,.048,9.66,.05,BRONZE)
		box(0,20.533,side*7.524,18.3,.104,.082,BRONZE,.35)
		box(side*9.133,20.533,0,.092,.104,14.97,BRONZE,.35)
		for i in 3:
			box(side*9.12,19.33,(i-1)*2.9,.129,1.06,1.952,PATINA,FLUTE)
	xf = Transform3D.IDENTITY
	if far: return
	for p: Vector3 in [Vector3(9.1,10.46,-17.2),Vector3(9.1,10.46,-10.3),
			Vector3(5.7,10.46,-31.4),Vector3(-1.5,10.46,-31.4)]:
		box(p.x,10.553,p.z,2.801,.218,4.177,PATINA,.31)
		cut_block(p+U*.615,Vector3(2.44,1.02,3.94),.068,ZINC,.42)
		box(p.x,11.592,p.z,2.515,.089,4.019,STONE,.27)
		for side: float in [-1.,1.]:
			box(p.x+side*1.212,11.08,p.z,.068,.697,3.493,IRON,FLUTE)
			var fan := p + U*1.193 + Z*.934*side
			taper(fan,fan+U*.094,.803,.803,16,UMBER,.48)
			disk(fan+U*.097,.8,IRON,16)
			for i in 5:
				var v := X.rotated(U,i*PI/5.)
				pipe(fan+U*.133+v*.8,fan+U*.133-v*.8,.018,ZINC,4)
			disk(fan+U*.152,.19,ZINC,8)
	for p: Vector2 in [Vector2(-8.4,-33.),Vector2(-3.2,-25.),Vector2(5.6,-27.),Vector2(11.5,-3.3),
			Vector2(-8.,2.),Vector2(-7.4,19.),Vector2(4.8,19.),Vector2(1.8,8.)]:
		var foot := Vector3(p.x,10.44,p.y)
		rise(foot,[[0.,.63],[.108,.63,BRONZE],[.231,.297,PATINA],[.725,.29,ZINC],
				[.875,.434,IRON],[.969,.471,ZINC],[1.086,.07,STONE]],10)
		disk(foot+U*1.086,.07,STONE,8)

func terrace():
	# Four 15 cm rises, wide enough to take a bicycle straight up the
	# central aisle. The walls below the landing extend below the grade.
	box(0,.009,29.81,26.28,.842,11.64,SHADE)
	box(0,.49,29.81,26.28,.12,11.64,SAND,TERRAZZO)
	# Closed risers, inset shadows below each nosing. The landing forms
	# the fourth tread so no two top faces occupy the same plane.
	for i in 4:
		var y := .10 + .15*i
		var z := 36.83 - .40*i
		if i < 3:
			box(0,(y-.46)*.5,z-.209,14.4,y+.34,.398,SHADE)
			box(0,y-.030,z-.203,14.4,.060,.394,SAND,TERRAZZO)
		if not far:
			# Place the edge on the vertical face of the nosing.
			panel(Vector3(0,y-.019,z+.006 if i == 3 else z),14.392,.025,ECRU)
			panel(Vector3(0,y-.067,z+.006 if i == 3 else z),14.392,.024,Color("88725e"))
			for j in range(-4,5):
				box(j*1.52,y+.001,z-.195,.012,.003,.368,SHADE)
	if not far:
		for x: float in [-10.89,10.89]:
			box(x,.552,29.7,.124,.007,10.9,BRONZE,.2)
		for z: float in [31.51,35.40]:
			box(0,.552,z,21.67,.007,.106,BRONZE,.2)
	for side: float in [-1.,1.]:
		cut_block(Vector3(side*7.53,.214,35.89),Vector3(.66,1.19,1.868),.026,STONE)
		box(side*7.53,.815,35.89,.66,.061,1.874,LIMESTONE)
		if not far:
			for z: float in [35.31,36.47]:
				var s := Vector3(side*7.201,.55,z)
				plank(s,Vector3(.018,.128,.189),BRONZE)
				plank(s-X*.012*side,Vector3(.016,.052,.141),GLOW,Basis.IDENTITY,.29)
			if side > 0.:
				print_face(Vector3(7.53,.63,36.829),.5,.252,NUMBER,.018)

func colonnade():
	for side: float in [-1.,1.]:
		for center: float in FRAMES:
			var x := center*side
			for d: float in [-.762,.762]:
				var pos := x+d
				cut_block(Vector3(pos,5.10,SHAFT),Vector3(.31,9.10,.68),.028,LIMESTONE)
				if not far:
					box(pos,.611,SHAFT,.312,.122,.696,STONE)
					for y: float in [3.5,6.55]:
						box(pos,y,SHAFT,.314,.012,.684,STONE)
			# A dark slot between the lintel and the ceiling.
			cut_block(Vector3(x,8.714,SHAFT),Vector3(1.253,.383,.655),.022,STONE)
			box(x,9.434,31.968,.21,.436,4.641,STONE)
			urn(Vector3(x,PORCH,SHAFT))
		box(13.375*side,9.18,30.254,.347,.948,12.55,STONE)
		if not far:
			for z: float in [25.09,27.83,30.56,33.29,36.02]:
				box(11.94*side,9.611,z,2.551,.077,.033,SHADE)
			for lamp_x: float in [0.,4.572,9.144]:
				if side < 0. and lamp_x == 0.: continue
				for z: float in [31.62,35.11]:
					var p := Vector3(lamp_x*side,SOFFIT-.016,z)
					disk(p,.147,BRONZE,14,-U)
					disk(p-U*.006,.114,GLOW,14,-U,.78)

func urn(p: Vector3):
	if far:
		taper(p,p+U*.45,.146,.378,6,SAND)
		taper(p+U*.45,p+U*.774,.329,.156,6,LEAVES[1])
		disk(p+U*.774,.156,LEAVES[2],6)
		return
	rise(p,[[.001,.186],[.046,.213,SHADE],[.08,.217,SAND],[.139,.145,SHADE],
			[.206,.249,SAND],[.28,.332,STONE],[.384,.386,STONE],[.408,.376,SHADE],
			[.438,.399,SAND],[.486,.398,LIMESTONE],[.494,.337,SAND]],14,.044)
	disk(p+U*.49,.345,Color("4e3a31"),14)
	var root_pos := p+U*.47
	# Folded leaves grow out, then drape over the lip. Smaller coloured
	# florets pick up the pink and cream of the real porch containers.
	for i in 30:
		var dir := Z.rotated(U,i*2.4+p.x)
		var t := U.cross(dir)
		var tall := i % 3 == 0
		var tip := root_pos + dir*rng.randf_range(.31,.42) + U*rng.randf_range(-.06,.23)
		if tall:
			tip = root_pos + dir*rng.randf_range(.11,.28) + U*rng.randf_range(.29,.48)
		var shoulder := (tip+root_pos)*.5 + U*.16
		var vein := shoulder+U*.033-dir*.027
		var span := t * (.041 if tall else .076)
		for face: float in [-1.,1.]:
			tone(LEAVES[(i+1)%4])
			var a := shoulder + span*face
			var n := (vein-root_pos).cross(a-root_pos).normalized()
			if n.dot(dir+U) < 0.: n = -n
			for edge: Vector3 in [root_pos,tip]:
				var b := (vein-edge).cross(a-edge).dot(n) < 0.
				vertex(edge,n)
				vertex(vein if b else a,n)
				vertex(a if b else vein,n)
	for i in 13:
		var dir := Z.rotated(U,i*2.4+p.z)
		var head := root_pos + dir*rng.randf_range(.19,.336) + U*rng.randf_range(.159,.327)
		var n := (dir+U*.66).normalized()
		var across := U.cross(dir).normalized()
		var bloom: Color = [Color("ed756d"),Color("faabb1"),Color("fff4bc"),Color("f99975")][i%4]
		pipe(root_pos+dir*.116,head,.009,LEAVES[1],3)
		tone(bloom)
		for j in 10:
			for offset: int in [-1,1]:
				var a := across.rotated(n,TAU*j/10.)*(.064 if j%2 else .031)
				var b := across.rotated(n,TAU*(j+1)/10.)*(.031 if j%2 else .064)
				vertex(head,n*offset)
				vertex(head+(b if offset > 0 else a)+n*.015,n*offset)
				vertex(head+(a if offset > 0 else b)+n*.015,n*offset)
		# The local X axis need not be perpendicular to this flower.
		tone(GOLD)
		for j in 5:
			vertex(head+n*.019,n)
			vertex(head+n*.019+across.rotated(n,TAU*(j+1)/5.)*.019,n)
			vertex(head+n*.019+across.rotated(n,TAU*j/5.)*.019,n)

func lobby():
	# Four bronze-framed doors with a full-height sheet of glass above,
	# sidelights, a satin kick plate and paired pulls.
	panel(Vector3(0,5.077,30.07),12.192,9.054,GLASS,LOBBY)
	for i in range(-4,5):
		var x := 1.524*i
		if absi(i) < 2:
			box(x,6.516,30.103,.072,6.237,.097,BRONZE,.63)
		else:
			box(x,5.08,30.103,.083,9.061,.105,BRONZE,.63)
		if not far:
			if absi(i) < 2:
				box(x-.027,6.516,30.157,.012,6.222,.012,COPPER,.55)
			else:
				box(x-.027,5.08,30.159,.012,9.043,.012,COPPER,.55)
	box(0,3.344,30.116,12.27,.082,.136,BRONZE,.53)
	box(0,.601,30.116,12.27,.1,.136,BRONZE,.53)
	box(0,9.5,30.116,12.27,.219,.136,UMBER,.53)
	for x: float in [-2.,-1.,0.,1.,2.]:
		box(x,1.78,30.129,.091,2.447,.107,UMBER,.57)
	box(0,2.958,30.133,4.09,.082,.109,BRONZE,.65)
	if far:
		for side: float in [-1.,1.]:
			xf = Transform3D(Basis(U,side*PI*.5),Vector3(10.68*side,.55,27.03))
			panel(Vector3(0,4.35,.019),5.25,8.68,GLASS,PANE,.126)
			panel(Vector3(0,2.46,.074),5.31,.139,BRONZE)
		xf = Transform3D.IDENTITY
		return
	for i in 4:
		var x := i-1.5
		box(x,.689,30.148,.963,.215,.074,BRONZE,.58)
		box(x,.798,30.18,.939,.018,.024,HONEY,.59)
		for side: float in [-1.,1.]:
			box(x+side*.455,1.798,30.183,.022,2.246,.016,HONEY,.62)
		var handle := x+(.382 if i % 2 == 0 else -.382)
		for y: float in [1.423,1.797]:
			pipe(Vector3(handle,y,30.07),Vector3(handle,y,30.203),.019,HONEY,7)
		pipe(Vector3(handle,1.42,30.203),Vector3(handle,1.8,30.203),.022,HONEY,8)
		pipe(Vector3(x-.437,1.626,30.114),Vector3(x+.437,1.626,30.114),.022,COPPER,6)
		for side: float in [-1.,1.]:
			box(x+side*.43,1.626,30.121,.054,.085,.078,BRONZE,.5)
		# Gold safety decals.
		for y: float in [1.66,1.73]:
			panel(Vector3(x,y,30.086),.16,.023,HONEY,.51)
	# A low illuminated playbill in the sidelight, visible between the
	# two inside piers even from a glancing angle on the approach.
	cut_block(Vector3(-2.539,1.111,30.126),Vector3(.727,1.015,.085),.014,UMBER,.35)
	print_face(Vector3(-2.539,1.161,30.182),.605,.736,MOON,.47)
	for y: float in [.727,1.556]:
		box(-2.539,y,30.169,.655,.029,.049,HONEY,.55)
	for side: float in [-1.,1.]:
		var z := 27.03
		xf = Transform3D(Basis(U,side*PI*.5),Vector3(10.68*side,.55,z))
		panel(Vector3(0,4.35,.019),5.25,8.68,GLASS,PANE,.126)
		for i in 5:
			box((i-2)*1.31,4.35,.074,.077,8.68,.125,BRONZE,.55)
		for h: float in [.078,2.46,4.28,8.61]:
			box(0,h,.073,5.31,.095,.112,BRONZE,.55)
		if side>0.:
			var center := Vector3(0,2.259,.149)
			cut_block(center,Vector3(2.12,.491,.112),.022,BRONZE)
			print_face(center+Z*.067,2.032,.443,TICKETS,.24)
			cut_block(Vector3(0,.966,.21),Vector3(2.283,.101,.431),.018,STONE)
			for x: float in [-.55,.55]:
				box(x,1.072,.272,.4,.073,.253,BRONZE,.61)
				box(x,1.114,.275,.331,.019,.216,UMBER,.53)
				disk(Vector3(x,1.531,.098),.087,HONEY,14,Z)
				for j in 5:
					var at := Vector3(x,1.531,.104) + .048*X.rotated(Z,j*TAU/5.)
					disk(at,.015,UMBER,5,Z)
	xf = Transform3D.IDENTITY

func signage():
	var title := Vector3(0,7.737,SHAFT+.303)
	cut_block(title,Vector3(2.78,1.596,.164),.028,NIGHT_BLUE,.45)
	print_face(title+Z*.095,2.738,1.552,SIGN,1.,NEON)
	var transom := Vector3(0,3.18,30.184)
	cut_block(transom,Vector3(6.135,.429,.133),.014,BRONZE,.58)
	print_face(transom+Z*.079,6.059,.406,DANIEL,.235)
	if not far:
		for y: float in [2.975,3.384]:
			box(0,y,30.244,6.105,.019,.033,COPPER,.56)
		for x: float in [-1.21,1.21]:
			pipe(Vector3(x,8.49,34.747),Vector3(x,9.655,34.747),.016,IRON,5)
	for side: float in [-1.,1.]:
		var p := Vector3(4.572*side,7.045,34.72)
		var art := MOON if side<0 else PEACH
		print_face(p,2.561,2.94,art,.174,PRINT,.09)
		if far: continue
		# The same bowed cloth is visible from under the portico.
		xf = Transform3D(Basis(U,PI),p-Z*.006)
		print_face(Vector3.ZERO,2.561,2.94,art,.068,PRINT,-.09)
		xf = Transform3D.IDENTITY
		for y: float in [-1.485,1.485]:
			var end := p+U*y
			var previous := end-X*1.398
			for i in range(11):
				var f := i*.1
				var next := end+X*2.561*(f-.5)+(Z*.09-U*.046)*sin(PI*f)
				pipe(previous,next,.024,BRONZE,6)
				previous = next
			pipe(previous,end+X*1.398,.024,BRONZE,6)
			for s: float in [-1.,1.]:
				var pin := end+X*(1.24*s)
				disk(pin+Z*.038-U*signf(y)*.055,.023,HONEY,6,Z)
				pipe(pin,pin+X*.144*s+Z*.018,.01,SHADE,5)

# Projecting bronze wall packs and their pale stone backplates.
func wall_light(x: float, y: float):
	if far: return
	box(x,y,.063,.27,.474,.127,BRONZE,.55)
	box(x,y,.139,.204,.356,.145,GLOW,.37,.78)
	for dy: float in [-.194,.194]:
		box(x,y+dy,.149,.28,.065,.21,PATINA,.52)
	for offset: float in [-.073,.073]:
		box(x+offset,y,.218,.011,.343,.017,BRONZE,.48)

func exit_pair(x: float, stage := false):
	box(x,1.19,.048,2.39,2.535,.119,UMBER,.44)
	if far:
		panel(Vector3(x,1.19,.122),2.128,2.33,PATINA,.3)
		panel(Vector3(x,2.493,.157),2.68,.192,STONE)
		if stage: print_face(Vector3(x,2.935,.133),1.81,.434,STAGE,.19)
		for side: float in [-1.,1.]:
			panel(Vector3(x+side*1.6,2.389,.132),.223,.363,GLOW,.37,.78)
		return
	for s: float in [-1.,1.]:
		var leaf := x+.534*s
		cut_block(Vector3(leaf,1.157,.108),Vector3(1.039,2.313,.071),.017,PATINA,.33)
		box(leaf,.19,.156,.982,.235,.026,BRONZE,.6)
		box(leaf,1.602,.148,.306,.728,.034,BRONZE,.5)
		panel(Vector3(leaf,1.602,.179),.234,.647,GLASS,PANE,.28)
		var grip := leaf-.367*s
		pipe(Vector3(grip,.922,.201),Vector3(grip,1.253,.201),.021,HONEY)
		for y: float in [.922,1.253]:
			pipe(Vector3(grip,y,.141),Vector3(grip,y,.201),.015,HONEY)
		box(x+1.146*s,1.231,.139,.078,2.44,.113,SAND)
		wall_light(x+s*1.601,2.39)
	cut_block(Vector3(x,2.525,.124),Vector3(2.68,.191,.378),.028,STONE)
	if stage:
		box(x,2.935,.057,1.872,.496,.124,BRONZE,.55)
		print_face(Vector3(x,2.935,.133),1.81,.434,STAGE,.19)

func vitrine(x: float, art: Rect2):
	box(x,1.681,.085,1.822,1.998,.194,BRONZE,.37)
	print_face(Vector3(x,1.681,.195),1.69,1.871,art,.22)
	if far: return
	cut_block(Vector3(x,2.71,.142),Vector3(1.989,.105,.335),.018,PATINA,.55)
	for s: float in [-1.,1.]:
		box(x+.882*s,1.688,.194,.031,1.949,.042,HONEY,.44)
		box(x,1.679+.966*s,.196,1.747,.024,.026,HONEY,.44)
	box(x,2.645,.225,1.564,.032,.043,GLOW,.17,.25)

func loading_bay(x: float):
	box(x,2.02,.062,4.093,4.185,.128,BRONZE,.54)
	panel(Vector3(x,1.993,.14),3.759,3.99,ZINC,FLUTE)
	if far: return
	for s: float in [-1.,1.]:
		cut_block(Vector3(x+1.996*s,2.034,.155),Vector3(.183,4.131,.239),.021,PATINA,.41)
		box(x+1.995*s,.513,.253,.15,1.17,.147,Color("d5a248"))
		wall_light(x+2.351*s,3.512)
	cut_block(Vector3(x,4.21,.134),Vector3(4.424,.282,.419),.034,STONE)
	box(x,.173,.154,3.808,.338,.066,PATINA,.43)
	for i in 4:
		box(x+(i-1.5)*.893,2.233,.159,.752,.311,.043,UMBER,.48)
		panel(Vector3(x+(i-1.5)*.893,2.233,.19),.68,.237,GLASS,PANE,.068)

func high_light(x: float, y: float, width: float, panes: int):
	box(x,y,.041,width+.139,1.69,.107,BRONZE,.34)
	panel(Vector3(x,y,.109),width,1.56,GLASS,PANE,.247)
	if far:
		for i in range(1,panes):
			panel(Vector3(x+width*(float(i)/panes-.5),y,.148),.074,1.615,HONEY)
		panel(Vector3(x,y-.906,.133),width+.291,.149,SAND)
		return
	for i in range(1,panes):
		box(x+width*(float(i)/panes-.5),y,.146,.066,1.615,.084,HONEY,.5)
	box(x,y+.315,.124,width,.049,.072,BRONZE,.52)
	box(x,y-.906,.069,width+.291,.149,.285,SAND)
	box(x,y+.89,.071,width+.29,.119,.219,STONE)

func drain(x: float):
	if far:
		panel(Vector3(x,4.816,.175),.182,9.635,PATINA)
		return
	cut_block(Vector3(x,4.816,.092),Vector3(.176,9.635,.169),.029,PATINA,.5)
	box(x,9.36,.121,.344,.542,.258,ZINC,.56)
	for i in 4:
		box(x,1.232+2.47*i,.091,.206,.088,.211,BRONZE,.4)

func service():
	for side: float in [-1.,1.]:
		xf = Transform3D(Basis(U,PI*.5*side),X*13.34*side)
		# Full-height sound walls between the auditorium and the green.
		# Stack the windows over the staff areas at either end.
		for z: float in [-28.11,17.96]:
			high_light(-z*side,6.20,5.07,6)
		exit_pair(-11.7*side)
		exit_pair(-1.98*side)
		if side < 0.:
			loading_bay(-15.48)
			exit_pair(-24.32,true)
		else:
			exit_pair(26.22,true)
			high_light(32.91,6.20,3.22,4)
		vitrine(-18.22*side, MOON if side > 0. else PEACH)
		for z: float in [-35.756,-21.28,-7.285,6.831,22.991]:
			drain(-z*side)
		if far: continue
		for z: float in [-34.99,-23.04,-19.68,-10.541,-1.402,7.722,15.13,21.59]:
			var x := -z*side
			if side < 0. and z < -22.: continue
			cut_block(Vector3(x,4.497,.043),Vector3(.284,8.062,.124),.022,Color("ae6e54"),BOND)
			for y: float in [.568,2.18,8.19]:
				box(x,y,.057,.309,.545 if y==2.18 else (.405 if y>3. else .27),.145,STONE)
		for z: float in [-12.884,-4.561,5.192,14.16]:
			if z < -12. and side < 0.: continue
			box(-z*side,7.223,.037,1.276,.94,.139,BRONZE,.44)
			panel(Vector3(-z*side,7.223,.124),1.139,.806,PATINA,FLUTE)
		for z: float in [-32.17,-19.288,-8.72,6.105,20.205]:
			wall_light(-z*side,3.16)
		for z: float in [24.,30.005]:
			cut_block(Vector3(-z*side,4.509,-2.693),Vector3(.187,8.08,.233),.021,STONE)
	# North face, behind the stage. The office windows are set over the
	# small service entrance, away from the doors for moving scenery.
	xf = Transform3D(Basis(U,PI),-Z*36.34)
	exit_pair(-6.496,true)
	loading_bay(6.087)
	high_light(-6.41,6.151,7.621,7)
	high_light(5.964,6.151,5.776,5)
	for x: float in [-12.476,-2.232,12.476]: drain(x)
	cut_block(Vector3(-6.442,4.063,.099),Vector3(5.133,.784,.199),.026,BRONZE,.46)
	print_face(Vector3(-6.442,4.063,.213),4.97,.69,NAME,.12)
	if not far:
		for x: float in [-10.914,10.92]: wall_light(x,3.202)
		for x: float in [-1.207,.468]:
			box(x,2.99,.057,1.351,1.129,.133,BRONZE)
			panel(Vector3(x,2.99,.145),1.22,.986,PATINA,FLUTE)
	xf = Transform3D.IDENTITY

