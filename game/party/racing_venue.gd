extends Node3D
# One physical ribbon and a temporary, precise city-visual lease per round.
# Route markings stay still; only held items and traveling Trail Poppers animate.
const ART=preload("res://party/arena_art.gd")
const TRACK=preload("res://party/race_track.gd")
const LEASE=preload("res://party/race_track_lease.gd")
var game: RefCounted
var track: Node3D
var lease: Node
var _pickups: Array[Node3D]=[]
var _shots: Array[Node3D]=[]
var _effects: Array[Node3D]=[]
var _last_events:=-1
var _sparks: MultiMeshInstance3D
var _spark_rows: Array[Dictionary]=[]
var build_ms:=0
var _orbs: MultiMeshInstance3D
var _drops: Array[Node3D]=[]
const ORB_COLORS:={"speed":Color("ffb347"),"sprint":Color("5fd0ff"),"jump":Color("7be07a"),"any":Color("fff2c4")}

func _material(color: Color,glow:=false) -> StandardMaterial3D:
 var mat:=ART.mat("metal",color).duplicate() as StandardMaterial3D
 if glow:mat.emission_enabled=true;mat.emission=color;mat.emission_energy_multiplier=.55
 return mat
func _mesh(mesh: Mesh,at: Vector3,material: Material,parent: Node3D=self) -> MeshInstance3D:
 var visual:=MeshInstance3D.new();visual.mesh=mesh;visual.position=at;visual.material_override=material;parent.add_child(visual);return visual
func _batch(mesh: Mesh,transforms: Array[Transform3D],material: Material,title: String):
 if transforms.is_empty():return
 var batch:=MultiMesh.new();batch.transform_format=MultiMesh.TRANSFORM_3D;batch.mesh=mesh;batch.instance_count=transforms.size()
 for i in transforms.size():batch.set_instance_transform(i,transforms[i])
 var visual:=MultiMeshInstance3D.new();visual.name=title;visual.multimesh=batch;visual.material_override=material;add_child(visual)
func _floor_vertex(surface: SurfaceTool,at: Vector3,offset:=.022):
 var y: float=track.surface_y(Vector2(at.x,at.z))
 if is_finite(y):at.y=y+offset
 surface.set_normal(Vector3.UP);surface.add_vertex(at)
func _paint_quad(surface: SurfaceTool,a: Vector3,b: Vector3,c: Vector3,d: Vector3,offset:=.022,conform:=false):
 if conform:
  _conforming_paint(surface,PackedVector2Array([Vector2(a.x,a.z),Vector2(b.x,b.z),Vector2(c.x,c.z),Vector2(d.x,d.z)]),offset)
  return
 for at: Vector3 in [a,b,c,a,c,d]:_floor_vertex(surface,at,offset)

func _conforming_paint(surface: SurfaceTool,polygon: PackedVector2Array,offset: float):
 # Clip this small marking to the actual physical road triangles. Sampling
 # only its corners buries a large quad inside a convex roller.
 var bounds:=Rect2(polygon[0],Vector2.ZERO)
 for point: Vector2 in polygon:bounds=bounds.expand(point)
 var seen: Dictionary={}
 for x in range(floori(bounds.position.x/track.CELL),floori(bounds.end.x/track.CELL)+1):
  for z in range(floori(bounds.position.y/track.CELL),floori(bounds.end.y/track.CELL)+1):
   for index: int in track._grid.get(Vector2i(x,z),[]):
    if seen.has(index):continue
    seen[index]=true
    var faces: PackedVector3Array=track._raised_faces.get(index,track._faces.slice(index*6,index*6+6))
    for i in range(0,faces.size(),3):
     var a: Vector3=faces[i];var b: Vector3=faces[i+1];var c: Vector3=faces[i+2]
     var triangle:=PackedVector2Array([Vector2(a.x,a.z),Vector2(b.x,b.z),Vector2(c.x,c.z)])
     for clipped: PackedVector2Array in Geometry2D.intersect_polygons(polygon,triangle):
      for corner in range(1,clipped.size()-1):
       for point: Vector2 in [clipped[0],clipped[corner],clipped[corner+1]]:
        var y: float=track._triangle_y(point,a,b,c)
        if not is_finite(y):y=track.surface_y(point)
        surface.set_normal(Vector3.UP);surface.add_vertex(Vector3(point.x,y+offset,point.y))
