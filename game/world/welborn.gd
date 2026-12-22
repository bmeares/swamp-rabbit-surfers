extends RefCounted
## Welborn Street, from the adaptive sports center to the southeast workshops.
## Local +Z points to the Reedy. The surveyed SW corner at 147 Welborn is u=0.
const ORIGIN := Vector2(-1206.3,-867.1)
const ALONG := Vector2(0.7431449274,0.6691304932)
const OUT := Vector2(-ALONG.y,ALONG.x)
const AXES := Basis(Vector3(ALONG.x,0,ALONG.y),Vector3.UP,Vector3(OUT.x,0,OUT.y))
const BASE := Vector3(ORIGIN.x,0,ORIGIN.y)
const DIR := "res://world/market/commons_"
const FONT = preload("res://ui/ui_fonts.gd")
const BOUNDS := Rect2(-1328,-996,321,324)
# Start, end, trail face, rear wall, finished floor, top of parapet.
# Shared wall centers come from game/data/buildings.json, not the kit grid.
const LOTS := [
	[-87.15,-55.72,-.26,-28.2,7.34,15.44],
	[-55.72,-24.9,-.16,-28.4,7.34,15.44],
	[-24.9,0.,0.,-28.4,7.48,15.38],
	[0.,68.7,.48,-27.63,7.91,13.39],
	[68.7,115.35,1.51,-28.2,6.72,14.58],
	[115.35,145.35,2.24,-28.5,6.69,14.54],
	[145.35,175.8,2.23,-28.54,6.90,13.02],
	[175.8,205.91,2.13,-28.5,7.39,13.21],
]
const PARTS := ["pavilion","hall","cycles","workshops"]
const BREAKS := [0,3,4,6,8]
# The four county footprints at the north end include two narrow suites
# inside a single long metal warehouse.
const CENTERS := [-71.,-48.,-32.,-12.,34.,92.,130.,160.,190.]
const STEPS := [
	# center u, deck edge, floor altitude, run, width, lower end altitude
	[-12.15,5.45,7.48,2.04,3.6,6.20],
	[24.4,5.22,7.91,2.3,3.42,6.62],
	[49.65,5.22,7.91,2.95,3.74,6.31],
	[63.55,5.22,7.91,3.1,2.8,6.23],
]
const APRONS := [
	[-84.,-25.,-.46,3.45,[[-76.,2.],[-41.,2.2]]],
	[-25.,0.,4.7,8.86,[[-12.15,2.28]]],
	[0.,13.7,.32,9.12,[[2.,2.29]]],
	[13.7,68.7,4.91,10.54,[[24.4,2.242],[49.65,2.299],[63.55,1.8]]],
	[68.7,115.35,1.3,7.53,[[79.55,1.87],[94.84,2.83],[111.9,1.89]]],
	[115.35,205.5,1.96,5.1,[[121.43,1.9],[136.7,1.84],[160.35,1.46],[184.52,1.83]]],
]
const TABLES := [16.5,32.9,42.7,57.6]
const BAYS := [-19.8,-4.3]
const FONT_BASE := 84

static func to_map(u: float, z: float) -> Vector2:
	return ORIGIN + ALONG*u + OUT*z

static func in_patio(at: Vector2) -> bool:
	if not BOUNDS.has_point(at): return false
	var delta := at - ORIGIN
	var u := ALONG.dot(delta)
	var v := OUT.dot(delta)
	if v < -1. or v > 16.7: return false
	for area in APRONS:
		if u<area[0]-.75 or u>area[1]+.75: continue
		if v<=area[3]+.6: return true
		for path in area[4]:
			if absf(u-path[0])<path[1]+.7: return true
	return false

static func _box(body: StaticBody3D, at: Vector3, size: Vector3, basis := Basis.IDENTITY):
	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	cs.shape = shape
	cs.transform = Transform3D(basis,at)
	body.add_child(cs)

static func _slope(body: StaticBody3D, top: Vector3, bottom: Vector3, wide: float):
	var forward := (bottom-top).normalized()
	var across := Vector3(forward.z,0,-forward.x).normalized()
	var up := forward.cross(across)
	_box(body,(top+bottom)*.5-up*.11,Vector3(wide,.22,top.distance_to(bottom)), Basis(across,up,forward))

static func _letter(parent: Node3D, words: String, at: Vector3, em: float, serif := false, dark := false):
	var sign := Label3D.new()
	sign.text = words
	sign.font = FONT.heading() if serif else FONT.bold()
	sign.pixel_size = em/FONT_BASE
	sign.font_size = FONT_BASE
	sign.modulate = Color("355044") if dark else Color("fff5db")
	sign.position = at
	sign.double_sided = false
	sign.outline_size = 0
	sign.visibility_range_end = 84.0
	sign.visibility_range_end_margin = 5.0
	parent.add_child(sign)

