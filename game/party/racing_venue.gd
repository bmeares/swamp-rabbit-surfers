extends Node3D
# Decorative route furniture and genuinely colliding optional raised lines.
# The city's original streets, trails and bridges remain the race surface.
const ART=preload("res://party/arena_art.gd")
var game: RefCounted
var _pickups: Array[Node3D]=[]
var _posts: MultiMeshInstance3D
var _last_events:=-1
var _cues: MultiMeshInstance3D
var _cue_rows: Array[Dictionary]=[]
func _mesh(mesh: Mesh,at: Vector3,color: Color,parent: Node=null) -> MeshInstance3D:
 return game.party._mesh(mesh,at,color,parent if parent else self)
func _instances(mesh: Mesh,transforms: Array[Transform3D],color: Color,title: String) -> MultiMeshInstance3D:
 var batch:=MultiMesh.new();batch.transform_format=MultiMesh.TRANSFORM_3D;batch.mesh=mesh;batch.instance_count=transforms.size()
 for i in transforms.size():batch.set_instance_transform(i,transforms[i])
 var visual:=MultiMeshInstance3D.new();visual.name=title;visual.multimesh=batch;visual.material_override=ART.mat("metal",color);add_child(visual);return visual
func _slab(a: Vector3,b: Vector3,width: float,title: String):
 var length:=a.distance_to(b)
 if length<.1:return
 var body:=StaticBody3D.new();body.name=title;body.position=(a+b)*.5-Vector3.UP*.12;body.basis=Basis.looking_at((b-a).normalized(),Vector3.UP);add_child(body)
 var shape:=BoxShape3D.new();shape.size=Vector3(width,.24,length+.12)
 var collision:=CollisionShape3D.new();collision.shape=shape;body.add_child(collision)
 var deck:=BoxMesh.new();deck.size=shape.size
 var visual:=_mesh(deck,Vector3.ZERO,Color("cda16a"),body);visual.material_override=ART.mat("wood",Color("cda16a"))
func _raised_line(index: int) -> bool:
 var a: Vector3=game.points[posmod(index-1,game.points.size())];var b: Vector3=game.points[(index+1)%game.points.size()]
 var direction: Vector3=b-a;direction.y=0
 if direction.length()<24:return false
 direction=direction.normalized()
 var center: Vector3=game.points[index]
 var start: Vector3=game._surface(Vector2(center.x-direction.x*17,center.z-direction.z*17))
 var end: Vector3=game._surface(Vector2(center.x+direction.x*17,center.z+direction.z*17))
 if absf(start.y-end.y)>3:return false
 var roof_a:=center-direction*5+Vector3.UP*2.4;var roof_b:=center+direction*5+Vector3.UP*2.4
 _slab(start,roof_a,3.0,"HighLineRampUp");_slab(roof_a,roof_b,3.0,"HighLineRoof");_slab(roof_b,end,3.0,"HighLineRampDown")
 # A low curb and contrasting edges make the optional high line readable.
 var edge_positions: Array[Transform3D]=[]
 var side:=direction.cross(Vector3.UP)
 for sign_value in [-1.0,1.0]:edge_positions.append(Transform3D(Basis.looking_at(direction),center+side*sign_value*1.43+Vector3.UP*2.48))
 var edge:=BoxMesh.new();edge.size=Vector3(.09,.12,10)
 _instances(edge,edge_positions,Color("ffe58b"),"HighLineEdges")
 game.party._sign(center+Vector3.UP*5,"HIGH LINE · BOOST ON TOP")
 return true