func _paint(surface: SurfaceTool,title: String,color: Color):
 var visual:=MeshInstance3D.new();visual.name=title;visual.mesh=surface.commit();var mat:=_material(color);mat.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED;mat.cull_mode=BaseMaterial3D.CULL_DISABLED;visual.material_override=mat;add_child(visual)
func _bell() -> Node3D:
 var bell:=Node3D.new();bell.name="TrailPopper"
 var shell:=CylinderMesh.new();shell.top_radius=.15;shell.bottom_radius=.32;shell.height=.34;shell.radial_segments=12
 ART._batch(bell,[ART._part(shell),ART._part(ART._sphere(.16),Vector3(0,.17,0)),ART._part(ART._sphere(.10),Vector3(0,-.20,0))],_material(Color("ffcc58")))
 ART._batch(bell,[ART._part(ART._box(Vector3(.11,.15,.09)),Vector3(0,.33,0)),ART._part(ART._box(Vector3(.55,.065,.15)),Vector3(0,-.18,0))],_material(Color("245c4f")))
 return bell
func _crate() -> Node3D:
 var crate:=ART.box_model(Vector3(.95,.95,.95),Color("4caa88"),"crate");crate.name="TrailSupplyCrate"
 var icon:=Label3D.new();icon.text="?";icon.font_size=72;icon.pixel_size=.012;icon.position=Vector3(0,0,-.50);icon.modulate=Color("fff2b6");icon.outline_modulate=Color("194a40");icon.outline_size=8;crate.add_child(icon)
 var back:=icon.duplicate();back.position.z=.50;back.rotation.y=PI;crate.add_child(back)
 var trim: Array=[]
 for side in [-1,1]:trim.append(ART._part(ART._box(Vector3(1.01,.065,1.01)),Vector3(0,side*.43,0)))
 ART._batch(crate,trim,_material(Color("ffe6a0"),true))
 var bell:=_bell();bell.position.y=.72;bell.scale=Vector3.ONE*.62;crate.add_child(bell)
 return crate
func _rider_effect() -> Node3D:
 var effect:=Node3D.new();effect.name="RiderItemEffects"
 var cage:=Node3D.new();cage.name="Shield";effect.add_child(cage)
 var shell:=SphereMesh.new();shell.radius=.72;shell.height=1.95;shell.radial_segments=24;shell.rings=12
 var material:=ShaderMaterial.new();material.shader=preload("res://party/racing_bubble.gdshader")
 var bubble:=_mesh(shell,Vector3(0,.88,0),material,cage);bubble.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
 var jets:=preload("res://party/racing_boost_flame.gd").new();jets.name="Tailwind"
 jets.position=Vector3(0,.55,.48);jets.rotation.x=-PI/2;effect.add_child(jets)
 return effect
static func bubble_visible(row: Dictionary,elapsed: float) -> bool:
 # Automatic start and return protection is quiet. Only an activated item
 # needs a world silhouette; its HUD timer still shares the authoritative shield.
 return float(row.get("shield",0))>0 and float(row.get("race",{}).get("bubble_until",0))>elapsed
