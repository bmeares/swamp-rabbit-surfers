extends CanvasLayer
# Duck Derby victory: a diagonal split screen, both halves on the winner's duck (b95: the
# top-left half used to show the winning rider on the bank; the owner wants the duck).
# Top-left triangle: a close portrait of the crowned duck; bottom-right: the wider orbit
# of it bobbing on the river. Two SubViewports share the live World3D and are composited
# by one small canvas shader with a diagonal mask and a bold divider in the winner's colour.
# Each view renders at the window's real pixel size (b95: was .55 of the canvas-unit rect,
# i.e. 704x396 stretched over a 1080p screen), natively on Auto or at the explicit resolution,
# and while the split covers the screen the main views stop rendering 3D, so the pair costs
# about two close-up views. Everything is freed by finish()/_exit_tree.
const DUCK=preload("res://party/duck_derby_duck.gd")
const HERO_DIST:=2.9             # portrait camera distance from the duck (m)
const HERO_FOV:=44.0
const DUCK_FOV:=40.0
## Each triangle's subject sits at its centroid, not the screen centre: a lens shift (frustum offset) moves
## it there, so the composite samples both views 1:1 with no offset (the old UV offset clamped the edge
## rows into streaks along the bottom-left and top-right). Fractions of the view, + = right / down.
const HERO_ANCHOR:=Vector2(.33,.35)
const DUCK_ANCHOR:=Vector2(.67,.65)
const HERO_SIDE:=deg_to_rad(18.0) # portrait: a little off the duck's nose
const VIEW_FAR:=140.0            # both cameras only need the finish reach: far clutter is culled
const CONFETTI:=42
const HOP_AT:=.3                 # the hop/spin lands on the fanfare
const HOP_TIME:=.75
const HOP_HEIGHT:=.85
const TROPHY_TURN:=35.0          # front three-quarter to the camera
# Crown sits above (or tilted on) each accessory so both read.
const CROWN_AT:={"top_hat":Vector3(0,1.6,-.36),"party_hat":Vector3(0,1.44,-.36),"captain":Vector3(0,1.33,-.36),"bow":Vector3(.04,1.3,-.36),"sunglasses":Vector3(0,1.2,-.36),"scarf":Vector3(0,1.2,-.36)}
const SHADER:="shader_type canvas_item;
uniform sampler2D hero_view:filter_linear,repeat_disable;
uniform sampler2D duck_view:filter_linear,repeat_disable;
uniform vec4 line_color:source_color=vec4(1.0,0.8,0.2,1.0);
uniform float aspect=1.6;
uniform float reveal=1.0;
void fragment(){
 vec2 uv=UV;
 float d=((uv.x-0.5)*aspect+(uv.y-0.5))/sqrt(aspect*aspect+1.0);
 float w=0.012;
 vec4 a=texture(hero_view,uv);
 vec4 b=texture(duck_view,uv);
 vec4 c=d<0.0?a:b;
 float edge=1.0-smoothstep(w,w+0.004,abs(d));
 float ink=1.0-smoothstep(w+0.004,w+0.009,abs(d));
 c=mix(c,vec4(0.08,0.06,0.1,1.0),ink*(1.0-edge));
 c=mix(c,line_color,edge);
 COLOR=vec4(c.rgb,reveal);
}"
var game: RefCounted
var visuals: Node3D
var winner:=""
var _hero_port: SubViewport
var _duck_port: SubViewport
var _hero_cam: Camera3D
var _duck_cam: Camera3D
var _screen: ColorRect
var _title: Label
var _confetti: Control
var _crown: MeshInstance3D
var _time:=0.0
var finished:=false
var _tags: Array=[]
var _view_size:=Vector2.ZERO
var _covering:=false
var _covered: Array=[]

func setup(owner_game: RefCounted,owner_visuals: Node3D,winner_id: String):
	game=owner_game;visuals=owner_visuals;winner=winner_id;layer=30
	var size:=target_size()
	_hero_port=_port(size);_duck_port=_port(size)
	_hero_cam=Camera3D.new();_hero_cam.far=VIEW_FAR;_hero_port.add_child(_hero_cam);_hero_cam.current=true
	_duck_cam=Camera3D.new();_duck_cam.far=VIEW_FAR;_duck_port.add_child(_duck_cam);_duck_cam.current=true
	var lane: int=game.local_lane(winner)
	var color:=DUCK.body_color(lane)
	_screen=ColorRect.new();_screen.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT);_screen.mouse_filter=Control.MOUSE_FILTER_IGNORE
	var material:=ShaderMaterial.new();var shader:=Shader.new();shader.code=SHADER;material.shader=shader
	material.set_shader_parameter("hero_view",_hero_port.get_texture());material.set_shader_parameter("duck_view",_duck_port.get_texture())
	material.set_shader_parameter("line_color",color);_screen.material=material;add_child(_screen)
	_confetti=Control.new();_confetti.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT);_confetti.mouse_filter=Control.MOUSE_FILTER_IGNORE
	_confetti.draw.connect(_paint_confetti);add_child(_confetti)
	_title=Label.new();_title.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT);_title.mouse_filter=Control.MOUSE_FILTER_IGNORE
	_title.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER;_title.vertical_alignment=VERTICAL_ALIGNMENT_BOTTOM
	_title.text="%s\nWINS THE DUCK DERBY!" % game.party.participant_name(winner).to_upper()
	_title.add_theme_color_override("font_color",Color("fff4d6"));_title.add_theme_color_override("font_outline_color",Color("1b1420"))
	_title.add_theme_constant_override("outline_size",18);add_child(_title)
	_crown=MeshInstance3D.new();_crown.mesh=_crown_mesh();var duck: Node3D=visuals.duck_node(winner)
	if is_instance_valid(duck):duck.add_child(_crown);_crown.position=CROWN_AT.get(DUCK.ACCESSORIES[posmod(lane,DUCK.ACCESSORIES.size())],Vector3(0,1.2,-.36));_crown.rotation.z=.22
	_hide_tags(true)
	_layout()