func build():
 var points: Array=game.points
 var pole:=CylinderMesh.new();pole.top_radius=.075;pole.bottom_radius=.11;pole.height=1.15;pole.radial_segments=6
 var transforms: Array[Transform3D]=[]
 var arrows:=SurfaceTool.new();arrows.begin(Mesh.PRIMITIVE_TRIANGLES)
 for i in points.size():
  var at: Vector3=points[i];var forward: Vector3=game.direction(i);var side:=forward.cross(Vector3.UP)
  for s in [-1.0,1.0]:transforms.append(Transform3D(Basis.IDENTITY,at+side*s*game.width*.53+Vector3.UP*.55))
  var next: Vector3=points[(i+1)%points.size()];var count:=maxi(1,floori(at.distance_to(next)/9.0))
  var leg: Vector3=next-at;leg.y=0;leg=leg.normalized();var cross:=leg.cross(Vector3.UP)
  for j in count:
   var p: Vector3=at.lerp(next,(j+.5)/count)
   p.y=game._surface(Vector2(p.x,p.z)).y+.045
   for v: Vector3 in [p+leg*1.05,p-leg*.6+cross*.72,p-leg*.20,p-leg*.20,p-leg*.6-cross*.72,p+leg*1.05]:
    arrows.set_normal(Vector3.UP);arrows.add_vertex(v)
 _posts=_instances(pole,transforms,Color("69cdb4"),"CircuitEdgePosts")
 var chevrons:=MeshInstance3D.new();chevrons.name="OrderedRouteArrows";chevrons.mesh=arrows.commit();chevrons.material_override=ART.mat("metal",Color("f4d878"));chevrons.material_override.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED;chevrons.material_override.cull_mode=BaseMaterial3D.CULL_DISABLED;add_child(chevrons)
 for feature: Dictionary in game.features:
  var at: Vector3=points[feature.gate]
  if feature.kind=="roof":
   if _raised_line(feature.gate):continue
   feature.kind="boost"
  var strip:=BoxMesh.new();strip.size=Vector3(3.4,.035,2.8)
  var visual:=_mesh(strip,at+Vector3.UP*.02,Color("66ead4") if feature.kind=="boost" else Color("f1aa65"))
  visual.basis=Basis.looking_at(game.direction(feature.gate));visual.material_override=ART.mat("fabric",Color("66ead4") if feature.kind=="boost" else Color("f1aa65"))
  if feature.kind=="bounce":
   var body:=StaticBody3D.new();body.name="ElasticHopPad";body.position=at-Vector3.UP*.08;add_child(body)
   var collision:=CollisionShape3D.new();var shape:=BoxShape3D.new();shape.size=Vector3(3.4,.18,2.8);collision.shape=shape;body.add_child(collision)
   body.basis=visual.basis
  game.party._sign(at+Vector3.UP*2.4,"BOOST" if feature.kind=="boost" else "SPRING")
 if game.party.state.config.get("items",true):
  for index in game.supplies:
   var root:=Node3D.new();root.name="RaceSupplies";root.position=points[index]+Vector3.UP*1.05;add_child(root);_pickups.append(root)
   var cube:=BoxMesh.new();cube.size=Vector3(.85,.85,.85);var box:=_mesh(cube,Vector3.ZERO,Color("7bdaf4"),root);box.rotation=Vector3(.2,.6,.1)
   var ring:=TorusMesh.new();ring.inner_radius=.80;ring.outer_radius=.93;_mesh(ring,Vector3.ZERO,Color("fff0ae"),root)
 var finish: Vector3=points[0];var forward: Vector3=game.direction(0);var side:=forward.cross(Vector3.UP)
 var header:=BoxMesh.new();header.size=Vector3(game.width+1,.45,.30)
 var banner:=_mesh(header,finish+Vector3.UP*3.7,Color("174d43"));banner.basis=Basis.looking_at(forward)
 for sign_value in [-1.0,1.0]:
  var post:=CylinderMesh.new();post.top_radius=.11;post.bottom_radius=.14;post.height=3.8;post.radial_segments=8
  _mesh(post,finish+side*sign_value*(game.width*.5+.3)+Vector3.UP*1.85,Color("f6e9bc"))
 game.party._sign(finish+Vector3.UP*5.2,str(game.party.state.racing.name).to_upper()+"\n2 LAPS")
 var cue_mesh:=TorusMesh.new();cue_mesh.inner_radius=.75;cue_mesh.outer_radius=.85;cue_mesh.rings=12;cue_mesh.ring_segments=6
 var cue_batch:=MultiMesh.new();cue_batch.transform_format=MultiMesh.TRANSFORM_3D;cue_batch.use_colors=true;cue_batch.mesh=cue_mesh;cue_batch.instance_count=8
 for i in 8:cue_batch.set_instance_transform(i,Transform3D(Basis.IDENTITY.scaled(Vector3.ZERO),Vector3.ZERO));_cue_rows.append({})
 _cues=MultiMeshInstance3D.new();_cues.name="BoundedRaceFeedback";_cues.multimesh=cue_batch
 var cue_mat:=StandardMaterial3D.new();cue_mat.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED;cue_mat.vertex_color_use_as_albedo=true;_cues.material_override=cue_mat;add_child(_cues)
 _last_events=int(game.party.state.racing.event_seq)
func sync_visuals():
 if not is_instance_valid(game.party) or game.party.state.is_empty():return
 var elapsed:=float(game.party.state.get("elapsed",0))
 for i in _pickups.size():
  _pickups[i].rotation.y=elapsed*.8+i*.7
  _pickups[i].scale=Vector3.ONE*(1+.05*sin(elapsed*2+i))
 if not is_instance_valid(_cues):return
 var events: Array=game.party.state.get("racing",{}).get("events",[])
 for event: Dictionary in events:
  var seq:=int(event.get("seq",0));var delta:=posmod(seq-_last_events,1000000)
  if delta<=0 or delta>500000:continue
  _last_events=seq
  var colors: Dictionary={"tag":Color("f28fa4"),"guard":Color("84cafa"),"recover":Color("f0c286"),"finish":Color("fff0a1"),"lap":Color("fff0a1")}
  _cue_rows[seq%8]={"at":event.at,"time":elapsed,"color":colors.get(str(event.kind),Color("77e8c9"))}
 for i in _cue_rows.size():
  var cue: Dictionary=_cue_rows[i]
  var age:=elapsed-float(cue.get("time",-10))
  if cue.is_empty() or age>.7 or age<0:
   _cues.multimesh.set_instance_transform(i,Transform3D(Basis.IDENTITY.scaled(Vector3.ZERO),Vector3.ZERO));continue
  var scale_value:=.6+age*3.2
  _cues.multimesh.set_instance_transform(i,Transform3D(Basis.IDENTITY.scaled(Vector3.ONE*scale_value),cue.at+Vector3.UP*(.25+age)))
  _cues.multimesh.set_instance_color(i,cue.color.lerp(Color("ffffff"),age*.6))