func _markings():
 var start: Vector3=track.center[0];var forward: Vector3=(track.center[1]-track.center[0]).normalized();forward.y=0;forward=forward.normalized();var side:=forward.cross(Vector3.UP)
 var white:=SurfaceTool.new();white.begin(Mesh.PRIMITIVE_TRIANGLES)
 var black:=SurfaceTool.new();black.begin(Mesh.PRIMITIVE_TRIANGLES)
 for x in 12:
  for z in 3:
   var a:=start+side*(float(x)-6)+forward*(float(z)-1.5)
   _paint_quad(white if (x+z)%2==0 else black,a,a+side,a+side+forward,a+forward)
 _paint(white,"CheckeredStartWhite",Color("fff7d8"));_paint(black,"CheckeredStartDark",Color("142832"))
 var arrows:=SurfaceTool.new();arrows.begin(Mesh.PRIMITIVE_TRIANGLES)
 var last_arrow:=-100.0;var last_board:=-100.0
 for i in track.center.size():
  var at: Vector3=track.center[i]
  var heading: Vector3=track.center[(i+4)%track.center.size()]-track.center[posmod(i-4,track.center.size())];heading.y=0;heading=heading.normalized();var cross:=heading.cross(Vector3.UP)
  var distance: float=track.data.cumulative[i]
  if distance-last_arrow>32:
   for p: Vector3 in [at+heading*1.35,at-heading*.7+cross*.72,at-heading*.25,at-heading*.25,at-heading*.7-cross*.72,at+heading*1.35]:_floor_vertex(arrows,p)
   last_arrow=distance
  var incoming: Vector3=at-track.center[posmod(i-5,track.center.size())];incoming.y=0
  var outgoing: Vector3=track.center[(i+5)%track.center.size()]-at;outgoing.y=0
  var turn:=incoming.normalized().cross(outgoing.normalized()).y
  if absf(turn)>.24 and distance-last_board>30:
   var board:=Node3D.new();board.name="FixedTurnChevron";board.position=at+cross*(6.12 if turn>0 else -6.12)+Vector3.UP*1.35;board.basis=Basis.looking_at(incoming.normalized());add_child(board)
   _mesh(ART._box(Vector3(2.8,1.15,.10)),Vector3.ZERO,_material(Color("f8e6a4")),board)
   var ink:=SurfaceTool.new();ink.begin(Mesh.PRIMITIVE_TRIANGLES)
   for k in [-1,0,1]:
    var sign_value:=-1.0 if turn>0 else 1.0;var x:=float(k)*.78
    for p: Vector3 in [Vector3(x-sign_value*.32,.42,.063),Vector3(x+sign_value*.22,0,.063),Vector3(x-sign_value*.32,-.42,.063),Vector3(x-sign_value*.12,.42,.064),Vector3(x+sign_value*.42,0,.064),Vector3(x-sign_value*.12,-.42,.064)]:ink.add_vertex(p)
   var visual:=MeshInstance3D.new();visual.mesh=ink.commit();var mat:=_material(Color("225c4f"));mat.cull_mode=BaseMaterial3D.CULL_DISABLED;visual.material_override=mat;board.add_child(visual);last_board=distance
 _paint(arrows,"FixedRoadDirectionArrows",Color("e4cf8b"))


func _riding_lines():
 var paint:=SurfaceTool.new();paint.begin(Mesh.PRIMITIVE_TRIANGLES)
 var painted:=false
 for lane: Dictionary in track.data.get("riding_lanes",[]):
  for station in range(0,int(lane.span),2):
   var d: float=float(lane.start)+station
   var at: Vector3=game.at_distance(d);var heading: Vector3=game.forward_at(d)
   # Track's positive cross-section axis is opposite forward.cross(UP).
   var side: Vector3=-heading.cross(Vector3.UP);at+=side*float(lane.lane)
   for offset: float in [-1.1,1.1]:
    var a:=at+side*offset
    _paint_quad(paint,a,a+side*.13,a+side*.13+heading*1.5,a+heading*1.5)
   if station%6==0:
    for p: Vector3 in [at+heading*.7,at-heading*.3+side*.45,at-heading*.3-side*.45]:_floor_vertex(paint,p,.035)
   painted=true
 if painted:_paint(paint,"OptionalRollingLines",Color("f1ca76"))