## The window's real pixels (not the canvas-unit visible rect, which canvas_items stretch keeps at the
## 1280x720 base): the composite then samples each view 1:1.
func target_size() -> Vector2i:
	var window: Window=visuals.get_window()
	var pixels: Vector2=Vector2(window.size) if window else visuals.get_viewport().get_visible_rect().size
	return Vector2i(pixels.max(Vector2(64,64)))

func _port(size: Vector2i) -> SubViewport:
	var port:=SubViewport.new();port.size=size;port.render_target_update_mode=SubViewport.UPDATE_ALWAYS
	# Auto cinematics use native pixels; explicit resolution choices still apply.
	var main: Viewport=visuals.get_tree().root
	port.scaling_3d_scale=preload("res://ui/viewport_pixels.gd").cinematic_scale(main)
	port.scaling_3d_mode=main.scaling_3d_mode if port.scaling_3d_scale<1.0 else Viewport.SCALING_3D_MODE_BILINEAR
	port.screen_space_aa=main.screen_space_aa
	port.msaa_3d=Viewport.MSAA_DISABLED;port.positional_shadow_atlas_size=0;add_child(port)
	return port

func _crown_mesh() -> Mesh:
	var parts: Array=[]
	DUCK._cyl(parts,Vector3(0,0,0),.24,.12,Color("ffd23f"))
	for k in 5:
		var a:=k*TAU/5.0
		DUCK._cone(parts,Vector3(cos(a)*.2,.15,sin(a)*.2),Vector3.ZERO,.07,.2,Color("ffd23f"))
		DUCK._sphere(parts,Vector3(cos(a)*.2,.27,sin(a)*.2),Vector3(.035,.035,.035),Color("ff4f6d"))
	var arrays:=[];arrays.resize(Mesh.ARRAY_MAX)
	var verts:=PackedVector3Array();var normals:=PackedVector3Array();var colors:=PackedColorArray();var indices:=PackedInt32Array()
	for part: Array in parts:
		var source: Array=part[0];var xf: Transform3D=part[1];var base:=verts.size()
		for i in source[Mesh.ARRAY_VERTEX].size():verts.append(xf*source[Mesh.ARRAY_VERTEX][i]);normals.append((xf.basis*source[Mesh.ARRAY_NORMAL][i]).normalized());colors.append(part[2])
		for index: int in source[Mesh.ARRAY_INDEX]:indices.append(base+index)
	arrays[Mesh.ARRAY_VERTEX]=verts;arrays[Mesh.ARRAY_NORMAL]=normals;arrays[Mesh.ARRAY_COLOR]=colors;arrays[Mesh.ARRAY_INDEX]=indices
	var mesh:=ArrayMesh.new();mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	var material:=DUCK.material();material.emission_enabled=true;material.emission=Color("8a6400");material.metallic=.5
	mesh.surface_set_material(0,material)
	return mesh

func _layout():
	var view:=visuals.get_viewport().get_visible_rect().size
	_screen.material.set_shader_parameter("aspect",view.x/maxf(1.0,view.y))
	var size:=target_size()
	for port: SubViewport in [_hero_port,_duck_port]:
		if is_instance_valid(port) and port.size!=size:port.size=size
	var ratio:=float(size.x)/maxf(1.0,float(size.y))
	_lens(_hero_cam,HERO_FOV,HERO_ANCHOR,ratio);_lens(_duck_cam,DUCK_FOV,DUCK_ANCHOR,ratio)
	_title.add_theme_font_size_override("font_size",roundi(clampf(view.y/800.0,.55,2.0)*46))
	_title.offset_bottom=-view.y*.05

