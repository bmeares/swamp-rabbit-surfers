extends Node3D
# Shared comic-book hit presentation for Party games (local only; every peer
# presents its own copy by diffing host state counters).
#   ComicFX.ensure(party) -> Node      one pooled node under party._world
#   pop(at, word, color, size)         starburst + outlined word, billboard, punch-scale then fade
#   explode(at, radius, color)         flash sphere + shock ring + debris spokes + smoke puffs
# Fixed pools, no particles, no lights, no allocations after setup.
const NODE_NAME:="ComicFX"
const POP_SLOTS:=14
const BLAST_SLOTS:=6
const POP_LIFE:=.68
const POP_PUNCH:=.07       # grow-in time
const POP_HOLD:=.13        # "hit-stop": the word freezes at full size briefly
const POP_FADE:=.22
const POP_RISE:=.55
const STAR_POINTS:=12
const STAR_RADIUS:=.95
const BLAST_LIFE:=.95
const DEBRIS:=8
const PUFFS:=3
const INK:=Color("1b1420")
const MAX_STEP:=1.0/30.0      # a hitch never skips a pop's punch
const READABLE_DISTANCE:=14.0 # beyond this the pop grows so far (Shared) cameras still read it
const MAX_VIEW_FRACTION:=.2   # a pop (punch included) never exceeds ~1/5 of the view height
const POP_HEIGHT:=2.2         # world height of a size-1 burst (ink star)

var _pops: Array=[]
var _blasts: Array=[]
var _next_pop:=0
var _next_blast:=0
var _now:=0.0
var _reduced:=false

static func ensure(party: Node) -> Node:
	var world: Node=party.get("_world")
	if not is_instance_valid(world):return null
	var existing: Node=world.get_node_or_null(NODE_NAME)
	if existing:return existing
	var fx: Node3D=load("res://party/comic_fx.gd").new()
	fx.name=NODE_NAME
	world.add_child(fx)
	return fx

func _ready():
	_reduced=preload("res://player/feel_prefs.gd").reduce_motion()
	var star_fill:=_star_mesh(STAR_RADIUS,STAR_RADIUS*.62)
	var star_ink:=_star_mesh(STAR_RADIUS*1.16,STAR_RADIUS*.74)
	var font:=FontVariation.new()
	font.base_font=load("res://ui/fonts/sourcesans3/SourceSans3.ttf")
	font.variation_embolden=.9
	font.variation_transform=Transform2D(Vector2(1,0),Vector2(-.18,1),Vector2.ZERO) # comic lean
	for index in POP_SLOTS:_pops.append(_make_pop(star_fill,star_ink,font))
	for index in BLAST_SLOTS:_blasts.append(_make_blast())

func _unshaded(color: Color,priority: int,depth_test:=true) -> StandardMaterial3D:
	var material:=StandardMaterial3D.new()
	material.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
	material.cull_mode=BaseMaterial3D.CULL_DISABLED
	material.albedo_color=color
	material.no_depth_test=not depth_test
	material.render_priority=priority
	return material

func _star_mesh(outer: float,inner: float) -> ArrayMesh:
	var points:=PackedVector3Array()
	for index in STAR_POINTS*2:
		var angle:=index*PI/STAR_POINTS
		# Uneven spikes read as hand-drawn rather than a perfect gear.
		var radius:=outer*(1.0 if index%4==0 else .84) if index%2==0 else inner
		points.append(Vector3(cos(angle)*radius*1.25,sin(angle)*radius,0))
	var vertices:=PackedVector3Array()
	for index in points.size():
		vertices.append_array([Vector3.ZERO,points[index],points[(index+1)%points.size()]])
	var arrays:=[]
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX]=vertices
	var mesh:=ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	return mesh

func _make_pop(star_fill: Mesh,star_ink: Mesh,font: Font) -> Dictionary:
	var root:=Node3D.new();root.visible=false;add_child(root)
	var billboard:=Node3D.new();root.add_child(billboard)
	var ink:=MeshInstance3D.new();ink.mesh=star_ink;ink.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var ink_material:=_unshaded(INK,10,false);ink_material.billboard_mode=BaseMaterial3D.BILLBOARD_ENABLED;ink_material.billboard_keep_scale=true
	ink.material_override=ink_material;billboard.add_child(ink)
	var fill:=MeshInstance3D.new();fill.mesh=star_fill;fill.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var fill_material:=_unshaded(Color.WHITE,11,false);fill_material.billboard_mode=BaseMaterial3D.BILLBOARD_ENABLED;fill_material.billboard_keep_scale=true
	fill.material_override=fill_material;billboard.add_child(fill)
	var label:=Label3D.new()
	label.billboard=BaseMaterial3D.BILLBOARD_ENABLED;label.no_depth_test=true;label.fixed_size=false
	label.font=font;label.font_size=112;label.pixel_size=.0062;label.outline_size=30
	label.outline_modulate=INK;label.modulate=Color("fff4d0");label.render_priority=13;label.outline_render_priority=12
	label.position=Vector3(0,0,.02);billboard.add_child(label)
	return {"root":root,"billboard":billboard,"ink":ink_material,"fill":fill_material,"ink_node":ink,"fill_node":fill,"label":label,"start":-99.0,"at":Vector3.ZERO,"size":1.0,"spin":0.0,"follow":null,"offset":Vector3.ZERO,"fade":-1.0}