func _corner_readability():
 # Flat apex paint is part of the real road, so it cannot trip a wheel or
 # advertise a racing line beyond the safety rails. Alternating blocks make
 # tightening/reversing curves readable before the rider reaches the apex.
 var cream:=SurfaceTool.new();cream.begin(Mesh.PRIMITIVE_TRIANGLES)
 var amber:=SurfaceTool.new();amber.begin(Mesh.PRIMITIVE_TRIANGLES)
 var count:=0
 for i in track.center.size():
  var station: float=track.data.cumulative[i]
  var incoming: Vector3=game.forward_at(station-6)
  var outgoing: Vector3=game.forward_at(station+6)
  var bend:=incoming.signed_angle_to(outgoing,Vector3.UP)
  if absf(bend)<.15:continue
  var j: int=(i+1)%track.center.size()
  # Positive yaw bends toward forward.cross(UP), the left edge of the road.
  var edge: Array=track.left if bend>0 else track.right
  var a: Vector3=edge[i];var b: Vector3=edge[j]
  var ai: Vector3=a.lerp(track.center[i],.115);var bi: Vector3=b.lerp(track.center[j],.115)
  _paint_quad(cream if int(station/4)%2==0 else amber,a,ai,bi,b);count+=1
 if count>0:
  _paint(cream,"CornerApexCream",Color("fff2d2"));_paint(amber,"CornerApexAmber",Color("d99750"))
 for sector: Dictionary in game.sequences:
  var station:=float(sector.start)-7.0;var forward: Vector3=game.forward_at(station)
  var sign_node:=Node3D.new();sign_node.name="LinkedBendEntry";sign_node.position=game.at_distance(station)+forward.cross(Vector3.UP)*6.35+Vector3.UP*2.85;sign_node.basis=Basis.looking_at(forward);add_child(sign_node)
  var pole:=CylinderMesh.new();pole.top_radius=.07;pole.bottom_radius=.08;pole.height=2.4;pole.radial_segments=8
  _mesh(pole,Vector3(0,-1.5,0),_material(Color("4d8573")),sign_node)
  _mesh(ART._box(Vector3(4.2,1.05,.12)),Vector3.ZERO,_material(Color("f5e6bd")),sign_node)
  var words:=Label3D.new();words.text=str(sector.name).to_upper();words.font_size=44;words.pixel_size=.0065;words.outline_size=0;words.modulate=Color("194a40");words.position.z=.11;sign_node.add_child(words)

func _sign(title: String,at: Vector3,forward: Vector3,text: String,size:=Vector2(4.4,1.4),color:=Color("f5e6bd"),ink:=Color("194a40")) -> Node3D:
 var node:=Node3D.new();node.name=title;node.position=at;node.basis=Basis.looking_at(forward);add_child(node)
 var post:=CylinderMesh.new();post.top_radius=.07;post.bottom_radius=.09;post.height=at.y-track.surface_y(Vector2(at.x,at.z)) if is_finite(track.surface_y(Vector2(at.x,at.z))) else 3.0;post.radial_segments=8
 _mesh(post,Vector3(0,-post.height*.5,0),_material(Color("4d8573")),node)
 _mesh(ART._box(Vector3(size.x,size.y,.12)),Vector3.ZERO,_material(color),node)
 var words:=Label3D.new();words.text=text;words.font_size=52;words.pixel_size=.0072;words.outline_size=0;words.modulate=ink;words.position=Vector3(0,0,.11);words.width=size.x/words.pixel_size*.95;words.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART;node.add_child(words)
 return node

func _skill_cuts():
 # Rooftop runs (the high line): a board before each ramp and arrows up it.
 var arrows:=SurfaceTool.new();arrows.begin(Mesh.PRIMITIVE_TRIANGLES);var painted:=false
 for run: Dictionary in game.skill_cuts:
  var start:=float(run.start);var ahead: Vector3=game.forward_at(start-16.0)
  var lane:=float(run.lane)
  _sign("RooftopRunBoard",_offset_point(start-16.0,float(run.side)*(game.half_width_at(start-16.0)-.4))+Vector3.UP*3.4,ahead,str(run.name).to_upper()+"\nROOFTOP LINE  ^",Vector2(4.6,1.4),Color("ffd36b"),Color("1d2b33"))
  for k in 3:
   var d:=start-10.0+k*3.5;var forward: Vector3=game.forward_at(d);var lt:=Vector3.UP.cross(forward)
   var tip:=_offset_point(d,lane)
   for p: Vector3 in [tip+forward*1.1,tip+lt*1.0-forward*.4,tip+lt*.6-forward*.4,tip+forward*1.1,tip-lt*.6-forward*.4,tip-lt*1.0-forward*.4]:_floor_vertex(arrows,p,.034)
   painted=true
 if painted:_paint(arrows,"RooftopRunArrows",Color("ffd36b"))