func _process(dt: float):
	if finished:return
	_time+=dt
	var duck: Node3D=visuals.duck_node(winner)
	if is_instance_valid(duck):
		var s: float=game.course.project_global(Vector2(duck.global_position.x,duck.global_position.z)).x
		var f: Vector3=game.course.forward3(s);var r: Vector3=f.cross(Vector3.UP)
		var orbit:=1.05+.18*sin(_time*.6)
		var base: Vector3=duck.global_position-Vector3.UP*trophy_lift()
		_duck_cam.global_position=base+(-f*cos(orbit)*4.4+r*sin(orbit)*4.4)+Vector3.UP*1.35
		_duck_cam.look_at(base+Vector3.UP*.85,Vector3.UP)
		_aim_hero(base,duck.global_position)
	var reveal:=clampf(_time/.35,0,1)*clampf((float(game.data().get("victory_left",1.0)))/.4,0,1)
	_screen.material.set_shader_parameter("reveal",reveal)
	_title.modulate.a=reveal;_confetti.modulate.a=reveal
	_title.scale=Vector2.ONE*(1.0+.06*sin(_time*5.0))
	_title.pivot_offset=_title.size*Vector2(.5,.9)
	var view:=visuals.get_viewport().get_visible_rect().size
	if view!=_view_size:_view_size=view;_layout()
	_cover(reveal>=1.0)
	_confetti.queue_redraw()

## Same field of view as a perspective camera of `fov`, with the look direction landing on `anchor`.
static func _lens(cam: Camera3D,fov: float,anchor: Vector2,ratio: float):
	if not is_instance_valid(cam):return
	var height:=2.0*cam.near*tan(deg_to_rad(fov)*.5)
	cam.projection=Camera3D.PROJECTION_FRUSTUM;cam.size=height
	cam.frustum_offset=Vector2((.5-anchor.x)*height*ratio,(anchor.y-.5)*height)

## Portrait: in front of the duck's face (trophy_yaw turns it TROPHY_TURN past the orbit camera),
## a little to one side, looking at the head as it hops and spins.
func _aim_hero(base: Vector3,duck_at: Vector3):
	var to: Vector3=_duck_cam.global_position-base;to.y=0
	if to.length_squared()<.01:return
	var face:=to.normalized().rotated(Vector3.UP,deg_to_rad(TROPHY_TURN)+HERO_SIDE)
	_hero_cam.global_position=base+face*HERO_DIST+Vector3.UP*.95
	_hero_cam.look_at(duck_at+Vector3.UP*.9,Vector3.UP)

## Once the split fully covers the screen, the main view (and couch split views) under it
## stop rendering 3D: only the two small SubViewports draw the world.
func _cover(on: bool):
	if on==_covering:return
	_covering=on
	if on:
		var root: Viewport=visuals.get_tree().root
		for port: Viewport in [root]+root.find_children("*","SubViewport",true,false):
			if port==_hero_port or port==_duck_port or port.disable_3d:continue
			_covered.append(weakref(port));port.disable_3d=true
	else:
		for ref: WeakRef in _covered:
			var port: Viewport=ref.get_ref()
			if is_instance_valid(port):port.disable_3d=false
		_covered.clear()

## The trophy duck turns front three-quarter to its camera, then hops and spins on the fanfare.
func trophy_yaw(at: Vector3) -> float:
	if not is_instance_valid(_duck_cam):return 0.0
	var to: Vector3=_duck_cam.global_position-at
	var u:=clampf((_time-HOP_AT)/HOP_TIME,0,1)
	return atan2(-to.x,-to.z)+deg_to_rad(TROPHY_TURN)+TAU*smoothstep(0.0,1.0,u)
func trophy_lift() -> float:
	var u:=(_time-HOP_AT)/HOP_TIME
	return sin(u*PI)*HOP_HEIGHT if u>0.0 and u<1.0 else 0.0

## World name tags would clutter both triangles; the title names the winner.
func _hide_tags(hidden: bool):
	if game==null or not is_instance_valid(game.party):return
	for child in game.party.get_children():
		if child is Node3D and child.get_script()!=null and str(child.get_script().resource_path).ends_with("participant_labels.gd"):
			if hidden:_tags.append({"ref":weakref(child),"visible":child.visible});child.visible=false
	if not hidden:
		for entry: Dictionary in _tags:
			var node: Node3D=entry.ref.get_ref()
			if is_instance_valid(node):node.visible=entry.visible
		_tags.clear()

func _paint_confetti():
	var size:=_confetti.size
	for i in CONFETTI:
		var seed:=float(i)*12.9898
		var x:=fposmod(sin(seed)*43758.5,1.0)*size.x
		var y:=fposmod(_time*(.18+fposmod(seed*.13,.2))+fposmod(seed*.71,1.0),1.0)*size.y
		var c: Color=DUCK.BODY_COLORS[i%DUCK.BODY_COLORS.size()]
		_confetti.draw_set_transform(Vector2(x+sin(_time*3.0+seed)*18.0,y),_time*4.0+seed,Vector2.ONE)
		_confetti.draw_rect(Rect2(-5,-3,10,6),c)
	_confetti.draw_set_transform(Vector2.ZERO,0,Vector2.ONE)

func finish():
	if finished:return
	finished=true
	if is_instance_valid(_crown):_crown.queue_free()
	_hide_tags(false)
	_cover(false)
	queue_free()

func _exit_tree():
	_hide_tags(false)
	_cover(false)
	if is_instance_valid(_crown):_crown.queue_free()