func _make_blast() -> Dictionary:
	var root:=Node3D.new();root.visible=false;add_child(root)
	var flash_mesh:=SphereMesh.new();flash_mesh.radius=1;flash_mesh.height=2;flash_mesh.radial_segments=12;flash_mesh.rings=6
	var flash:=MeshInstance3D.new();flash.mesh=flash_mesh;flash.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var flash_material:=_unshaded(Color.WHITE,4);flash.material_override=flash_material;root.add_child(flash)
	var ring_mesh:=TorusMesh.new();ring_mesh.inner_radius=.8;ring_mesh.outer_radius=1.0;ring_mesh.rings=28;ring_mesh.ring_segments=4
	var ring:=MeshInstance3D.new();ring.mesh=ring_mesh;ring.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var ring_material:=_unshaded(Color.WHITE,5);ring.material_override=ring_material;root.add_child(ring)
	var debris_mesh:=BoxMesh.new();debris_mesh.size=Vector3(.22,.22,.6)
	var debris_material:=_unshaded(INK,6)
	var debris: Array=[];var directions: Array=[]
	for index in DEBRIS:
		var chunk:=MeshInstance3D.new();chunk.mesh=debris_mesh;chunk.material_override=debris_material;chunk.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(chunk);debris.append(chunk)
		var angle:=index*TAU/DEBRIS+.2*sin(index*2.3)
		directions.append(Vector3(cos(angle),.75+.35*sin(index*1.7),sin(angle)).normalized())
	var puff_mesh:=SphereMesh.new();puff_mesh.radius=1;puff_mesh.height=2;puff_mesh.radial_segments=8;puff_mesh.rings=4
	var puff_material:=_unshaded(Color(.32,.3,.3,.6),3)
	var puffs: Array=[]
	for index in PUFFS:
		var puff:=MeshInstance3D.new();puff.mesh=puff_mesh;puff.material_override=puff_material;puff.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(puff);puffs.append(puff)
	return {"root":root,"flash":flash,"flash_material":flash_material,"ring":ring,"ring_material":ring_material,"debris":debris,"directions":directions,"debris_material":debris_material,"puffs":puffs,"puff_material":puff_material,"start":-99.0,"radius":1.0,"color":Color.WHITE}

## Like pop(), but the word rides `offset` above `target` (e.g. over a knocked-down rider's head).
func pop_on(target: Node3D,offset: Vector3,word: String,color: Color,size:=1.0):
	if not is_instance_valid(target):return
	pop(target.global_position+offset,word,color,size)
	var slot: Dictionary=_pops[posmod(_next_pop-1,_pops.size())];slot.follow=weakref(target);slot.offset=offset

func pop(at: Vector3,word: String,color: Color,size:=1.0):
	if _pops.is_empty() or not at.is_finite():return
	var slot: Dictionary=_pops[_next_pop];_next_pop=(_next_pop+1)%_pops.size()
	slot.follow=null
	slot.start=_now;slot.at=at;slot.size=clampf(size,.3,3.0);slot.spin=randf_range(-.22,.22)
	slot.label.text=word
	# Long words (KA-BOOM!, FORT DOWN!) stretch the burst so the word stays inside it.
	var stretch:=clampf(float(word.length())/4.6,1.0,2.4)
	slot.ink_node.scale=Vector3(stretch,1.0+(stretch-1.0)*.25,1);slot.fill_node.scale=slot.ink_node.scale
	slot.fill.albedo_color=color
	# Pale words on dark bursts, dark ink on bright bursts would both read; a cream
	# word with a heavy ink outline reads on every team color.
	slot.label.modulate=Color("fffbe8") if color.get_luminance()<.62 else Color("fff4a8")
	slot.root.visible=true
	_pose_pop(slot,0.0)

func explode(at: Vector3,radius: float,color: Color):
	if _blasts.is_empty() or not at.is_finite():return
	var slot: Dictionary=_blasts[_next_blast];_next_blast=(_next_blast+1)%_blasts.size()
	slot.start=_now;slot.radius=clampf(radius,.3,8.0);slot.color=color
	slot.root.position=at;slot.root.visible=true
	_pose_blast(slot,0.0)

func _process(delta: float):
	_now+=minf(delta,MAX_STEP)
	for slot: Dictionary in _pops:
		if slot.root.visible:_pose_pop(slot,_now-float(slot.start))
	for slot: Dictionary in _blasts:
		if slot.root.visible:_pose_blast(slot,_now-float(slot.start))