func _offset_point(station: float,offset: float) -> Vector3:
 var at: Vector3=game.at_distance(station)+Vector3.UP.cross(game.forward_at(station))*offset
 var y: float=track.surface_y(Vector2(at.x,at.z))
 if is_finite(y):at.y=y
 return at

func _set_pieces():
 # Pinch points get striped barrels at the narrowing; banks get a sign.
 var barrels: Array[Transform3D]=[]
 var plan: Dictionary=preload("res://party/racing_routes.gd").design(str(track.data.course))
 var routes:=preload("res://party/racing_routes.gd")
 for pinch: Dictionary in plan.pinches:
  var start: float=routes.fraction(str(track.data.course),float(pinch.start))*game.length
  for k in 6:
   var d: float=start+float(k)*float(pinch.span)/5.0
   var half: float=game.half_width_at(d)
   for side: float in [-1.0,1.0]:
    var at:=_offset_point(d,side*(half-.45))
    barrels.append(Transform3D(Basis.IDENTITY,at+Vector3.UP*.45))
  _sign("PinchBoard",_offset_point(start-12.0,game.half_width_at(start-12.0)-.4)+Vector3.UP*3.0,game.forward_at(start-12.0),str(pinch.name).to_upper()+"\nROAD NARROWS",Vector2(4.0,1.3))
 for row: Dictionary in plan.banks:
  var start: float=routes.fraction(str(track.data.course),float(row.start))*game.length
  var forward: Vector3=game.forward_at(start-10.0)
  var bend: float=game.forward_at(start).signed_angle_to(game.forward_at(start+float(row.span)),Vector3.UP)
  _sign("BankBoard",_offset_point(start-10.0,-signf(bend)*(game.half_width_at(start-10.0)-.4))+Vector3.UP*3.2,forward,"BANKED CAROUSEL" if str(track.data.course)=="falls" else "BANKED BRIDGE TURN",Vector2(4.2,1.1),Color("8ccbea"))
 if not barrels.is_empty():
  var barrel:=CylinderMesh.new();barrel.top_radius=.32;barrel.bottom_radius=.34;barrel.height=.9;barrel.radial_segments=10
  _batch(barrel,barrels,_material(Color("f08a3c")),"PinchBarrels")

## Awning bounce: a striped shop awning on the building face over a springy
## doormat; riding over the mat launches you up beside the roofline.
func _awning(at: Vector3,heading: Vector3,roof_side: float):
 var lt:=Vector3.UP.cross(heading)*roof_side
 var mat:=SurfaceTool.new();mat.begin(Mesh.PRIMITIVE_TRIANGLES)
 _paint_quad(mat,at-lt*1.2-heading*1.8,at+lt*1.2-heading*1.8,at+lt*1.2+heading*1.8,at-lt*1.2+heading*1.8,.03,true)
 _paint(mat,"AwningSpringMat",Color("e9b85f"))
 var wall:=at+lt*2.2
 for k in 6:
  var a:=wall+heading*(float(k)*.7-2.1)+Vector3.UP*3.4;var b:=a+heading*.7
  var c:=b-lt*1.6+Vector3.DOWN*.9;var d:=a-lt*1.6+Vector3.DOWN*.9
  var strip:=SurfaceTool.new();strip.begin(Mesh.PRIMITIVE_TRIANGLES)
  for v: Vector3 in [a,b,c,a,c,d]:strip.add_vertex(v)
  strip.generate_normals();var node:=MeshInstance3D.new();node.name="AwningStripe";node.mesh=strip.commit()
  var m:=_material(Color("d6453a") if k%2==0 else Color("f6efe0"));m.cull_mode=BaseMaterial3D.CULL_DISABLED;node.material_override=m;add_child(node)