# The park facilities building backs onto Welborn Street. The catalog's
# stepped footprint agrees with the orthophoto but its extruded height is
# almost twice the 3.66 m county roof height. Local +Z faces the play area.
const GARDEN_LOT := "dt_m0968_m0785"
const GARDEN_FACE := Vector3(-971.53,6.1328125,-780.165)
const GARDEN_BEARING := -39.136 * PI / 180.
static func _facilities(host: Node3D, server: bool):
	var body := StaticBody3D.new()
	body.name = "UnityPavilion"
	body.position = GARDEN_FACE
	body.rotation.y = GARDEN_BEARING
	_box(body,Vector3(0.,1.82,-3.865),Vector3(15.58,3.68,7.73))
	_box(body,Vector3(-1.235,1.61,-10.555),Vector3(13.11,3.26,5.65))
	_box(body,Vector3(0.,3.48,.92),Vector3(16.49,.36,1.84))
	for side in [-1.,1.]:
		_box(body,Vector3(7.26*side,1.68,1.25),Vector3(.21,3.36,.21))
	if not server:
		var building := MeshInstance3D.new()
		building.name = "Shelter"
		building.mesh = load("res://world/market/unity_pavilion.res")
		building.visibility_range_end = 676.
		body.add_child(building)
		_letter(body,"Unity Park",Vector3(0.,2.05,.178),.538,true)
		_letter(body,"GREENVILLE",Vector3(0.,1.578,.185),.18)
		for side in [-1.,1.]:
			_letter(body,"Restrooms",Vector3(5.282*side,2.597,.14),.244)
	host.add_child(body)

static func build(host: Node3D, server: bool):
	_facilities(host,server)
	var row := Node3D.new()
	row.name = "TheCommons"
	row.transform = Transform3D(AXES,BASE)
	var hull := StaticBody3D.new()
	hull.name = "WelbornStreet"
	row.add_child(hull)
	for lot in LOTS:
		var width: float = lot[1]-lot[0]
		var depth: float = lot[2]-lot[3]
		_box(hull,Vector3((lot[1]+lot[0])*.5,(lot[5]+3.)*.5,lot[2]-depth*.5),Vector3(width,lot[5]-3.,depth))
	# Timber decks and their approaches have continuous collision across treads.
	_box(hull,Vector3(-12.35,6.74,2.7),Vector3(24.52,1.48,5.5))
	_box(hull,Vector3(40.85,6.955,2.83),Vector3(54.3,1.91,4.78))
	for step in STEPS:
		var start := Vector3(step[0],step[2],step[1])
		_slope(hull,start,Vector3(step[0],step[5],step[1]+step[3]),step[4])
	_slope(hull,Vector3(13.7,7.91,3.9),Vector3(2.0,6.41,3.9),2.64)
	for edge in [[13.7,22.64],[26.16,47.73],[51.57,62.1],[65.,68.],[ -24.61,-14.01],[-10.29,-.09]]:
		var y := 8.41 if edge[0]>0. else 7.98
		_box(hull,Vector3((edge[0]+edge[1])*.5,y,5.32 if edge[0]<0. else 5.12),Vector3(edge[1]-edge[0],1.,.095))
	for x in TABLES:
		_box(hull,Vector3(x,8.29,3.32),Vector3(2.55,.76,1.54))
	for x in BAYS:
		_box(hull,Vector3(x,7.86,3.27),Vector3(2.55,.76,1.54))
	for x in [-24.27,-17.94,-6.64,-.34]:
		_box(hull,Vector3(x,9.9,4.83),Vector3(.22,5.,.22))
	for x in [75.41,83.24,91.07,98.9,106.73,114.56]:
		_box(hull,Vector3(x,8.,4.1),Vector3(.22,4.,.22))
	if not server:
		var paths := MeshInstance3D.new()
		paths.name = "WalkToTrail"
		paths.mesh = load(DIR+"paths.res")
		paths.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		paths.visibility_range_end = 243.
		row.add_child(paths)
		for part in PARTS:
			for far in [false,true]:
				var model := MeshInstance3D.new()
				model.name = part.capitalize() + ("Far" if far else "Near")
				model.mesh = load(DIR+part+("_far" if far else "")+".res")
				model.visibility_range_begin = 134. if far else 0.
				model.visibility_range_end = 590. if far else 134.
				model.visibility_range_begin_margin = 5. if far else 0.
				model.visibility_range_end_margin = 10. if far else 5.
				if far: model.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				row.add_child(model)
		_letter(row,"THE COMMONS",Vector3(-12.,13.48,4.98),1.04)
		_letter(row,"The",Vector3(46.18,12.501,1.163),.62,true)
		_letter(row,"C O M M O N S",Vector3(50.27,12.427,1.163),1.14)
		_letter(row,"COMMONS",Vector3(8.65,10.64,.70),.79,false,true)
		_letter(row,"1 4 7    W E L B O R N",Vector3(8.65,9.9,.702),.332,false,true)
		_letter(row,"GREENVILLE   BIKE & TRI",Vector3(94.84,10.61,4.48),.814)
		_letter(row,"ADAPTIVE SPORTS CENTER",Vector3(-41.,11.07,1.37),.614)
	host.add_child(row)