func _pose_pop(slot: Dictionary,age: float):
	if age>=POP_LIFE:slot.root.visible=false;return
	var scale_now: float
	if age<POP_PUNCH:scale_now=lerpf(.2,1.38,age/POP_PUNCH)
	elif age<POP_PUNCH+POP_HOLD:scale_now=1.38-(age-POP_PUNCH)/POP_HOLD*.33
	else:scale_now=1.05-(age-POP_PUNCH-POP_HOLD)*.25
	if _reduced:scale_now=1.0
	var size: float=_screen_clamp(Vector3(slot.at),slot.size*_distance_scale(Vector3(slot.at)),scale_now)*scale_now
	var rise:=0.0 if age<POP_PUNCH+POP_HOLD else (age-POP_PUNCH-POP_HOLD)*POP_RISE*(.3 if _reduced else 1.0)
	if slot.follow!=null:
		var target: Node3D=slot.follow.get_ref()
		if is_instance_valid(target) and target.is_inside_tree():slot.at=target.global_position+Vector3(slot.offset)
	slot.root.position=Vector3(slot.at)+Vector3.UP*rise
	slot.billboard.scale=Vector3.ONE*size
	slot.label.rotation.z=float(slot.spin)
	var alpha:=clampf((POP_LIFE-age)/POP_FADE,0,1)
	# Fade with GeometryInstance3D.transparency: changing Label3D.modulate regenerates
	# its glyph mesh every frame (measured, build/b93/fort-fight/label-fade-bench.txt).
	var fade:=1.0-alpha
	if not is_equal_approx(float(slot.get("fade",-1.0)),fade):
		slot.fade=fade;slot.label.transparency=fade;slot.ink_node.transparency=fade;slot.fill_node.transparency=fade

func _distance_scale(at: Vector3) -> float:
	var camera:=get_viewport().get_camera_3d() if is_inside_tree() else null
	if camera==null:return 1.0
	return clampf(camera.global_position.distance_to(at)/READABLE_DISTANCE,1.0,3.0)

## Caps the burst so at its punch peak it fills at most MAX_VIEW_FRACTION of the view height.
func _screen_clamp(at: Vector3,size: float,_scale_now: float) -> float:
	var camera:=get_viewport().get_camera_3d() if is_inside_tree() else null
	if camera==null or camera.projection!=Camera3D.PROJECTION_PERSPECTIVE:return size
	var view_height:=2.0*camera.global_position.distance_to(at)*tan(deg_to_rad(camera.fov)*.5)
	var peak:=1.38 if not _reduced else 1.0
	return minf(size,MAX_VIEW_FRACTION*view_height/(POP_HEIGHT*peak))

func _pose_blast(slot: Dictionary,age: float):
	if age>=BLAST_LIFE:slot.root.visible=false;return
	var radius: float=slot.radius;var color: Color=slot.color
	var flash_t:=clampf(age/.3,0,1)
	slot.flash.visible=age<.34
	slot.flash.scale=Vector3(1,.8,1)*radius*lerpf(.3,1.0,ease(flash_t,.4))
	slot.flash_material.albedo_color=Color(1,.96,.78).lerp(color,flash_t*.8)*Color(1,1,1,1.0-flash_t*flash_t)
	var ring_t:=clampf(age/.55,0,1)
	slot.ring.visible=age<.55
	slot.ring.scale=Vector3(1,.6,1)*radius*lerpf(.3,1.35,ease(ring_t,.35))
	slot.ring.position=Vector3.UP*.08
	slot.ring_material.albedo_color=Color(1,.92,.6,1.0-ring_t)
	var gravity:=Vector3.DOWN*9.0
	var debris_alpha:=clampf((BLAST_LIFE-age)/.3,0,1)
	slot.debris_material.albedo_color=Color(INK,debris_alpha)
	for index in DEBRIS:
		var chunk: MeshInstance3D=slot.debris[index];var direction: Vector3=slot.directions[index]
		var speed:=radius*3.4
		chunk.position=direction*speed*age+gravity*age*age*.5
		chunk.basis=Basis.looking_at((direction*speed+gravity*age).normalized(),Vector3.UP if absf(direction.y)<.95 else Vector3.RIGHT)
	var puff_t:=clampf(age/BLAST_LIFE,0,1)
	slot.puff_material.albedo_color=Color(.34,.31,.3,.55*(1.0-puff_t))
	for index in PUFFS:
		var puff: MeshInstance3D=slot.puffs[index]
		var angle:=index*TAU/PUFFS+.6
		puff.visible=age>.1
		puff.position=Vector3(cos(angle)*radius*.35,radius*(.25+puff_t*.7),sin(angle)*radius*.35)
		puff.scale=Vector3.ONE*radius*lerpf(.25,.55,puff_t)