func _kicker(at: Vector3,heading: Vector3,side: Vector3,half: float,title: String):
 # A full-width launch plate: hazard edge, bright chevrons and a gantry sign.
 var plate:=SurfaceTool.new();plate.begin(Mesh.PRIMITIVE_TRIANGLES)
 _paint_quad(plate,at-side*half-heading*2.2,at+side*half-heading*2.2,at+side*half+heading*2.2,at-side*half+heading*2.2,.026,true)
 _paint(plate,"KickerPlate",Color("2a3238"))
 var ink:=SurfaceTool.new();ink.begin(Mesh.PRIMITIVE_TRIANGLES)
 for k in range(-3,4):
  var p:=at+side*(float(k)*half/3.6)
  for v: Vector3 in [p+heading*1.5,p-heading*.2+side*.55,p+heading*.25,p+heading*1.5,p+heading*.25,p-heading*.2-side*.55]:_floor_vertex(ink,v,.04)
 _paint(ink,"KickerChevrons",Color("ffcc4d"))
 _sign("KickerBoard",at-heading*12.0-side*(half-.3)+Vector3.UP*3.2,heading,title.to_upper()+"\nJUMP AHEAD",Vector2(4.2,1.3),Color("ffcc4d"),Color("1d2b33"))

func _ring(at: Vector3,heading: Vector3):
 var ring:=TorusMesh.new();ring.inner_radius=1.75;ring.outer_radius=2.05;ring.rings=24;ring.ring_segments=8
 var node:=_mesh(ring,at,_material(Color("ffd36b"),true));node.name="RoofGapRing";node.basis=Basis.looking_at(heading)*Basis(Vector3.RIGHT,PI*.5)
 node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

## Power orbs: one batched draw, coloured by the stack they raise.
func _power_orbs():
 if game.orbs.is_empty():return
 var batch:=MultiMesh.new();batch.transform_format=MultiMesh.TRANSFORM_3D;batch.use_colors=true
 var gem:=SphereMesh.new();gem.radius=.42;gem.height=.84;gem.radial_segments=10;gem.rings=5
 batch.mesh=gem;batch.instance_count=game.orbs.size()
 for i in game.orbs.size():
  batch.set_instance_transform(i,Transform3D(Basis.IDENTITY,game.orb_position(i)))
  batch.set_instance_color(i,ORB_COLORS.get(str(game.orbs[i][3]),Color.WHITE))
 _orbs=MultiMeshInstance3D.new();_orbs.name="PowerOrbs";_orbs.multimesh=batch
 var mat:=StandardMaterial3D.new();mat.vertex_color_use_as_albedo=true;mat.emission_enabled=true;mat.emission=Color(.35,.35,.3);mat.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
 _orbs.material_override=mat;_orbs.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF;add_child(_orbs)
 for i in preload("res://party/racing_power.gd").MAX_DROPS:
  var drop:=_mesh(gem,Vector3.ZERO,_material(Color.WHITE,true));drop.name="LoosePowerOrb";drop.visible=false;drop.scale=Vector3.ONE*1.25;_drops.append(drop)

