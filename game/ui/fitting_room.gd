extends Control
## A Godot render of the shop behind the live turntable. Keep the window by the
## right edge and the floor under the turntable, even in portrait layouts.
var shop: Texture2D = load("res://ui/bike_shop.png")
var preview_rect := Rect2()
var close_up := false

func _ready():
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	resized.connect(queue_redraw)

func frame(rect: Rect2, head: bool):
	preview_rect = rect
	close_up = head
	queue_redraw()

func _draw():
	if size.x<1 or size.y<1: return
	var visible_h := preview_rect.end.y if size.y>size.x*1.05 and preview_rect.size.y>0 else size.y
	var span := shop.get_size()
	var s := maxf(size.x/span.x,visible_h/span.y)
	var offset := Vector2((size.x-span.x*s)*.69,(visible_h-span.y*s)*.65)
	draw_rect(Rect2(Vector2.ZERO,size),Color("603c28"))
	draw_texture_rect(shop,Rect2(offset,span*s),false)
	if close_up or preview_rect.size.y<1.: return
	# The contact shadow is in window space so it can extend past the
	# transparent preview's clipping rectangle on a narrow display.
	var floor_at := preview_rect.position + preview_rect.size * Vector2(.49,.918)
	var radius := minf(preview_rect.size.x*.41,preview_rect.size.y*.318)
	draw_set_transform(floor_at,0.,Vector2(1.,.186))
	for i in 14:
		draw_circle(Vector2.ZERO,radius*(1.2-.043*i),Color("451a0d0c"),true,-1,true)

static func pedestal(host: Node):
	# Turned walnut, two brass inlays, and a felt-covered top.
	for row in [[.542,.568,-.107,.021,"613b28"],[.576,.586,-.09,.015,"e4a45a"],
			[.58,.58,-.061,.043,"7b492b"],[.583,.602,-.035,.014,"a86a36"],
			[.603,.597,-.022,.013,"efb85d"],[.592,.584,-.011,.009,"994e2a"],
			[.565,.563,-.004,.007,"be8748"],[.54,.538,.001,.004,"4d563c"],
			[.519,.519,.004,.002,"dbc07b"],[.509,.509,.006,.002,"57744d"]]:
		var disc := MeshInstance3D.new()
		var shape := CylinderMesh.new()
		shape.bottom_radius = row[0]
		shape.top_radius = row[1]
		shape.height = row[3]
		shape.radial_segments = 64
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(row[4])
		mat.roughness = .9
		mat.metallic_specular = .15
		shape.material = mat
		disc.mesh = shape
		disc.position.y = row[2]
		host.add_child(disc)
	# Soft oval under both shoes. It follows the rider, never the camera.
	var shade := MeshInstance3D.new()
	var texture := GradientTexture2D.new()
	texture.fill = GradientTexture2D.FILL_RADIAL
	texture.fill_from = Vector2(.5,.5)
	texture.fill_to = Vector2(1.,.5)
	texture.gradient = Gradient.new()
	texture.gradient.colors = PackedColorArray([Color("1e120abe"),Color("1e120a00")])
	var shadow := StandardMaterial3D.new()
	shadow.albedo_texture = texture
	shadow.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	shadow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var plane := PlaneMesh.new()
	plane.size = Vector2(.84,.65)
	plane.material = shadow
	shade.mesh = plane
	shade.position.y = .011
	host.add_child(shade)