func build():
 if is_instance_valid(track):return
 var began:=Time.get_ticks_msec()
 track=TRACK.new();track.name="PhysicalRaceTrack";add_child(track)
 if not track.setup(game.party.state.get("racing",{}).get("track",{})):track.queue_free();return
 _markings();_riding_lines();_skill_cuts();_set_pieces();_corner_readability();_power_orbs()
 for index in game.features.size():
  var feature: Dictionary=game.features[index]
  var at: Vector3=game.feature_position(index);var heading: Vector3=game.forward_at(float(feature.get("fraction",0))*game.length);var side:=heading.cross(Vector3.UP)
  if str(feature.get("kind",""))=="ring":
   _ring(at,heading)
   continue
  if bool(feature.get("awning",false)):
   _awning(at,heading,float(feature.get("side",1.0)))
   continue
  if str(feature.get("kind",""))=="kicker":
   _kicker(at,heading,side,float(feature.get("half",4.6)),str(feature.get("name","Kicker")))
   continue
  if str(feature.get("kind",""))=="jump":
   # A flush spring runway advertises the real impulse zone without a raised
   # decoration that disagrees with the authoritative road collider.
   var mat:=_material(Color("e9b85f"));var dark:=_material(Color("263d43"))
   var patch:=SurfaceTool.new();patch.begin(Mesh.PRIMITIVE_TRIANGLES)
   _paint_quad(patch,at-side*1.6-heading*2,at+side*1.6-heading*2,at+side*1.6+heading*2,at-side*1.6+heading*2,.022,true)
   _paint(patch,"SpringRunway",Color("e9b85f"))
   var slats:=SurfaceTool.new();slats.begin(Mesh.PRIMITIVE_TRIANGLES)
   for line_index in 4:
    var begin:=at+heading*(float(line_index)-1.5)
    _paint_quad(slats,begin-side*1.3-heading*.10,begin+side*1.3-heading*.10,begin+side*1.3+heading*.10,begin-side*1.3+heading*.10,.037,true)
   _paint(slats,"SpringRunwayTreads",Color("234c48"))
   for sign_value in [-1,1]:
    var marker:=Node3D.new();marker.name="SpringRunwayMarker";marker.position=at+side*(sign_value*2.0);marker.basis=Basis.looking_at(heading);add_child(marker)
    _mesh(ART._box(Vector3(.16,.7,.16)),Vector3.UP*.35,mat,marker)
    var coil:=TorusMesh.new();coil.inner_radius=.12;coil.outer_radius=.19;coil.rings=8;coil.ring_segments=6
    for height in 3:_mesh(coil,Vector3(0,.2+height*.16,0),dark,marker)
   continue
  # Boost pad: a dark plate with three bright arrows, conformed to the road.
  var plate:=SurfaceTool.new();plate.begin(Mesh.PRIMITIVE_TRIANGLES)
  _paint_quad(plate,at-side*1.9-heading*2.2,at+side*1.9-heading*2.2,at+side*1.9+heading*2.2,at-side*1.9+heading*2.2,.026,true)
  _paint(plate,"BoostPadPlate",Color("1f4d57"))
  var surface:=SurfaceTool.new();surface.begin(Mesh.PRIMITIVE_TRIANGLES)
  for z in 3:
   var p:=at+heading*(float(z)*1.25-1.25)
   for v: Vector3 in [p+heading*.6,p-heading*.35+side*1.5,p-heading*.05,p-heading*.05,p-heading*.35-side*1.5,p+heading*.6]:_floor_vertex(surface,v,.04)
  _paint(surface,"OptionalTailwindStrip",Color("5ce2bd"))
 if game.party.state.get("config",{}).get("items",true):
  for index in game.supplies.size():
   var crate:=_crate();crate.position=game.supply_position(index)+Vector3.UP*.82;add_child(crate);_pickups.append(crate)
 for i in 6:
  var shot:=_bell();shot.visible=false;add_child(shot);_shots.append(shot)
  var effect:=_rider_effect();effect.visible=false;add_child(effect);_effects.append(effect)
 var spark_mesh:=ART._box(Vector3(.09,.16,.06));var batch:=MultiMesh.new();batch.transform_format=MultiMesh.TRANSFORM_3D;batch.use_colors=true;batch.mesh=spark_mesh;batch.instance_count=48
 for i in 48:batch.set_instance_transform(i,Transform3D(Basis.IDENTITY.scaled(Vector3.ZERO),Vector3.ZERO))
 for i in 8:_spark_rows.append({})
 _sparks=MultiMeshInstance3D.new();_sparks.name="BoundedTrailPopperSparks";_sparks.multimesh=batch;var spark_mat:=_material(Color.WHITE);spark_mat.vertex_color_use_as_albedo=true;_sparks.material_override=spark_mat;add_child(_sparks)
 _last_events=int(game.party.state.racing.get("event_seq",0))
 lease=LEASE.new();lease.name="CityRaceCorridorLease";add_child(lease)
 var world: Node=game.party.main.get_node_or_null("World") if is_instance_valid(game.party.main) else null
 lease.setup(track,world)
 build_ms=Time.get_ticks_msec()-began
 print("RACE_VENUE_READY course=",track.data.course," stations=",track.center.size()," length=",snappedf(track.data.length,.1)," build_ms=",build_ms," lease=",lease.stats," storefronts=",track.dressed," storefront_tris=",track.storefront_triangles," storefront_draws=",track.storefront_draws)
func sync_visuals():
 if not is_instance_valid(game.party) or game.party.state.is_empty() or not is_instance_valid(track):return
 var elapsed:=float(game.party.state.get("elapsed",0));var state: Dictionary=game.party.state.get("racing",{})
 for i in _pickups.size():_pickups[i].rotation.y=elapsed*.55+i*.7
 var actors: Dictionary=game.party._riders();var ids: Array=game.party.state.get("roster",{}).keys()
 for i in _effects.size():
  var effect:=_effects[i];effect.visible=i<ids.size() and is_instance_valid(actors.get(ids[i]))
  if not effect.visible:continue
  var rider: Node3D=actors[ids[i]];var row: Dictionary=game.party.state.roster[ids[i]]
  effect.global_position=rider.global_position;effect.global_basis=rider.global_basis
  effect.get_node("Shield").visible=bubble_visible(row,elapsed)
  effect.get_node("Tailwind").visible=float(row.get("boost",0))>0
 var drops: Array=state.get("drops",[])
 for i in _drops.size():
  var model:=_drops[i];model.visible=i<drops.size() and drops[i].get("at") is Vector3
  if not model.visible:continue
  model.position=drops[i].at+Vector3.UP*.15*sin(elapsed*4.0+i);model.rotation.y=elapsed*3.0
  (model.material_override as StandardMaterial3D).albedo_color=ORB_COLORS.get(str(drops[i].get("kind","")),Color.WHITE)
 var shots: Array=state.get("shots",[])
 for i in _shots.size():
  var model:=_shots[i];model.visible=i<shots.size()
  if not model.visible:continue
  var row: Dictionary=shots[i]
  if not row.get("at",Vector3.INF) is Vector3 or not row.at.is_finite():model.visible=false;continue
  model.position=row.at
  var forward: Vector3=row.get("forward",Vector3.FORWARD);forward.y=0
  model.basis=Basis.looking_at(forward.normalized() if forward.length_squared()>.1 else Vector3.FORWARD)*Basis(Vector3.RIGHT,float(row.get("age",0))*9)
 for event: Dictionary in state.get("events",[]):
  var seq:=int(event.get("seq",0));var delta:=posmod(seq-_last_events,1000000)
  if delta<=0 or delta>500000:continue
  _last_events=seq;_spark_rows[seq%8]={"at":event.get("at",Vector3.ZERO),"time":elapsed,"color":Color("89d7f2") if str(event.get("kind",""))=="guard" else Color("ffdd79")}
 var spark_active:=false
 for cue: Dictionary in _spark_rows:
  if not cue.is_empty() and elapsed-float(cue.get("time",-10))>=0 and elapsed-float(cue.get("time",-10))<=.55:spark_active=true;break
 _sparks.visible=spark_active
 if not spark_active:return
 for i in 8:
  var cue: Dictionary=_spark_rows[i];var age:=elapsed-float(cue.get("time",-10))
  for j in 6:
   var index:=i*6+j
   if cue.is_empty() or age<0 or age>.55:_sparks.multimesh.set_instance_transform(index,Transform3D(Basis.IDENTITY.scaled(Vector3.ZERO),Vector3.ZERO));continue
   var angle:=float(j)*TAU/6;var p: Vector3=cue.at+Vector3(cos(angle)*age*2,.35+age*2.5-age*age*3,sin(angle)*age*2)
   _sparks.multimesh.set_instance_transform(index,Transform3D(Basis.from_euler(Vector3(age*7,angle,age*5)).scaled(Vector3.ONE*(1-age)),p));_sparks.multimesh.set_instance_color(index,cue.color)
